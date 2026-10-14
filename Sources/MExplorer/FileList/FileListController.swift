import AppKit
import MExplorerCore

/// NSOutlineView의 DataSource/Delegate. **자기 상태를 갖지 않고** PaneModel과 뷰를 양방향으로
/// 맞추기만 한다. 모델 → 뷰는 `apply`, 뷰 → 모델은 델리게이트 콜백.
///
/// `isSyncing`: 모델 → 뷰 동기화 중에 델리게이트가 다시 모델을 쓰면 되돌림이 생긴다.
/// 동기화 동안 켜 두고 콜백에서 확인한다.
@MainActor
final class FileListController: NSObject {
    let model: AppModel
    let side: PaneSide
    private let settings = SettingsStore.shared

    private(set) weak var outlineView: FileOutlineView?
    private var nodes: [FileNode] = []
    /// 펼친 폴더의 자식 노드. 키는 폴더 URL.
    private var childNodes: [URL: [FileNode]] = [:]
    private var nodeByURL: [URL: FileNode] = [:]
    private var lastItems: [FileItem] = []
    private var lastChildren: [URL: [FileItem]] = [:]
    private var lastExpanded = Set<URL>()
    /// 지금 드래그의 URL(드래그 하나 동안 pasteboard changeCount가 같다).
    private var droppedURLCache: (changeCount: Int, urls: [URL])?
    private var lastSortOrder: [KeyPathComparator<FileItem>] = []
    /// 마지막으로 뷰에 반영한 선택. 모델 쪽에서 바꾼 선택(⌘A·이름 변경 후·이동)을
    /// 사용자 클릭과 구분해 후속 처리를 한 번만 알리는 데 쓴다.
    private var lastSelection = Set<URL>()
    /// 마지막으로 반영한 표시 설정. 바뀌면 이미 그려진 셀을 다시 그려야 한다.
    private var lastDisplay: FileListDisplay?
    private var isSyncing = false
    /// 선택된 행 재클릭으로 예약된 편집. 더블클릭·드래그·다음 클릭이 취소한다.
    private var pendingEdit: Task<Void, Never>?
    /// Escape로 취소하는 중. abortEditing이 종료 알림을 보내더라도 확정하지 않게.
    private var isCancellingEdit = false
    /// 셀 편집이 열려 있는가.
    private var isEditing = false
    /// 마우스 누름이 편집을 끝냈다면 그 이벤트. 같은 누름이 이어서 "재클릭 → 편집"을 다시 열지 않게 한다.
    private var editEndedByEvent: NSEvent?
    /// 편집 중이라 미뤄 둔 목록 재로드가 있는가.
    private var reloadDeferred = false
    /// 첫 `apply`가 끝났는가. 그 전의 델리게이트 콜백은 뷰 구성 중(autosave 복원 등)에 온 것이다.
    private var hasApplied = false
    /// 클릭 처리 중이라 미뤄 둔 선택 후속 처리(활성 패인 전환·훑어보기·태그)가 있는가.
    private var deferredSelectionNotice = false
    /// 다른 패인의 열 표시 토글을 받는 관찰자. deinit에서 해제한다.
    private var columnVisibilityObserver: NSObjectProtocol?

    private var pane: PaneModel { model.pane(for: side) }

    init(model: AppModel, side: PaneSide) {
        self.model = model
        self.side = side
    }

    deinit {
        if let columnVisibilityObserver {
            NotificationCenter.default.removeObserver(columnVisibilityObserver)
        }
    }

    // MARK: - 구성

    /// 이름 열의 현재 위치. 열 순서는 사용자가 바꿀 수 있다.
    /// `column(withIdentifier:)`는 못 찾으면 nil이 아니라 **-1**을 돌려준다 —
    /// 그대로 `editColumn`에 넘기면 편집이 조용히 열리지 않는다.
    var nameColumnIndex: Int {
        let index = outlineView?.column(withIdentifier:
            NSUserInterfaceItemIdentifier(PaneColumn.name.identifier)) ?? -1
        return max(0, index)
    }

