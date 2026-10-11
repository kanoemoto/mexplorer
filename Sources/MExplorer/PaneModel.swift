import Foundation
import Observation
import MExplorerCore

/// 패인 하나의 상태: 현재 경로, 항목, 선택, 정렬, 히스토리.
@MainActor
@Observable
final class PaneModel {
    private(set) var url: URL
    private(set) var items: [FileItem] = []
    var selection = Set<URL>()
    var sortOrder = [KeyPathComparator(\FileItem.name, comparator: .localizedStandard)] {
        didSet { applySort() }
    }
    var showHidden = false {
        didSet { refresh() }
    }
    private(set) var history = NavigationHistory()
    /// 태그 검색 결과 등 가상 목록 모드일 때의 제목 (nil이면 일반 디렉토리)
    private(set) var virtualTitle: String?
    private(set) var errorText: String?

    /// 펼친 폴더(목록 안 트리). 현재 폴더 기준이며, 떠날 때 `expansionMemory`에 맡겨 둔다.
    private(set) var expanded = Set<URL>()
    /// 펼친 폴더의 내용(정렬·필터 적용). 키는 폴더 항목의 URL.
    private(set) var children: [URL: [FileItem]] = [:]

    private var rawItems: [FileItem] = []
    private var rawChildren: [URL: [FileItem]] = [:]
    private var watcher: DirectoryWatcher?
    private var childWatchers: [URL: DirectoryWatcher] = [:]
    /// 폴더별로 마지막에 펼쳐 두었던 것. 패인마다 세션 동안만 기억한다(뒤로가기로 돌아오면 복원).
    private var expansionMemory: [URL: Set<URL>] = [:]
    /// ⌥로 하위까지 펼칠 때 한 번에 여는 폴더 수의 상한. 폴더마다 감시자(파일 디스크립터)가
    /// 하나씩 붙고 동기로 읽으므로, 홈 폴더 같은 곳에서 끝없이 펼치지 않게 막는다.
    static let recursiveExpansionLimit = 200

    /// 디렉토리 방문 시 호출됨 (최근 이력 기록용)
    var onVisit: ((URL) -> Void)?

    init(url: URL) {
        self.url = url
        load()
    }

    /// 화면에 보이는 순서의 전체 항목(펼친 폴더의 내용 포함).
    var visibleItems: [FileItem] {
        FileTree.visibleItems(root: items, children: children, expanded: expanded)
    }

    /// 작업 대상. 펼친 폴더와 그 안의 항목을 함께 골랐으면 안쪽은 뺀다 —
    /// 폴더를 옮긴 뒤 안쪽 항목에서 "없음" 오류가 나거나 두 번 복사된다.
    var selectedURLs: [URL] {
        FileTree.removingDescendants(visibleItems.map(\.url).filter { selection.contains($0) })
    }

    /// 표시용(미리보기·선택 개수). 고른 그대로다.
    var selectedItems: [FileItem] {
        visibleItems.filter { selection.contains($0.url) }
    }

    func item(for url: URL) -> FileItem? {
        visibleItems.first { $0.url == url }
    }

    func navigate(to newURL: URL) {
        let standardized = newURL.standardizedFileURL
        guard standardized != url || virtualTitle != nil else { return }
        if virtualTitle == nil { history.visit(from: url) }
        leaveFolder()
        virtualTitle = nil
        url = standardized
        selection.removeAll()
        load()
        onVisit?(standardized)
    }

    func goBack() {
        guard let previous = history.goBack(from: url) else { return }
        leaveFolder()
        virtualTitle = nil
        url = previous
        selection.removeAll()
        load()
    }

    func goForward() {
        guard let next = history.goForward(from: url) else { return }
        leaveFolder()
        virtualTitle = nil
        url = next
        selection.removeAll()
        load()
    }

    func goUp() {
        guard url.path != "/" else { return }
        navigate(to: url.deletingLastPathComponent())
    }

    func refresh() {
        guard virtualTitle == nil else {
            // 가상 목록은 다시 만들 수 없지만, 그 안에서 펼친 폴더는 실제 폴더다.
            reloadExpandedChildren()
            applySort()
            return
        }
        loadItems()
    }

    /// 태그 검색 결과 같은 가상 목록 표시
    func showVirtualListing(title: String, urls: [URL]) {
        beginVirtualListing(title: title)
        appendVirtualItems(urls.map(DirectoryLister.item(for:)))
    }

    /// 스트리밍 검색용: 빈 가상 목록으로 전환하고 결과를 기다린다.
    /// history.visit은 여기서 한 번만 일어나야 하므로 배치마다 부르지 않는다.
    func beginVirtualListing(title: String) {
        history.visit(from: url)
        leaveFolder()
        virtualTitle = title
        watcher = nil
        selection.removeAll()
        rawItems = []
        errorText = nil
        applySort()
    }

    /// 스트리밍 검색 결과 한 배치를 현재 가상 목록에 덧붙인다.
    func appendVirtualItems(_ newItems: [FileItem]) {
        guard virtualTitle != nil, !newItems.isEmpty else { return }
        rawItems.append(contentsOf: newItems)
        applySort()
    }

    private func load() {
        loadItems(restoring: expansionMemory[url] ?? [])
        watcher = DirectoryWatcher(url: url) { [weak self] in
            self?.refresh()
        }
    }

