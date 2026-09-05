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

    private var rawItems: [FileItem] = []
    private var watcher: DirectoryWatcher?

    /// 디렉토리 방문 시 호출됨 (최근 이력 기록용)
    var onVisit: ((URL) -> Void)?

    init(url: URL) {
        self.url = url
        load()
    }

    var selectedURLs: [URL] {
        items.map(\.url).filter { selection.contains($0) }
    }

    var selectedItems: [FileItem] {
        items.filter { selection.contains($0.url) }
    }

    func navigate(to newURL: URL) {
        let standardized = newURL.standardizedFileURL
        guard standardized != url || virtualTitle != nil else { return }
        if virtualTitle == nil { history.visit(from: url) }
        virtualTitle = nil
        url = standardized
        selection.removeAll()
        load()
        onVisit?(standardized)
    }

    func goBack() {
        guard let previous = history.goBack(from: url) else { return }
        virtualTitle = nil
        url = previous
        selection.removeAll()
        load()
    }

    func goForward() {
        guard let next = history.goForward(from: url) else { return }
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
        guard virtualTitle == nil else { return }
        loadItems()
    }

    /// 태그 검색 결과 같은 가상 목록 표시
    func showVirtualListing(title: String, urls: [URL]) {
        history.visit(from: url)
        virtualTitle = title
        watcher = nil
        selection.removeAll()
        rawItems = urls.map(DirectoryLister.item(for:))
        errorText = nil
        applySort()
    }

    private func load() {
        loadItems()
        watcher = DirectoryWatcher(url: url) { [weak self] in
            self?.refresh()
        }
    }

    private func loadItems() {
        do {
            rawItems = try DirectoryLister.list(url, showHidden: showHidden)
            errorText = nil
        } catch {
            rawItems = []
            errorText = error.localizedDescription
        }
        applySort()
    }

    private func applySort() {
        var source = rawItems
        if !SettingsStore.shared.showDSStore {
            source = source.filter { $0.name != ".DS_Store" }
        }
        items = DirectoryLister.sorted(source, using: sortOrder,
                                       foldersFirst: SettingsStore.shared.keepFoldersOnTop)
    }

    /// 설정 변경 등으로 현재 목록만 재정렬
    func resort() {
        applySort()
    }
}