    func attach(to view: FileOutlineView) {
        outlineView = view
        view.dataSource = self
        view.delegate = self
        view.target = self
        view.doubleAction = #selector(doubleClicked(_:))
        view.onClickFinished = { [weak self] wasSole, event in
            self?.clickFinished(wasSoleSelection: wasSole, event: event)
        }
        view.onActivate = { [weak self] in
            guard let self else { return }
            self.model.activate(self.side)
        }
        view.clickEndsNameEditing = { [weak self] event in
            guard let self else { return false }
            return self.isEditing || self.editEndedByEvent.map { Self.isSameEvent($0, event) } == true
        }
        view.onKey = { [weak self] event in
            self?.handleKey(event) ?? false
        }
        view.contextMenuProvider = { [weak self] row in
            guard let self, let outlineView = self.outlineView else { return nil }
            // 펼친 폴더와 그 안의 항목을 함께 골랐으면 안쪽은 뺀다(압축·복제·복사가 이 목록을 그대로 쓴다).
            let urls = row >= 0 ? FileTree.removingDescendants(Array(self.selectedURLs())) : []
            let rect = row >= 0 ? outlineView.rect(ofRow: row) : outlineView.bounds
            self.model.activate(self.side)
            return FileListMenu.make(urls: urls, rowRect: rect, in: outlineView,
                                     model: self.model, side: self.side, settings: self.settings)
        }

        for column in PaneColumn.allCases {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.identifier))
            tableColumn.title = L(column.titleKey)
            tableColumn.width = column.defaultWidth
            tableColumn.minWidth = column.minWidth
            tableColumn.resizingMask = [.userResizingMask, .autoresizingMask]
            tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: column.identifier, ascending: true)
            if column.isNumeric { tableColumn.headerCell.alignment = .right }
            if column == .name {
                // 행 내용을 들여쓴 만큼 헤더 제목도 밀어 맞춘다.
                let header = NameHeaderCell(textCell: tableColumn.title)
                header.font = tableColumn.headerCell.font
                tableColumn.headerCell = header
            }
            view.addTableColumn(tableColumn)
        }
        view.outlineTableColumn = view.tableColumns[nameColumnIndex]

        let headerMenu = NSMenu()
        headerMenu.delegate = self
        view.headerView?.menu = headerMenu

        // 두 패인이 같은 autosave 이름("pane.columns")을 쓴다 — 한쪽에서 숨긴 열이
        // 다른 쪽의 저장(리사이즈 등)에 되돌아오지 않도록, 표시 변경을 이 패인에도 즉시 반영한다.
        columnVisibilityObserver = NotificationCenter.default.addObserver(
            forName: .fileListColumnVisibilityDidChange, object: nil, queue: .main
        ) { [weak self] notification in
            MainActor.assumeIsolated {
                guard let self, let view = self.outlineView,
                      let identifier = notification.userInfo?["identifier"] as? String,
                      let hidden = notification.userInfo?["hidden"] as? Bool else { return }
                let tableColumn = view.tableColumns.first {
                    $0.identifier == NSUserInterfaceItemIdentifier(identifier)
                }
                guard let tableColumn, tableColumn.isHidden != hidden else { return }
                tableColumn.isHidden = hidden   // 이 대입이 이 패인의 autosave도 갱신한다
            }
        }
    }

    // MARK: - 모델 → 뷰

    func apply(items: [FileItem], children: [URL: [FileItem]], expanded: Set<URL>,
               selection: Set<URL>,
               sortOrder: [KeyPathComparator<FileItem>], display: FileListDisplay) {
        guard let outlineView else { return }
        let itemsChanged = items != lastItems || children != lastChildren
        // 표시 설정은 셀이 그릴 때 읽으므로, 바뀌면 이미 그려진 셀을 다시 만들어야 한다.
        let displayChanged = lastDisplay != display
        // 편집 중 reloadData는 필드 에디터를 닫아 반쯤 입력한 이름을 확정해 버린다
        // (DirectoryWatcher·작업 후 새로고침이 이 경로를 탄다). Finder처럼 편집이
        // 끝난 뒤에 한꺼번에 반영한다.
        if isEditing, itemsChanged || displayChanged {
            reloadDeferred = true
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        if itemsChanged {
            rebuildNodes(items, children: children)
            lastItems = items
            lastChildren = children
            outlineView.reloadData()
        } else if displayChanged {
            outlineView.reloadData()   // 노드는 그대로. 셀만 다시 만든다
        }
        if itemsChanged || displayChanged || expanded != lastExpanded {
            syncExpansion(expanded)
            lastExpanded = expanded
        }
        lastDisplay = display
        if sortOrder != lastSortOrder {
            lastSortOrder = sortOrder
            if let first = sortOrder.first, let d = SortBridge.descriptor(for: first) {
                outlineView.sortDescriptors = [NSSortDescriptor(key: d.key, ascending: d.ascending)]
            }
        }
        let wanted = IndexSet(selection.compactMap { url in
            nodeByURL[url].map { outlineView.row(forItem: $0) }.flatMap { $0 >= 0 ? $0 : nil }
        })
        if wanted != outlineView.selectedRowIndexes {
            outlineView.selectRowIndexes(wanted, byExtendingSelection: false)
        }
        // 모델 쪽에서 바뀐 선택(⌘A·이름 변경 성공·이동/뒤로가기)은 델리게이트를 거치지 않아
        // 후속 처리(훑어보기 따라가기·태그 체크)가 빠진다. 여기서 한 번 알린다.
        // 사용자 클릭은 `outlineViewSelectionDidChange`가 `lastSelection`을 먼저 갱신하므로
        // 두 번 불리지 않는다. 뷰 갱신 중 `@Observable` 상태를 고치지 않도록 다음 턴으로 미룬다
        // (`handleRenameRequest`와 같은 이유).
        if selection != lastSelection {
            lastSelection = selection
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.model.selectionChanged(in: self.side)
            }
        }
        hasApplied = true
    }

    /// 메뉴의 "이름 변경…". 활성 패인만 받는다. 뷰 갱신 중 모델을 고치면 SwiftUI가
    /// 경고하므로 다음 턴으로 미룬다.
    func handleRenameRequest(_ url: URL?) {
        guard let url, model.activeSide == side else { return }
        guard nodeByURL[url] != nil else {
            // 활성 패인인데 그 항목이 목록에 없다 — 이 요청은 이룰 수 없다. 남겨 두면
            // 나중에 같은 URL이 다시 나타났을 때 엉뚱한 시점에 편집이 열린다.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.model.inlineRenameRequest == url else { return }
                self.model.inlineRenameRequest = nil
            }
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.inlineRenameRequest == url else { return }
            self.model.inlineRenameRequest = nil
            self.beginEditing(url: url)
        }
    }

    /// 같은 URL의 노드는 재사용한다. NSOutlineView는 펼침을 객체 identity로 기억하므로
    /// 새 노드를 만들면 reloadData 뒤에 펼친 폴더가 접혀 버린다.
    private func rebuildNodes(_ items: [FileItem], children: [URL: [FileItem]]) {
        var next: [URL: FileNode] = [:]
        func make(_ list: [FileItem]) -> [FileNode] {
            list.map { item in
                let node = nodeByURL[item.url] ?? FileNode(item: item)
                node.item = item
                next[item.url] = node
                return node
            }
        }
        nodes = make(items)
        var nextChildren: [URL: [FileNode]] = [:]
        for (folder, list) in children { nextChildren[folder] = make(list) }
        childNodes = nextChildren
        nodeByURL = next
    }

    /// 뷰의 펼침을 모델에 맞춘다. 부모가 먼저 펼쳐져야 자식 행이 생기므로 얕은 것부터.
    /// `isSyncing` 동안이라 `shouldExpand/Collapse` 델리게이트가 모델로 되돌려 쓰지 않는다.
    private func syncExpansion(_ expanded: Set<URL>) {
        guard let outlineView else { return }
        for node in nodeByURL.values where outlineView.isItemExpanded(node) && !expanded.contains(node.item.url) {
            outlineView.collapseItem(node)
        }
        let byDepth = expanded.sorted { $0.pathComponents.count < $1.pathComponents.count }
        for url in byDepth {
            guard let node = nodeByURL[url], !outlineView.isItemExpanded(node) else { continue }
            outlineView.expandItem(node)
        }
    }

    private func node(at row: Int) -> FileNode? {
        outlineView?.item(atRow: row) as? FileNode
    }

    private func selectedURLs() -> Set<URL> {
        guard let outlineView else { return [] }
        return Set(outlineView.selectedRowIndexes.compactMap { node(at: $0)?.item.url })
    }

    // MARK: - 키보드

    private enum Key: UInt16 {
        case `return` = 36, enter = 76, space = 49, delete = 51, forwardDelete = 117
        case left = 123, right = 124
    }

    /// Return/Space/Delete/←→만 여기서. 나머지(↑↓, Home/End, 타입 셀렉트)는 AppKit이 한다.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard let key = Key(rawValue: event.keyCode) else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control])
        // ⌥←/⌥→는 하위까지 펼치기·접기(Finder). 다른 키는 수식키가 있으면 AppKit에 넘긴다.
        if key == .left || key == .right {
            guard modifiers.subtracting(.option).isEmpty else { return false }
        } else {
            guard modifiers.isEmpty else { return false }
        }
        let selection = pane.selection
        switch key {
        case .return, .enter:
            if settings.returnRenames {
                guard selection.count == 1, let url = selection.first else { return false }
                beginEditing(url: url)
                return true
            }
            guard !selection.isEmpty else { return false }
            model.open(urls: selection, in: side)
            return true
        case .space:
            guard settings.spaceQuickLook, !selection.isEmpty else { return false }
            model.toggleQuickLook(in: side)
            return true
        case .delete, .forwardDelete:
            guard settings.deleteToTrash, !selection.isEmpty else { return false }
            model.activate(side)
            model.trashSelection()
            return true
        case .left:
            if collapseOrSelectParent() { return true }
            guard settings.arrowKeyNavigation else { return false }
            model.activate(side)
            pane.goBack()
            return true
        case .right:
            if expandSelection(recursively: modifiers.contains(.option)) { return true }
            guard settings.arrowKeyNavigation, !selection.isEmpty else { return false }
            model.open(urls: selection, in: side)
            return true
        }
    }

    private var selectedNodes: [FileNode] {
        guard let outlineView else { return [] }
        return outlineView.selectedRowIndexes.compactMap { node(at: $0) }
    }

    /// →: 고른 폴더 중 접힌 것을 펼친다(⌥면 하위까지). 폴더를 골랐으면 이미 펼쳐져 있어도
    /// 여기서 끝낸다 — 트리 동작이 우선이라 `arrowKeyNavigation`의 "열기"로 폴더를 떠나지 않는다.
    /// 폴더가 없을 때만 false(파일이면 "열기"가 이어받는다).
    private func expandSelection(recursively: Bool) -> Bool {
        let folders = selectedNodes.filter { PaneModel.isExpandable($0.item) }
        guard !folders.isEmpty else { return false }
        model.activate(side)
        for folder in folders where recursively || !pane.isExpanded(folder.item.url) {
            pane.expand(folder.item.url, recursively: recursively)
        }
        return true
    }

    /// ←: 펼친 폴더면 접고, 아니면 (펼친 폴더 안의 항목일 때) 그 부모 폴더로 선택을 옮긴다.
    /// 둘 다 아니면(최상위의 접힌 항목) false — `arrowKeyNavigation`의 "뒤로"가 이어받는다.
    private func collapseOrSelectParent() -> Bool {
        guard let outlineView else { return false }
        let selected = selectedNodes
        let open = selected.filter { pane.isExpanded($0.item.url) }
        if !open.isEmpty {
            model.activate(side)
            for folder in open { pane.collapse(folder.item.url) }
            return true
        }
        let parents = selected.compactMap { outlineView.parent(forItem: $0) as? FileNode }
        guard !parents.isEmpty else { return false }
        model.activate(side)
        pane.selection = Set(parents.map(\.item.url))
        if let first = parents.first {
            let row = outlineView.row(forItem: first)
            if row >= 0 { outlineView.scrollRowToVisible(row) }
        }
        return true
    }

    // MARK: - 이름 변경

    func beginEditing(url: URL) {
        pendingEdit?.cancel()
        guard let outlineView, let node = nodeByURL[url] else { return }
        let row = outlineView.row(forItem: node)
        guard row >= 0,
              let cell = outlineView.view(atColumn: nameColumnIndex, row: row, makeIfNecessary: true) as? FileNameCell
        else { return }
        outlineView.scrollRowToVisible(row)
        cell.setEditing(true, delegate: self)
        isEditing = true
        outlineView.editColumn(nameColumnIndex, row: row, with: nil, select: true)
        // Finder처럼 확장자를 뺀 이름만 선택한다. 폴더는 전체.
        // 필드 에디터는 아웃라인 뷰가 아니라 셀의 텍스트 필드가 쥔다 —
        // `outlineView.currentEditor()`는 언제나 nil이라 선택이 조용히 안 먹는다(실측).
        if !node.item.isDirectory, let editor = cell.textField?.currentEditor() {
            let base = (node.item.name as NSString).deletingPathExtension
            if !base.isEmpty, base != node.item.name {
                editor.selectedRange = NSRange(location: 0, length: (base as NSString).length)
            }
        }
    }

    private static func isSameEvent(_ a: NSEvent, _ b: NSEvent) -> Bool {
        a.type == b.type && a.timestamp == b.timestamp && a.eventNumber == b.eventNumber
    }

    /// 편집이 끝난 뒤 목록이 다시 키보드를 받는다. 빼먹으면 first responder가 창으로
    /// 떨어져 방향키·Return이 죽는다.
    private func finishEditing(cell: FileNameCell) {
        cell.setEditing(false, delegate: nil)
        isEditing = false
        // 클릭으로 끝났다면 그 누름을 기억한다(`clickEndsNameEditing`). 키(Return·Esc)로 끝났으면 nil.
        if let event = NSApp.currentEvent, event.type == .leftMouseDown {
            editEndedByEvent = event
        } else {
            editEndedByEvent = nil
        }
        if reloadDeferred {
            reloadDeferred = false
            apply(items: pane.items, children: pane.children, expanded: pane.expanded,
                  selection: pane.selection, sortOrder: pane.sortOrder,
                  display: FileListDisplay(settings))
        }
        // 포커스 되돌리기는 맨 마지막에. 미뤄 둔 reloadData가 행 뷰를 새로 만들면서
        // first responder를 창으로 떨어뜨려 방향키가 통째로 죽는다(실측).
        if let outlineView { outlineView.window?.makeFirstResponder(outlineView) }
    }

    private func cellAndNode(for field: NSTextField) -> (FileNameCell, FileNode)? {
        guard let outlineView, let cell = field.superview as? FileNameCell else { return nil }
        let row = outlineView.row(for: cell)
        guard row >= 0, let node = node(at: row) else { return nil }
        return (cell, node)
    }

    // MARK: - 클릭

    /// super.mouseDown이 끝난 뒤. 이제 뷰를 다시 그려도 클릭을 잃지 않는다.
    ///
    /// Finder처럼 이미 선택된 항목을 한 번 더 누르면 이름 변경으로 들어간다.
    /// 더블클릭과 구분하려고 잠깐 기다린다 — 두 번째 mouseDown과 doubleAction이 취소한다.
    private func clickFinished(wasSoleSelection: Bool, event: NSEvent) {
        model.activate(side)
        if deferredSelectionNotice {
            deferredSelectionNotice = false
            lastSelection = pane.selection   // 뒤따라올 apply가 같은 선택을 다시 알리지 않게
            model.selectionChanged(in: side)
        }
        pendingEdit?.cancel()
        guard wasSoleSelection, event.clickCount == 1,
              event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty,
              outlineView?.dragDidBegin == false,
              let url = pane.selection.first, pane.selection.count == 1 else { return }
        pendingEdit = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self, self.pane.selection == [url] else { return }
            self.beginEditing(url: url)
        }
    }

    @objc private func doubleClicked(_ sender: Any?) {
        pendingEdit?.cancel()
        guard let outlineView, outlineView.clickedRow >= 0 else { return }
        let urls = selectedURLs()
        guard !urls.isEmpty else { return }
        model.open(urls: urls, in: side)
    }
}

