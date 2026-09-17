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
    private var nodeByURL: [URL: FileNode] = [:]
    private var lastItems: [FileItem] = []
    private var lastSortOrder: [KeyPathComparator<FileItem>] = []
    private var isSyncing = false
    /// 첫 `apply`가 끝났는가. 그 전의 델리게이트 콜백은 뷰 구성 중(autosave 복원 등)에 온 것이다.
    private var hasApplied = false

    private var pane: PaneModel { model.pane(for: side) }

    init(model: AppModel, side: PaneSide) {
        self.model = model
        self.side = side
    }

    // MARK: - 구성

    var nameColumnIndex: Int {
        outlineView?.column(withIdentifier: NSUserInterfaceItemIdentifier(PaneColumn.name.identifier)) ?? 0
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
        view.onKey = { [weak self] event in
            self?.handleKey(event) ?? false
        }

        for column in PaneColumn.allCases {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.identifier))
            tableColumn.title = L(column.titleKey)
            tableColumn.width = column.defaultWidth
            tableColumn.minWidth = column.minWidth
            tableColumn.resizingMask = [.userResizingMask, .autoresizingMask]
            tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: column.identifier, ascending: true)
            if column.isNumeric { tableColumn.headerCell.alignment = .right }
            view.addTableColumn(tableColumn)
        }
        view.outlineTableColumn = view.tableColumns[nameColumnIndex]
    }

    // MARK: - 모델 → 뷰

    func apply(items: [FileItem], selection: Set<URL>, sortOrder: [KeyPathComparator<FileItem>]) {
        guard let outlineView else { return }
        isSyncing = true
        defer { isSyncing = false }

        if items != lastItems {
            rebuildNodes(items)
            lastItems = items
            outlineView.reloadData()
        }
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
        hasApplied = true
    }

    /// 같은 URL의 노드는 재사용한다. 나중에 펼침 상태를 잃지 않기 위해서다.
    private func rebuildNodes(_ items: [FileItem]) {
        var next: [URL: FileNode] = [:]
        nodes = items.map { item in
            let node = nodeByURL[item.url] ?? FileNode(item: item)
            node.item = item
            next[item.url] = node
            return node
        }
        nodeByURL = next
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
        guard let key = Key(rawValue: event.keyCode),
              event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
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
            guard settings.arrowKeyNavigation else { return false }
            model.activate(side)
            pane.goBack()
            return true
        case .right:
            guard settings.arrowKeyNavigation, !selection.isEmpty else { return false }
            model.open(urls: selection, in: side)
            return true
        }
    }

    /// Task 6에서 실제 편집으로 채운다.
    func beginEditing(url: URL) {}

    // MARK: - 클릭

    /// super.mouseDown이 끝난 뒤. 이제 뷰를 다시 그려도 클릭을 잃지 않는다.
    private func clickFinished(wasSoleSelection: Bool, event: NSEvent) {
        model.activate(side)
    }

    @objc private func doubleClicked(_ sender: Any?) {
        guard let outlineView, outlineView.clickedRow >= 0 else { return }
        let urls = selectedURLs()
        guard !urls.isEmpty else { return }
        model.open(urls: urls, in: side)
    }
}

// MARK: - NSOutlineViewDataSource

extension FileListController: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? nodes.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        nodes[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        false   // 폴더 펼침은 다음 스펙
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
}

// MARK: - NSOutlineViewDelegate

extension FileListController: NSOutlineViewDelegate {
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

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncing else { return }
        let urls = selectedURLs()
        if pane.selection != urls { pane.selection = urls }
        model.activate(side)
        model.selectionChanged(in: side)
    }
}
