import AppKit
import Foundation
import Observation
import MExplorerCore

enum PaneSide {
    case left, right
}

enum SheetKind: Identifiable {
    case newFolder
    case newFile
    case rename(URL)
    case goTo

    var id: String {
        switch self {
        case .newFolder: "newFolder"
        case .newFile: "newFile"
        case .rename: "rename"
        case .goTo: "goTo"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    let leftPane: PaneModel
    let rightPane: PaneModel
    var activeSide: PaneSide = .left
    var showPreview = true

    private(set) var volumes: [VolumeItem] = []
    private(set) var favorites: [URL] = []
    private(set) var recents: [URL] = []
    let tags: [TagInfo]

    var alertMessage: String?
    var sheet: SheetKind?
    var isBusy = false
    /// 최초 실행 시 권한 설정 시트 표시 (닫으면 다시 뜨지 않음, 메뉴에서 재호출 가능)
    var showPermissionSetup: Bool

    private static let permissionSetupShownKey = "didShowPermissionSetup"

    private static let favoritesKey = "favorites.paths"
    private static let recentsKey = "recents.paths"
    private static let maxRecents = 20

    var activePane: PaneModel { activeSide == .left ? leftPane : rightPane }
    var inactivePane: PaneModel { activeSide == .left ? rightPane : leftPane }

    init() {
        showPermissionSetup = !UserDefaults.standard.bool(forKey: Self.permissionSetupShownKey)
        let home = FileManager.default.homeDirectoryForCurrentUser
        leftPane = PaneModel(url: home)
        rightPane = PaneModel(url: home)
        tags = TagService.finderTags()
        volumes = VolumeService.mountedVolumes()
        loadPersisted()
        leftPane.onVisit = { [weak self] in self?.addRecent($0) }
        rightPane.onVisit = { [weak self] in self?.addRecent($0) }
    }

    func permissionSetupDismissed() {
        UserDefaults.standard.set(true, forKey: Self.permissionSetupShownKey)
        leftPane.refresh()
        rightPane.refresh()
    }

    func pane(for side: PaneSide) -> PaneModel {
        side == .left ? leftPane : rightPane
    }

    func switchPane() {
        activeSide = activeSide == .left ? .right : .left
    }

    // MARK: - 이동

    func openInActivePane(_ url: URL) {
        activePane.navigate(to: url)
    }

    func open(_ item: FileItem, in side: PaneSide) {
        activeSide = side
        var destination = item.url
        if item.isSymlink,
           let resolved = try? URL(resolvingAliasFileAt: item.url) {
            destination = resolved
        }
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: destination.path, isDirectory: &isDirectory)
        if isDirectory.boolValue {
            pane(for: side).navigate(to: destination)
        } else {
            NSWorkspace.shared.open(destination)
        }
    }

    func goTo(path: String) {
        let expanded = (path as NSString).expandingTildeInPath
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            alertMessage = L("Folder not found: %@", path)
            return
        }
        openInActivePane(URL(fileURLWithPath: expanded))
    }

    func selectTag(_ tag: TagInfo) {
        isBusy = true
        Task { @MainActor in
            let urls = await TagService.search(tag: tag.name)
            self.isBusy = false
            self.activePane.showVirtualListing(title: L("Tag: %@", tag.name), urls: urls)
        }
    }

    // MARK: - 파일 작업

    func copySelectionToOtherPane() { transferSelection(move: false) }
    func moveSelectionToOtherPane() { transferSelection(move: true) }

    private func transferSelection(move: Bool) {
        let sources = activePane.selectedURLs
        guard !sources.isEmpty else { return }
        guard inactivePane.virtualTitle == nil else {
            alertMessage = L("Cannot copy or move into a search results pane.")
            return
        }
        let destination = inactivePane.url
        runOperation {
            if move {
                try FileOperations.move(items: sources, to: destination)
            } else {
                try FileOperations.copy(items: sources, to: destination)
            }
        }
    }

    /// 드래그&드롭: 해당 패인 디렉토리로 복사
    func drop(urls: [URL], to side: PaneSide) -> Bool {
        let target = pane(for: side)
        guard target.virtualTitle == nil else { return false }
        let destination = target.url
        let sources = urls.filter {
            $0.deletingLastPathComponent().standardizedFileURL != destination.standardizedFileURL
        }
        guard !sources.isEmpty else { return false }
        runOperation {
            try FileOperations.copy(items: sources, to: destination)
        }
        return true
    }

    func trashSelection() {
        let sources = activePane.selectedURLs
        guard !sources.isEmpty else { return }
        runOperation {
            try FileOperations.trash(items: sources)
        }
    }

    func createFolder(named name: String) {
        let directory = activePane.url
        runOperation {
            try FileOperations.newFolder(named: name, in: directory)
        }
    }

    func createFile(named name: String) {
        let directory = activePane.url
        runOperation {
            try FileOperations.newFile(named: name, in: directory)
        }
    }

    func beginRename() {
        guard let target = activePane.selectedURLs.first else { return }
        sheet = .rename(target)
    }

    func rename(_ url: URL, to newName: String) {
        runOperation {
            try FileOperations.rename(url, to: newName)
        }
    }

    private func runOperation(_ work: @escaping () throws -> Void) {
        isBusy = true
        Task.detached(priority: .userInitiated) {
            let failure: String?
            do {
                try work()
                failure = nil
            } catch {
                failure = error.localizedDescription
            }
            await MainActor.run {
                self.isBusy = false
                if let failure { self.alertMessage = failure }
                self.leftPane.refresh()
                self.rightPane.refresh()
            }
        }
    }

    // MARK: - 사이드바 데이터

    func refreshVolumes() {
        volumes = VolumeService.mountedVolumes()
    }

    func addFavorite(_ url: URL) {
        guard !favorites.contains(url) else { return }
        favorites.append(url)
        persistPaths(favorites, key: Self.favoritesKey)
    }

    func removeFavorite(_ url: URL) {
        favorites.removeAll { $0 == url }
        persistPaths(favorites, key: Self.favoritesKey)
    }

    func clearRecents() {
        recents.removeAll()
        persistPaths(recents, key: Self.recentsKey)
    }

    private func addRecent(_ url: URL) {
        recents.removeAll { $0 == url }
        recents.insert(url, at: 0)
        if recents.count > Self.maxRecents {
            recents.removeLast(recents.count - Self.maxRecents)
        }
        persistPaths(recents, key: Self.recentsKey)
    }

    private func loadPersisted() {
        favorites = loadPaths(key: Self.favoritesKey) ?? Self.defaultFavorites()
        recents = loadPaths(key: Self.recentsKey) ?? []
    }

    private func loadPaths(key: String) -> [URL]? {
        guard let paths = UserDefaults.standard.stringArray(forKey: key) else { return nil }
        return paths.map { URL(fileURLWithPath: $0) }
    }

    private func persistPaths(_ urls: [URL], key: String) {
        UserDefaults.standard.set(urls.map(\.path), forKey: key)
    }

    private static func defaultFavorites() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        var candidates = [home]
        for directory in [FileManager.SearchPathDirectory.desktopDirectory,
                          .documentDirectory, .downloadsDirectory,
                          .applicationDirectory] {
            if let url = fm.urls(for: directory, in: directory == .applicationDirectory ? .localDomainMask : .userDomainMask).first {
                candidates.append(url)
            }
        }
        return candidates.filter { fm.fileExists(atPath: $0.path) }
    }
}