// MARK: - NSOutlineViewDataSource

extension FileListController: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? FileNode else { return nodes.count }
        return childNodes[node.item.url]?.count ?? 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? FileNode else { return nodes[index] }
        return childNodes[node.item.url]?[index] as Any
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        guard let node = item as? FileNode else { return false }
        return PaneModel.isExpandable(node.item)
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        // autosave 복원 시점의 콜백은 모델에 쓰지 않는다 — 정렬의 진실은 모델이고,
        // 첫 apply가 모델의 정렬을 헤더에 다시 세운다.
        guard hasApplied, !isSyncing,
              let d = outlineView.sortDescriptors.first, let key = d.key,
              let comparator = SortBridge.comparator(key: key, ascending: d.ascending) else { return }
        lastSortOrder = [comparator]
        pane.sortOrder = [comparator]
    }

    // 드래그 소스 — 선택 전체가 항목마다 한 번씩 불려 네이티브로 함께 실린다. Finder로도 간다.
    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        // 조상 폴더도 함께 끌리고 있으면 싣지 않는다 — 폴더와 그 안의 파일이 따로 한 번 더 복사된다.
        var parent = outlineView.parent(forItem: item)
        while let ancestor = parent {
            let row = outlineView.row(forItem: ancestor)
            if row >= 0, outlineView.isRowSelected(row) { return nil }
            parent = outlineView.parent(forItem: ancestor)
        }
        return (item as? FileNode)?.item.url as NSURL?
    }

    func outlineView(_ outlineView: NSOutlineView, draggingSession session: NSDraggingSession,
                     willBeginAt screenPoint: NSPoint, forItems draggedItems: [Any]) {
        (outlineView as? FileOutlineView)?.dragDidBegin = true
        pendingEdit?.cancel()
    }

    // 드롭 대상 — 폴더 행 위면 그 폴더로, 그 외는 현재 디렉토리로 재조준
    func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo,
                     proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        // 끌고 지나가는 동안 매 프레임 불린다 — 여기서는 파일 URL이 있는지만 싸게 확인하고,
        // 실제로 URL을 만드는 것(readObjects)은 놓았을 때 `acceptDrop`에서 한다.
        guard info.draggingPasteboard.canReadObject(forClasses: [NSURL.self],
                                                    options: [.urlReadingFileURLsOnly: true]) else { return [] }
        if let node = item as? FileNode, node.item.isDirectory, index == NSOutlineViewDropOnItemIndex {
            // 자기 위·자기 안쪽·이미 그 폴더에 있는 것만인 조합은 받지 않는다(Core 규칙)
            let urls = droppedURLs(info)
            guard DropTarget.isValid(sources: urls, destination: node.item.url) else { return [] }
            return dragOperation(info, sources: urls, destination: node.item.url)
        }
        // 이미 이 폴더에 있는 것만 끌어 놓는 건 의미 없다(같은 목록의 최상위 항목 등).
        // 펼친 폴더 안의 항목을 빈 곳에 놓는 것은 현재 폴더로의 이동이라 받는다.
        let urls = droppedURLs(info)
        guard pane.virtualTitle == nil, DropTarget.isValid(sources: urls, destination: pane.url) else { return [] }
        outlineView.setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return dragOperation(info, sources: urls, destination: pane.url)
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo,
                     item: Any?, childIndex index: Int) -> Bool {
        let urls = droppedURLs(info)
        guard !urls.isEmpty else { return false }
        let destination = (item as? FileNode).flatMap { $0.item.isDirectory ? $0.item.url : nil } ?? pane.url
        let move = dragOperation(info, sources: urls, destination: destination) == .move
        if let node = item as? FileNode, node.item.isDirectory {
            return model.drop(urls: urls, destination: node.item.url, move: move)
        }
        return model.drop(urls: urls, to: side, move: move)
    }

    /// 복사인지 이동인지(Finder 규칙, `DropOperation`). 커서의 `+` 표시도 이 값으로 정해진다.
    /// 끌어온 쪽이 이동을 허락하지 않으면(다른 앱 등) 복사로 떨어진다.
    private func dragOperation(_ info: NSDraggingInfo, sources: [URL], destination: URL) -> NSDragOperation {
        let flags = NSEvent.modifierFlags
        let allSameVolume = !sources.isEmpty && sources.allSatisfy { VolumeService.isSameVolume($0, destination) }
        let wanted = DropOperation.resolve(allSameVolume: allSameVolume,
                                           option: flags.contains(.option), command: flags.contains(.command))
        let allowed = info.draggingSourceOperationMask
        if wanted == .move, allowed.contains(.move) || allowed.contains(.generic) { return .move }
        return allowed.contains(.copy) ? .copy : []
    }

    /// 끌고 지나가는 동안 매 프레임 불리므로 같은 드래그(같은 changeCount)면 한 번만 읽는다.
    private func droppedURLs(_ info: NSDraggingInfo) -> [URL] {
        let pasteboard = info.draggingPasteboard
        if let cached = droppedURLCache, cached.changeCount == pasteboard.changeCount { return cached.urls }
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self],
                                           options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        droppedURLCache = (pasteboard.changeCount, urls)
        return urls
    }
}