    private func loadItems(restoring remembered: Set<URL> = []) {
        do {
            rawItems = try DirectoryLister.list(url, showHidden: showHidden)
            errorText = nil
        } catch {
            rawItems = []
            errorText = error.localizedDescription
        }
        if remembered.isEmpty {
            reloadExpandedChildren()
        } else {
            // 부모부터 다시 펼친다. 그새 사라진 폴더는 `loadChildren`이 걸러낸다.
            for folder in FileTree.restorationOrder(remembered, root: url) {
                let parentVisible = rawItems.contains { $0.url == folder }
                    || expanded.contains { rawChildren[$0]?.contains { $0.url == folder } == true }
                if parentVisible { _ = loadChildren(of: folder) }
            }
        }
        applySort()
    }

    private func applySort() {
        items = sortedForDisplay(rawItems)
        children = rawChildren.mapValues(sortedForDisplay)
    }

    private func sortedForDisplay(_ list: [FileItem]) -> [FileItem] {
        var source = list
        if !SettingsStore.shared.showDSStore {
            source = source.filter { $0.name != ".DS_Store" }
        }
        return DirectoryLister.sorted(source, using: sortOrder,
                                      foldersFirst: SettingsStore.shared.keepFoldersOnTop)
    }

    func selectAll() {
        selection = Set(visibleItems.map(\.url))
    }

    // MARK: - 폴더 펼침

    func isExpanded(_ folder: URL) -> Bool { expanded.contains(folder) }

    /// 폴더를 펼친다. `recursively`면 하위 폴더도 (상한까지) 모두 펼친다.
    func expand(_ folder: URL, recursively: Bool = false) {
        do {
            try loadChildrenOrThrow(of: folder)
        } catch {
            // 권한이 없거나 그새 지워진 폴더. 조용히 아무 일도 안 하면 왜 안 열리는지 모른다.
            errorText = error.localizedDescription
            return
        }
        errorText = nil   // 앞서 실패한 펼치기의 안내를 지운다(루트를 못 읽었다면 펼칠 폴더도 없다)
        if recursively {
            var queue = rawChildren[folder]?.filter(Self.isExpandable) ?? []
            var opened = 1
            while !queue.isEmpty, opened < Self.recursiveExpansionLimit {
                let next = queue.removeFirst()
                guard loadChildren(of: next.url) else { continue }
                opened += 1
                queue.append(contentsOf: rawChildren[next.url]?.filter(Self.isExpandable) ?? [])
            }
        }
        applySort()
    }

    /// 폴더를 접는다. 그 아래에서 펼친 것도 잊고, 안에 숨게 된 선택은 이 폴더로 옮긴다.
    func collapse(_ folder: URL) {
        guard expanded.contains(folder) else { return }
        dropExpansion(of: folder)
        selection = FileTree.selection(selection, afterCollapsing: folder)
        applySort()
    }

    static func isExpandable(_ item: FileItem) -> Bool {
        item.isDirectory && !item.isPackage
    }

    /// 폴더 내용을 읽어 펼친 상태로 둔다. 읽지 못하면(권한·삭제) 펼치지 않는다.
    @discardableResult
    private func loadChildren(of folder: URL) -> Bool {
        (try? loadChildrenOrThrow(of: folder)) != nil
    }

    private func loadChildrenOrThrow(of folder: URL) throws {
        let list: [FileItem]
        do {
            list = try DirectoryLister.list(folder, showHidden: showHidden)
        } catch {
            dropExpansion(of: folder)
            throw error
        }
        rawChildren[folder] = list
        expanded.insert(folder)
        if childWatchers[folder] == nil {
            childWatchers[folder] = DirectoryWatcher(url: folder) { [weak self] in
                self?.childFolderChanged(folder)
            }
        }
    }

    private func childFolderChanged(_ folder: URL) {
        guard expanded.contains(folder) else { return }
        _ = loadChildren(of: folder)
        pruneVanishedExpansion()
        applySort()
    }

    /// 새로고침·숨김 파일 토글 때 펼친 폴더도 다시 읽는다.
    private func reloadExpandedChildren() {
        // 얕은 것부터 한 번씩. 가상 목록에서 펼친 폴더처럼 현재 폴더 밖의 것도 포함한다.
        let byDepth = expanded.sorted { $0.pathComponents.count < $1.pathComponents.count }
        for folder in byDepth where expanded.contains(folder) {
            _ = loadChildren(of: folder)
        }
        pruneVanishedExpansion()
    }

    /// 이름이 바뀌었거나 지워져 더 이상 목록에 없는 폴더의 펼침 기록을 버린다.
    private func pruneVanishedExpansion() {
        let listed = Set(rawItems.map(\.url)).union(rawChildren.values.flatMap { $0.map(\.url) })
        for folder in expanded where !listed.contains(folder) {
            dropExpansion(of: folder)
        }
    }

    private func dropExpansion(of folder: URL) {
        let remaining = FileTree.removingSubtree(folder, from: expanded)
        for gone in expanded.subtracting(remaining) {
            rawChildren[gone] = nil
            childWatchers[gone] = nil
        }
        expanded = remaining
    }

    /// 다른 폴더로 떠나기 전: 실제 폴더였다면 펼침을 기억해 두고, 트리 상태를 비운다.
    private func leaveFolder() {
        if virtualTitle == nil {
            expansionMemory[url] = expanded.isEmpty ? nil : expanded
        }
        expanded = []
        rawChildren = [:]
        children = [:]
        childWatchers = [:]
    }

    /// 설정 변경 등으로 현재 목록만 재정렬
    func resort() {
        applySort()
    }
}