// MARK: - NSOutlineViewDelegate

extension FileListController: NSOutlineViewDelegate {
    // 삼각형 클릭·AppKit 기본 키 처리로 오는 펼치기/접기. 뷰가 스스로 펼치게 두지 않고 모델에
    // 요청만 한다 — 자식은 모델이 읽어야 생기고, 펼침의 진실도 모델이다. 모델이 바뀌면
    // `apply`의 `syncExpansion`이 뷰를 맞춘다. 클릭 추적 루프 안에서 모델을 바꾸면
    // 상위 SwiftUI 재렌더가 클릭을 삼키므로(CLAUDE.md) 다음 턴으로 미룬다.
    func outlineView(_ outlineView: NSOutlineView, shouldExpandItem item: Any) -> Bool {
        guard !isSyncing else { return true }
        guard let node = item as? FileNode else { return false }
        let recursively = NSEvent.modifierFlags.contains(.option)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.model.activate(self.side)
            self.pane.expand(node.item.url, recursively: recursively)
        }
        return false
    }

    func outlineView(_ outlineView: NSOutlineView, shouldCollapseItem item: Any) -> Bool {
        guard !isSyncing else { return true }
        guard let node = item as? FileNode else { return false }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.model.activate(self.side)
            self.pane.collapse(node.item.url)
        }
        return false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode, let tableColumn,
              let column = PaneColumn(identifier: tableColumn.identifier.rawValue) else { return nil }

        if column == .name {
            let cell = (outlineView.makeView(withIdentifier: FileNameCell.reuseID, owner: nil) as? FileNameCell)
                ?? FileNameCell()
            cell.configure(item: node.item, settings: settings)
            return cell
        }

        let id = NSUserInterfaceItemIdentifier("TextCell." + column.identifier)
        let cell = (outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView) ?? {
            let cell = NSTableCellView()
            cell.identifier = id
            let label = NSTextField(labelWithString: "")
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = .byTruncatingTail
            label.textColor = .secondaryLabelColor
            label.alignment = column.isNumeric ? .right : .left
            // 숫자 열은 고정폭 숫자로 — 자릿수가 세로로 맞아 크기를 훑어보기 쉽다
            if column.isNumeric {
                label.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            }
            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }()
        cell.textField?.stringValue = text(for: column, item: node.item)
        return cell
    }

    private func text(for column: PaneColumn, item: FileItem) -> String {
        switch column {
        case .name: item.name
        case .size: item.sizeText
        case .modified: settings.dateText(for: item.modified)
        case .kind: item.kind
        }
    }

    /// 행 배경을 직접 그리는 뷰를 쓴다. 좌우 여백·양끝 라운드가 여기서 나온다.
    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        FileRowView()
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncing else { return }
        let urls = selectedURLs()
        if pane.selection != urls { pane.selection = urls }
        // 이 변경은 여기서 알린다(또는 클릭이면 `clickFinished`가). 뒤따라오는 `apply`가
        // 같은 선택으로 한 번 더 알리지 않도록 기준값을 먼저 맞춰 둔다.
        lastSelection = urls
        // 클릭 처리 중이면 모델의 후속 처리는 `clickFinished`로 미룬다. 추적 루프 안에서
        // `activeSide`를 바꾸면 상위 SwiftUI 재렌더가 하이라이트 커밋을 mouseUp까지 밀어낸다.
        if outlineView?.isHandlingClick == true {
            deferredSelectionNotice = true
            return
        }
        model.activate(side)
        model.selectionChanged(in: side)
    }
}

// MARK: - NSTextFieldDelegate (이름 편집)

extension FileListController: NSTextFieldDelegate {
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)),
              let field = control as? NSTextField, let (cell, node) = cellAndNode(for: field) else { return false }
        isCancellingEdit = true
        control.abortEditing()
        isCancellingEdit = false
        field.stringValue = node.item.name
        finishEditing(cell: cell)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard !isCancellingEdit else { return }
        // 셀을 찾지 못하더라도 편집은 끝난 것이다. 플래그가 남으면 재로드가 영영 보류된다.
        isEditing = false
        guard let field = notification.object as? NSTextField,
              let (cell, node) = cellAndNode(for: field) else { return }
        let newName = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = node.item.url
        // 목록이 보여 줄 진실은 아직 예전 이름이다. 성공하면 새로고침이 새 이름으로 바꾸고,
        // 실패하면 이 값이 그대로 남는다 — 입력하던 글자가 행에 눌러붙지 않게(실측).
        // 미뤄 둔 재로드가 셀을 다른 행에 재사용하기 전이어야 하므로 finishEditing보다 먼저.
        field.stringValue = url.lastPathComponent
        finishEditing(cell: cell)
        guard !newName.isEmpty, newName != url.lastPathComponent else { return }
        // 선택 잇기는 AppModel.rename의 성공 경로가 한다(실패하면 원래 URL에 남는다).
        model.rename(url, to: newName)
    }
}

// MARK: - NSMenuDelegate (헤더 우클릭: 열 표시/숨김)

extension FileListController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let outlineView else { return }
        menu.removeAllItems()
        for tableColumn in outlineView.tableColumns {
            guard let column = PaneColumn(identifier: tableColumn.identifier.rawValue), column != .name else { continue }
            menu.addItem(ActionMenuItem(L(column.titleKey), state: tableColumn.isHidden ? .off : .on) {
                tableColumn.isHidden.toggle()   // 이 패인의 autosave는 여기서 저장된다
                // 두 패인이 같은 autosave 이름을 쓰므로 한쪽만 바꾸면 나중에 저장하는
                // 쪽이 이겨 되돌아간다 — 다른 패인에도 즉시 알려서 같은 상태를 저장하게 한다.
                NotificationCenter.default.post(
                    name: .fileListColumnVisibilityDidChange,
                    object: nil,
                    userInfo: ["identifier": tableColumn.identifier.rawValue, "hidden": tableColumn.isHidden]
                )
            })
        }
    }
}

extension Notification.Name {
    static let fileListColumnVisibilityDidChange = Notification.Name("FileListColumnVisibilityDidChange")
}
