import AppKit
import Foundation
import Observation
import MExplorerCore

enum PaneSide {
    case left, right
}

struct PendingDrop {
    let sources: [URL]
    let destination: URL
    let move: Bool
}

/// 대기열의 이동·복사 작업 하나. 이름 충돌 정책은 요청할 때 정해 둔다.
struct TransferJob: Identifiable, Sendable {
    let id = UUID()
    let sources: [URL]
    let destination: URL
    let move: Bool
    let resolution: ConflictResolution
    let control = TransferControl()
}

/// 다른 볼륨 이동에서 복사는 됐는데 원본을 지우지 못했다. 보고 문구가 달라야 해서 따로 둔다.
struct SourceRemovalFailed: Error {
    let reason: String
}

/// 이름이 겹쳐 사용자의 결정을 기다리는 복사/이동.
/// 항목마다 묻지 않고 한 번 물어 전체에 같은 정책을 적용한다.
struct PendingTransfer {
    let sources: [URL]
    let destination: URL
    let move: Bool
    let conflicts: [URL]
}

/// 복사 스레드와 메인 액터가 함께 보는 취소 플래그.
/// copyfile 콜백은 백그라운드에서 동기로 불리므로 메인 액터 상태를 직접 볼 수 없다.
final class TransferControl: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

/// 복사/이동 진행 상황 (ForkLift식 표시용)
struct TransferProgress {
    var isMove: Bool
    var totalBytes: Int64
    var copiedBytes: Int64
    var index: Int
    var count: Int
    var currentName: String
    /// 대상 폴더 이름(패널 제목줄)
    var destinationName: String
    /// 기다리는 작업들. 패널이 한 줄씩 보여 주고 ×로 뺄 수 있다.
    var queued: [QueuedTransferSummary]

    var fraction: Double {
        totalBytes > 0 ? min(1, Double(copiedBytes) / Double(totalBytes)) : 0
    }
}

/// 진행 패널의 대기 목록 한 줄.
struct QueuedTransferSummary: Identifiable {
    let id: UUID
    let isMove: Bool
    let count: Int
    let destinationName: String

    init(_ job: TransferJob) {
        id = job.id
        isMove = job.move
        count = job.sources.count
        destinationName = job.destination.lastPathComponent
    }
}

enum SheetKind: Identifiable {
    case newFolder
    case newFile
    case goTo
    case info(URL)
    case search
    case saveWorkspace
    case renameWorkspace(Workspace)
    case batchRename

    var id: String {
        switch self {
        case .newFolder: "newFolder"
        case .newFile: "newFile"
        case .goTo: "goTo"
        case .info: "info"
        case .search: "search"
        case .saveWorkspace: "saveWorkspace"
        case .renameWorkspace: "renameWorkspace"
        case .batchRename: "batchRename"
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
    private(set) var workspaces: [Workspace] = []
    let tags: [TagInfo]

    var alertMessage: String?
    var sheet: SheetKind?
    /// 메뉴에서 들어온 인라인 이름 변경 요청. 활성 패인의 목록이 처리한 뒤 nil로 되돌린다.
    var inlineRenameRequest: URL?
    var isBusy = false
    var isSearching = false
    var pendingDrop: PendingDrop?
    var pendingTransfer: PendingTransfer?
    var transfer: TransferProgress?
    /// 실행 중인 작업과 기다리는 작업. 진행 패널이 대기 목록을 보여 준다.
    private(set) var transferQueue = TransferQueue<TransferJob>()
    /// 최초 실행 시 권한 설정 시트 표시 (닫으면 다시 뜨지 않음, 메뉴에서 재호출 가능)
    var showPermissionSetup: Bool

    private var searchTask: Task<Void, Never>?
    private var searchGeneration = 0

    /// 선택 항목이 가진 Finder 태그. 메뉴바 Tags 체크 표시가 매번 xattr을 읽지 않도록 캐시한다.
    private(set) var selectionTags: Set<String> = []
    /// 태그 계산은 선택 항목마다 xattr을 읽으므로 과도한 선택에서는 건너뛴다.
    private static let maxTaggedSelection = 100

    /// "다음으로 열기" 후보 캐시. LaunchServices 질의가 비싸서 확장자별로 재사용한다.
    @ObservationIgnored private var applicationCache: [String: [URL]] = [:]
    /// 붙여넣기 가능 여부 캐시. 메뉴가 다시 그려질 때마다 페이스트보드를 읽지 않도록 한다.
    @ObservationIgnored private var pasteboardChangeCount = -1
    @ObservationIgnored private var cachedCanPaste = false

    private static let permissionSetupShownKey = "didShowPermissionSetup"

    private static let favoritesKey = "favorites.paths"
    private static let recentsKey = "recents.paths"
    private static let workspacesKey = "workspaces.json"
    /// 저장 한도. 표시 건수(`SettingsStore.recentsLimit`)를 나중에 올려도 더 보이도록 넉넉히 둔다.
    static let maxRecents = 50

    var activePane: PaneModel { activeSide == .left ? leftPane : rightPane }
    var inactivePane: PaneModel { activeSide == .left ? rightPane : leftPane }

    private static let sessionLeftKey = "session.left"
    private static let sessionRightKey = "session.right"

    init() {
        showPermissionSetup = !UserDefaults.standard.bool(forKey: Self.permissionSetupShownKey)
        let home = FileManager.default.homeDirectoryForCurrentUser
        let (leftURL, rightURL) = Self.initialPanePaths(home: home)
        leftPane = PaneModel(url: leftURL)
        rightPane = PaneModel(url: rightURL)
        tags = TagService.finderTags()
        volumes = VolumeService.mountedVolumes()
        loadPersisted()
        leftPane.onVisit = { [weak self] in self?.addRecent($0); self?.saveSession() }
        rightPane.onVisit = { [weak self] in self?.addRecent($0); self?.saveSession() }
        SettingsStore.shared.onListingAffectingChange = { [weak self] in
            self?.leftPane.resort()
            self?.rightPane.resort()
        }
    }

    /// 텍스트 편집 중이면 표준 편집 동작을 응답자 체인으로 넘긴다. 넘겼으면 true.
    ///
    /// SwiftUI TextField에 포커스가 있을 때 firstResponder는 필드 에디터
    /// (`NSTextView` → `NSText` 하위)다. 이때 ⌘C/⌘V/⌘A는 패인이 아니라
    /// 그 텍스트로 가야 한다.
    ///
    /// 포커스가 가는 즉시 필드 에디터가 firstResponder가 되므로 이 검사는 정확하다.
    /// `NSText.didBeginEditingNotification`은 **첫 입력이 있어야** 오기 때문에
    /// 메뉴 비활성 조건으로 쓸 수 없다(시트를 열자마자 붙여넣기가 막혔던 원인).
    private func forwardToTextEditor(_ selector: Selector) -> Bool {
        guard NSApp.keyWindow?.firstResponder is NSText else { return false }
        return NSApp.sendAction(selector, to: nil, from: nil)
    }

    /// 설정된 형식으로 경로를 클립보드에 복사
    func copyPathToPasteboard(urls: [URL]) {
        guard !urls.isEmpty else { return }
        let settings = SettingsStore.shared
        let text = urls.map { settings.pathCopyStyle.format($0) }
            .joined(separator: settings.pathJoin.separator)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func permissionSetupDismissed() {
        UserDefaults.standard.set(true, forKey: Self.permissionSetupShownKey)
        leftPane.refresh()
        rightPane.refresh()
    }

    func pane(for side: PaneSide) -> PaneModel {
        side == .left ? leftPane : rightPane
    }

    // MARK: - 세션 복원

    private static func initialPanePaths(home: URL) -> (URL, URL) {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "restoreLastSession"),
              let left = defaults.string(forKey: sessionLeftKey),
              let right = defaults.string(forKey: sessionRightKey) else {
            return (home, home)
        }
        let fm = FileManager.default
        func dir(_ path: String) -> URL {
            var isDir: ObjCBool = false
            return fm.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
                ? URL(fileURLWithPath: path) : home
        }
        return (dir(left), dir(right))
    }

    private func saveSession() {
        UserDefaults.standard.set(leftPane.url.path, forKey: Self.sessionLeftKey)
        UserDefaults.standard.set(rightPane.url.path, forKey: Self.sessionRightKey)
    }

    // MARK: - 외부 앱에서 열기

    func openInTerminal(_ url: URL) {
        let folder = isDirectory(url) ? url : url.deletingLastPathComponent()
        openExternally([folder], with: SettingsStore.shared.terminalApp)
    }

    func openInTextEditor(_ url: URL) {
        openExternally([url], with: SettingsStore.shared.editorApp)
    }

    /// 지정 앱으로 열되, 실패하면 이유를 알려 준다(설정한 앱이 폴더를 못 받는 경우 등).
    private func openExternally(_ urls: [URL], with app: URL) {
        NSWorkspace.shared.open(urls, withApplicationAt: app,
                                configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            guard let error else { return }
            Task { @MainActor in self?.alertMessage = error.localizedDescription }
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    func switchPane() {
        activate(activeSide == .left ? .right : .left)
    }

    // MARK: - 이동

    func openInActivePane(_ url: URL) {
        activePane.navigate(to: url)
    }

    func open(_ item: FileItem, in side: PaneSide) {
        activate(side)
        var destination = item.url
        if item.isSymlink || item.isAlias,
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

    // MARK: - 검색

    func beginSearch() {
        activeSide = activeSide  // 현재 활성 패인 유지
        sheet = .search
    }

    /// 활성 패인의 현재 폴더를 재귀 검색해 결과를 찾는 대로 가상 목록에 흘려보낸다.
    func runSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        let root = activePane.url
        let side = activeSide
        let options = SettingsStore.shared.searchOptions
        searchTask?.cancel()
        // 취소한 이전 검색의 늦은 배치가 새 검색 결과에 섞이지 않도록 세대를 센다.
        searchGeneration += 1
        let generation = searchGeneration
        isSearching = true
        pane(for: side).beginVirtualListing(title: L("Search: %@", trimmed))

        searchTask = Task.detached(priority: .userInitiated) {
            FileSearchService.stream(root: root, query: trimmed, options: options) {
                Task.isCancelled
            } onBatch: { batch in
                let items = batch.map(DirectoryLister.item(for:))
                Task { @MainActor in
                    guard self.searchGeneration == generation else { return }
                    self.pane(for: side).appendVirtualItems(items)
                }
            }
            await MainActor.run {
                guard self.searchGeneration == generation else { return }
                self.isSearching = false
            }
        }
    }

    /// 취소 시 지금까지 찾은 결과는 그대로 둔다.
    func cancelSearch() {
        searchTask?.cancel()
        searchGeneration += 1
        isSearching = false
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
        performTransfer(sources: sources, to: inactivePane.url, move: move)
    }

    /// 실행 중인 작업을 취소한다. 대기 중인 작업은 그대로 이어서 실행된다.
    func cancelTransfer() {
        transferQueue.current?.control.cancel()
    }

    /// 대기 중인 작업 하나를 뺀다.
    func cancelQueuedTransfer(id: UUID) {
        transferQueue.remove(id: id)
        transfer?.queued = transferQueue.waiting.map(QueuedTransferSummary.init)
    }

    /// 이름이 겹치면 먼저 묻고, 아니면 바로 대기열에 넣는다.
    private func performTransfer(sources: [URL], to destination: URL, move: Bool) {
        // 폴더를 자기 자신이나 자기 하위로 넣는 것은 드롭만이 아니라 모든 경로에서 막는다.
        // (그대로 두면 복사는 끝없이 깊어지고, 이동은 FileManager 오류로 끝난다.)
        if sources.contains(where: { Self.isSameOrAncestor($0, of: destination) }) {
            alertMessage = L("A folder can't be copied or moved into itself.")
            return
        }
        let conflicts = FileOperations.conflicts(for: sources, in: destination)
        guard SettingsStore.shared.confirmOverwrite, !conflicts.isEmpty else {
            runTransfer(sources: sources, to: destination, move: move, resolution: .keepBoth)
            return
        }
        pendingTransfer = PendingTransfer(sources: sources, destination: destination,
                                          move: move, conflicts: conflicts)
    }

    private static func isSameOrAncestor(_ source: URL, of destination: URL) -> Bool {
        source.standardizedFileURL.pathComponents == destination.standardizedFileURL.pathComponents
            || FileTree.isDescendant(destination, of: source)
    }

    func resolvePendingTransfer(_ resolution: ConflictResolution) {
        guard let pending = pendingTransfer else { return }
        pendingTransfer = nil
        runTransfer(sources: pending.sources, to: pending.destination,
                    move: pending.move, resolution: resolution)
    }

    func cancelPendingTransfer() {
        pendingTransfer = nil
    }

    /// 대기열에 넣는다. 실행 중인 작업이 없으면 바로 시작한다.
    private func runTransfer(sources: [URL], to destination: URL, move: Bool,
                             resolution: ConflictResolution) {
        let job = TransferJob(sources: sources, destination: destination, move: move, resolution: resolution)
        if transferQueue.enqueue(job) {
            start(job)
        } else {
            transfer?.queued = transferQueue.waiting.map(QueuedTransferSummary.init)
        }
    }

    /// 작업 하나를 진행 표시와 함께 실행한다.
    /// 같은 볼륨이면 clonefile/rename으로 즉시 끝나므로 기존 빠른 경로를 그대로 쓰고,
    /// 다른 볼륨일 때만 copyfile로 바이트 단위 진행을 받는다.
    /// 항목 하나가 실패하면 기록하고 계속한다. 나머지도 모두 실패할 오류(디스크 부족·대상 사라짐)에서만 멈춘다.
    private func start(_ job: TransferJob) {
        let sources = job.sources, destination = job.destination, move = job.move
        let resolution = job.resolution, control = job.control
        transfer = TransferProgress(isMove: move, totalBytes: 0, copiedBytes: 0,
                                    index: 0, count: sources.count, currentName: "",
                                    destinationName: destination.lastPathComponent,
                                    queued: transferQueue.waiting.map(QueuedTransferSummary.init))
        Task.detached(priority: .userInitiated) {
            var failures: [(name: String, error: Error)] = []
            var stoppedEarly = false
            // 대상 폴더에 쓸 수 없으면 항목마다 같은 오류가 날 뿐이다 — 시작 전에 한 번만 알린다.
            // 항목 실패 보고("3개 중 1개…")로 보내면 대상 폴더가 항목처럼 보여 틀린 말이 된다.
            let writable = FileManager.default.isWritableFile(atPath: destination.path)
            if !writable {
                await MainActor.run {
                    self.appendAlert(L("Can't write to “%@”. Nothing was copied or moved.",
                                       destination.lastPathComponent))
                }
            } else {
                let sizes = sources.map { Self.itemSize($0) }
                let total = sizes.reduce(0, +)
                await MainActor.run { self.transfer?.totalBytes = total }
                // 전체의 0.5%마다(최소 4MiB) 갱신해 메인 액터로 너무 자주 넘어가지 않게 한다.
                let step = max(FileCopier.defaultProgressStep, total / 200)

                var copied: Int64 = 0
                for (i, source) in sources.enumerated() {
                    if control.isCancelled { break }
                    await MainActor.run {
                        self.transfer?.index = i + 1
                        self.transfer?.currentName = source.lastPathComponent
                    }
                    let base = copied
                    do {
                        try Self.transferOne(source, to: destination, move: move,
                                             resolution: resolution,
                                             control: control, progressStep: step) { bytes in
                            Task { @MainActor in self.transfer?.copiedBytes = base + bytes }
                        }
                    } catch is CancellationError {
                        break
                    } catch {
                        failures.append((source.lastPathComponent, error))
                        let destinationExists = FileManager.default.fileExists(atPath: destination.path)
                        if TransferFailure.isFatal(error, destinationExists: destinationExists) {
                            stoppedEarly = i < sources.count - 1
                            break
                        }
                    }
                    copied += sizes[i]
                    let progressValue = copied
                    await MainActor.run { self.transfer?.copiedBytes = progressValue }
                }
            }
            let report = failures
            let stopped = stoppedEarly
            await MainActor.run {
                if !report.isEmpty {
                    self.appendAlert(self.failureReport(report, total: sources.count,
                                                        move: move, stoppedEarly: stopped))
                } else if SettingsStore.shared.soundEffects, !control.isCancelled {
                    NSSound(named: "Pop")?.play()
                }
                self.leftPane.refresh()
                self.rightPane.refresh()
                if let next = self.transferQueue.finishCurrent() {
                    self.start(next)
                } else {
                    self.transfer = nil
                }
            }
        }
    }

    /// "3개 중 1개를 복사하지 못했습니다" + 항목별 이유(최대 10개).
    private func failureReport(_ failures: [(name: String, error: Error)], total: Int,
                               move: Bool, stoppedEarly: Bool) -> String {
        let limit = 10
        var lines = [move ? L("%1$d of %2$d items could not be moved.", failures.count, total)
                          : L("%1$d of %2$d items could not be copied.", failures.count, total)]
        for failure in failures.prefix(limit) {
            let reason = (failure.error as? SourceRemovalFailed).map {
                L("Copied, but the original could not be removed: %@", $0.reason)
            } ?? failure.error.localizedDescription
            lines.append("• \(failure.name) — \(reason)")
        }
        if failures.count > limit {
            lines.append(L("…and %d more", failures.count - limit))
        }
        if stoppedEarly {
            lines.append(L("The remaining items were not processed."))
        }
        return lines.joined(separator: "\n")
    }

    /// 알림이 이미 떠 있으면 덮어쓰지 않고 뒤에 잇는다(대기열의 여러 작업이 실패한 경우).
    private func appendAlert(_ message: String) {
        if let existing = alertMessage {
            alertMessage = existing + "\n\n" + message
        } else {
            alertMessage = message
        }
    }

    /// 항목 하나 옮기기. 볼륨이 같으면 빠른 경로, 다르면 진행을 보고하는 copyfile.
    nonisolated private static func transferOne(
        _ source: URL, to destination: URL, move: Bool,
        resolution: ConflictResolution,
        control: TransferControl, progressStep: Int64,
        onProgress: @escaping (Int64) -> Void
    ) throws {
        guard !VolumeService.isSameVolume(source, destination) else {
            if move {
                try FileOperations.move(items: [source], to: destination, resolution: resolution)
            } else {
                try FileOperations.copy(items: [source], to: destination, resolution: resolution)
            }
            return
        }
        let written = try FileCopier.copy(from: source, into: destination,
                                          resolution: resolution, progressStep: progressStep,
                                          shouldCancel: { control.isCancelled },
                                          onProgress: onProgress)
        // 건너뛴 항목은 원본을 지우면 안 된다.
        guard written != nil else { return }
        // 볼륨이 다른 이동은 복사가 끝난 뒤 원본을 지운다.
        if move {
            do {
                try FileManager.default.removeItem(at: source)
            } catch {
                throw SourceRemovalFailed(reason: error.localizedDescription)
            }
        }
    }

    nonisolated private static func itemSize(_ url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        if values?.isDirectory == true { return FolderSize.calculate(at: url) }
        return Int64(values?.fileSize ?? 0)
    }

    /// 드래그&드롭: 해당 패인의 현재 디렉토리로 복사·이동
    func drop(urls: [URL], to side: PaneSide, move: Bool) -> Bool {
        let target = pane(for: side)
        guard target.virtualTitle == nil else { return false }
        return drop(urls: urls, destination: target.url, move: move)
    }

    /// 드래그&드롭: 지정한 폴더로 복사·이동. 목록의 폴더 행 위에 놓았을 때 쓴다.
    /// 복사인지 이동인지는 `DropOperation.resolve`로 목록이 정해 넘긴다(Finder 규칙).
    func drop(urls: [URL], destination: URL, move: Bool) -> Bool {
        guard DropTarget.isValid(sources: urls, destination: destination) else { return false }
        // 일부만 이미 그 폴더에 있는 경우는 유효하다 — 그 항목만 걸러내고 나머지를 옮긴다.
        let sources = urls.filter {
            $0.deletingLastPathComponent().standardizedFileURL != destination.standardizedFileURL
        }
        guard !sources.isEmpty else { return false }
        if SettingsStore.shared.confirmDrops {
            pendingDrop = PendingDrop(sources: sources, destination: destination, move: move)
        } else {
            performTransfer(sources: sources, to: destination, move: move)
        }
        return true
    }

    func confirmPendingDrop() {
        guard let drop = pendingDrop else { return }
        pendingDrop = nil
        performTransfer(sources: drop.sources, to: drop.destination, move: drop.move)
    }

    func cancelPendingDrop() {
        pendingDrop = nil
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

    /// 이름 변경은 시트가 아니라 목록 안에서 한다. 활성 패인의 목록이 요청을 받아 편집을 연다.
    func beginRename() {
        // 판정과 대상을 같은 값에서 가져온다. `selection`은 목록에서 사라진 URL이 남아 있을 수
        // 있는 날것이라, 이쪽으로 개수를 세면 실제로 고칠 항목과 어긋나 조용히 아무 일도 안 한다.
        guard activePane.selectedURLs.count == 1,
              let target = activePane.selectedURLs.first else { return }
        inlineRenameRequest = target
    }

    func beginBatchRename() {
        guard !activePane.selectedURLs.isEmpty else { return }
        sheet = .batchRename
    }

    /// 활성 패인 선택 항목들을 옵션에 따라 일괄 이름 변경
    func batchRename(options: BatchRenameOptions) {
        let sources = activePane.selectedURLs
        guard !sources.isEmpty else { return }
        let names = sources.map(\.lastPathComponent)
        let newNames = BatchRename.newNames(for: names, options: options)
        runOperation {
            try FileOperations.renameAll(zip(sources, newNames).map { (url: $0, newName: $1) })
        }
    }

    func rename(_ url: URL, to newName: String, allowHidden: Bool = false) {
        if !allowHidden,
           FileOperations.renameProblem(from: url.lastPathComponent, to: newName) == .wouldBecomeHidden {
            confirmHiddenRename(url, to: newName)
            return
        }
        let newURL = url.deletingLastPathComponent().appendingPathComponent(newName)
        runOperation {
            try FileOperations.rename(url, to: newName, allowHidden: allowHidden)
        } onSuccess: {
            // 성공했을 때만 바뀐 이름으로 선택을 잇는다 — 실패하면 원래 URL에 남는다(스펙 §6).
            for pane in [self.leftPane, self.rightPane] where pane.selection.contains(url) {
                pane.selection = [newURL]
            }
        }
    }

    /// 보이던 항목을 점 이름으로 바꾸기 전에 묻는다(Finder와 같은 확인).
    /// SwiftUI `confirmationDialog`가 아니라 NSAlert인 이유: 기본 버튼(Return)을 **취소**로 둬야 한다.
    /// 확장자 앞부분을 지우고 Return을 친 사람이 대화상자에도 Return을 치면 그대로 숨겨졌다(실측).
    private func confirmHiddenRename(_ url: URL, to newName: String) {
        let alert = NSAlert()
        alert.messageText = L("Use “%@” as the name?", newName)
        alert.informativeText = L("Names that begin with a dot are hidden. The item won't appear in the list unless hidden files are shown.")
        // NSAlert는 "Cancel" 제목 버튼에 Return 대신 Escape를 준다 — 그러면 Return이 아무 일도 안 한다(실측).
        // 버튼 하나에 키는 하나뿐이라, Return은 취소 버튼에 걸고 Escape는 떠 있는 동안만 가로채 취소로 보낸다.
        let cancel = alert.addButton(withTitle: L("Cancel"))
        cancel.keyEquivalent = "\r"
        alert.addButton(withTitle: L("Use Name"))
        let escape = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard event.keyCode == 53, event.window === alert.window else { return event }
            cancel.performClick(nil)
            return nil
        }
        let handle: (NSApplication.ModalResponse) -> Void = { response in
            if let escape { NSEvent.removeMonitor(escape) }
            guard response == .alertSecondButtonReturn else { return }
            self.rename(url, to: newName, allowHidden: true)
        }
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }

    // MARK: - Finder식 컨텍스트 메뉴 동작

    /// 열기: 폴더는 해당 패인에서 진입, 파일은 기본 앱으로
    func open(urls: Set<URL>, in side: PaneSide) {
        activate(side)
        let pane = pane(for: side)
        for url in urls {
            if let item = pane.item(for: url) {   // 펼친 폴더 안의 항목도 찾는다
                open(item, in: side)
            }
        }
    }

    /// "다음으로 열기" 후보 앱 목록 (기본 앱이 맨 앞).
    /// 확장자가 같으면 결과도 같으므로 캐시한다. 확장자가 없는 파일·번들은
    /// 확장자만으로 판단할 수 없어 캐시하지 않고 매번 묻는다.
    func applications(toOpen url: URL) -> [URL] {
        let key = url.pathExtension.lowercased()
        if !key.isEmpty, let cached = applicationCache[key] { return cached }
        var apps = NSWorkspace.shared.urlsForApplications(toOpen: url)
        if let defaultApp = NSWorkspace.shared.urlForApplication(toOpen: url),
           let index = apps.firstIndex(of: defaultApp) {
            apps.move(fromOffsets: IndexSet(integer: index), toOffset: 0)
        }
        let result = Array(apps.prefix(20))
        if !key.isEmpty { applicationCache[key] = result }
        return result
    }

    /// 메뉴바 "다음으로 열기"용. 한 개만 선택했을 때만 후보를 만든다.
    func applicationsForSelection() -> [URL] {
        let urls = activePane.selectedURLs
        guard urls.count == 1, let url = urls.first else { return [] }
        return applications(toOpen: url)
    }

    func open(urls: [URL], with appURL: URL) {
        NSWorkspace.shared.open(urls, withApplicationAt: appURL,
                                configuration: NSWorkspace.OpenConfiguration())
    }

    func copyToPasteboard(urls: [URL]) {
        guard !urls.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects(urls as [NSURL])
    }

    var canPaste: Bool {
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        if count != pasteboardChangeCount {
            pasteboardChangeCount = count
            cachedCanPaste = pasteboard.canReadObject(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            )
        }
        return cachedCanPaste
    }

    func pasteIntoActivePane() {
        guard !forwardToTextEditor(#selector(NSText.paste(_:))) else { return }
        guard activePane.virtualTitle == nil else { return }
        guard let objects = NSPasteboard.general.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !objects.isEmpty else { return }
        let destination = activePane.url
        runOperation {
            try FileOperations.copy(items: objects, to: destination)
        }
    }

    func compress(urls: [URL]) {
        guard let first = urls.first else { return }
        let directory = first.deletingLastPathComponent()
        runOperation {
            try FileOperations.compress(items: urls, in: directory)
        }
    }

    func duplicate(urls: [URL]) {
        guard !urls.isEmpty else { return }
        runOperation {
            try FileOperations.duplicate(items: urls)
        }
    }

    func makeAlias(urls: [URL]) {
        runOperation {
            for url in urls {
                try FileOperations.makeAlias(for: url, in: url.deletingLastPathComponent())
            }
        }
    }

    func quickLook(urls: [URL]) {
        QuickLookManager.shared.show(urls: urls)
    }

    /// 스페이스바: 활성 패인 선택 항목으로 훑어보기 토글
    func toggleQuickLook(in side: PaneSide) {
        activate(side)
        let urls = pane(for: side).selectedURLs
        guard !urls.isEmpty else { return }
        QuickLookManager.shared.toggle(urls: urls)
    }

    /// 활성 패인 전환. 값이 같으면 건드리지 않는다 — `@Observable`은 같은 값을 다시
    /// 넣어도 관찰자에게 변경을 알려 불필요한 재그리기를 만든다.
    func activate(_ side: PaneSide) {
        guard activeSide != side else { return }
        activeSide = side
    }

    /// 패인 선택이 바뀌었을 때 따라가야 하는 것들.
    func selectionChanged(in side: PaneSide) {
        quickLookSelectionChanged(in: side)
        refreshSelectionTags()
    }

    /// 훑어보기가 떠 있는 동안 선택이 바뀌면 미리보기도 따라간다.
    /// 화살표 키는 패널이 `previewPanel(_:handle:)`에서 패인으로 돌려보낸다.
    private func quickLookSelectionChanged(in side: PaneSide) {
        guard QuickLookManager.shared.isVisible, activeSide == side else { return }
        QuickLookManager.shared.update(urls: pane(for: side).selectedURLs)
    }

    /// 선택 항목 전부가 가진 태그만 모은다(컨텍스트 메뉴의 hasTag와 같은 기준).
    /// 선택이 바뀔 때뿐 아니라 태그를 켜고 끈 뒤에도 불러야 체크 표시가 어긋나지 않는다.
    private func refreshSelectionTags() {
        let urls = activePane.selectedURLs
        guard !urls.isEmpty, urls.count <= Self.maxTaggedSelection else {
            selectionTags = []
            return
        }
        var shared = Set(TagService.tags(of: urls[0]))
        for url in urls.dropFirst() {
            shared.formIntersection(TagService.tags(of: url))
            if shared.isEmpty { break }
        }
        selectionTags = shared
    }

    // MARK: - 메뉴바에서 부르는 활성 패인 동작
    // 컨텍스트 메뉴는 클릭한 항목을, 메뉴바는 활성 패인의 현재 선택을 대상으로 한다.

    var selectionCount: Int { activePane.selection.count }
    var hasSelection: Bool { !activePane.selection.isEmpty }
    /// 이름 변경·정보 보기처럼 대상이 하나여야 하는 명령용
    var hasSingleSelection: Bool { activePane.selection.count == 1 }

    func openSelection() {
        guard hasSelection else { return }
        open(urls: activePane.selection, in: activeSide)
    }

    func quickLookSelection() {
        let urls = activePane.selectedURLs
        guard !urls.isEmpty else { return }
        QuickLookManager.shared.toggle(urls: urls)
    }

    func getInfoForSelection() {
        guard let url = activePane.selectedURLs.first else { return }
        sheet = .info(url)
    }

    func duplicateSelection() { duplicate(urls: activePane.selectedURLs) }
    func makeAliasForSelection() { makeAlias(urls: activePane.selectedURLs) }
    func compressSelection() { compress(urls: activePane.selectedURLs) }
    func copySelectionToPasteboard() {
        guard !forwardToTextEditor(#selector(NSText.copy(_:))) else { return }
        copyToPasteboard(urls: activePane.selectedURLs)
    }
    func copySelectionPathToPasteboard() { copyPathToPasteboard(urls: activePane.selectedURLs) }
    func toggleTagOnSelection(_ tag: TagInfo) {
        toggleTag(tag, urls: Set(activePane.selectedURLs))
    }

    func selectAllInActivePane() {
        guard !forwardToTextEditor(#selector(NSText.selectAll(_:))) else { return }
        activePane.selectAll()
        selectionChanged(in: activeSide)
    }

    func refreshActivePane() {
        activePane.refresh()
        refreshVolumes()
    }

    /// 선택이 있으면 그 항목을, 없으면 현재 폴더를 대상으로 한다(컨텍스트 메뉴와 같은 규칙).
    private var selectionOrCurrentFolder: URL? {
        activePane.selectedURLs.first ?? (activePane.virtualTitle == nil ? activePane.url : nil)
    }

    func openSelectionInTerminal() {
        guard let url = selectionOrCurrentFolder else { return }
        openInTerminal(url)
    }

    func openSelectionInTextEditor() {
        guard let url = activePane.selectedURLs.first, !isDirectory(url) else { return }
        openInTextEditor(url)
    }

    func revealSelectionInFinder() {
        let urls = activePane.selectedURLs
        NSWorkspace.shared.activateFileViewerSelecting(urls.isEmpty ? [activePane.url] : urls)
    }

    /// 선택한 폴더들을, 선택이 없으면 현재 폴더를 즐겨찾기에 넣는다.
    func addSelectionToFavorites() {
        let folders = activePane.selectedURLs.filter { isDirectory($0) }
        if folders.isEmpty {
            guard activePane.virtualTitle == nil else { return }
            addFavorite(activePane.url)
        } else {
            folders.forEach { addFavorite($0) }
        }
    }

    var canAddSelectionToFavorites: Bool {
        if activePane.selectedURLs.contains(where: { isDirectory($0) }) { return true }
        return activePane.selection.isEmpty && activePane.virtualTitle == nil
    }

    func hasTag(_ tag: TagInfo, urls: Set<URL>) -> Bool {
        !urls.isEmpty && urls.allSatisfy { TagService.tags(of: $0).contains(tag.name) }
    }

    func toggleTag(_ tag: TagInfo, urls: Set<URL>) {
        for url in urls {
            do {
                try TagService.toggleTag(tag.name, on: url)
            } catch {
                alertMessage = error.localizedDescription
                break
            }
        }
        leftPane.refresh()
        rightPane.refresh()
        refreshSelectionTags()
    }

    /// `onSuccess`는 패인을 새로고침한 **뒤**, 실패하지 않았을 때만 부른다.
    private func runOperation(_ work: @escaping () throws -> Void,
                              onSuccess: (@MainActor () -> Void)? = nil) {
        isBusy = true
        Task.detached(priority: .userInitiated) {
            let failure: String?
            let renameError: FileOperations.RenameError?
            do {
                try work()
                failure = nil
                renameError = nil
            } catch let error as FileOperations.RenameError {
                failure = nil
                renameError = error
            } catch {
                failure = error.localizedDescription
                renameError = nil
            }
            await MainActor.run {
                self.isBusy = false
                // 이름 검증 오류는 Core에 문구가 없으므로 여기서 번역한다(L은 메인 액터 전용).
                let message = renameError.map { error in
                    switch error {
                    case .wouldBecomeHidden: L("Names that begin with a dot are hidden. The name was not changed.")
                    case .invalidName: L("That name can't be used. The name was not changed.")
                    }
                } ?? failure
                if let message {
                    self.alertMessage = message
                } else if SettingsStore.shared.soundEffects {
                    NSSound(named: "Pop")?.play()
                }
                self.leftPane.refresh()
                self.rightPane.refresh()
                if message == nil { onSuccess?() }
            }
        }
    }

    // MARK: - 사이드바 데이터

    func refreshVolumes() {
        volumes = VolumeService.mountedVolumes()
    }

    func eject(_ volume: VolumeItem) {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: volume.url)
            refreshVolumes()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func addFavorite(_ url: URL) {
        guard !favorites.contains(url) else { return }
        favorites.append(url)
        persistPaths(favorites, key: Self.favoritesKey)
    }

    /// 사이드바에서 끌어 순서 바꾸기. dragged를 target **바로 앞**에 끼워 넣는다.
    ///
    /// 방향에 따라 앞/뒤가 달라지면 삽입선을 어디에 그려야 할지도 달라져 표시와 결과가 어긋난다.
    /// "항상 대상 앞"으로 통일해야 선을 늘 대상 행 위 경계에 그릴 수 있다.
    ///
    /// SwiftUI의 ForEach.onMove는 섹션이 여러 개인 List에서 드롭 위치를 리스트 전체 기준으로
    /// 계산해 삽입선이 엉뚱한 섹션(최근 항목 등)에 그려진다. 그래서 행 단위로 직접 처리한다.
    @discardableResult
    func moveFavorite(fromPath path: String, before target: URL) -> Bool {
        let dragged = URL(fileURLWithPath: path)
        guard let from = favorites.firstIndex(of: dragged),
              let to = favorites.firstIndex(of: target),
              from != to else { return false }
        let moved = favorites.remove(at: from)
        // 아래로 옮길 때는 제거로 뒤쪽 인덱스가 한 칸 당겨진다.
        favorites.insert(moved, at: from < to ? to - 1 : to)
        persistPaths(favorites, key: Self.favoritesKey)
        return true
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
        workspaces = WorkspaceCodec.decode(UserDefaults.standard.data(forKey: Self.workspacesKey))
    }

    // MARK: - 워크스페이스

    func saveCurrentAsWorkspace(name: String) {
        let unique = WorkspaceCodec.uniqueName(name, existing: workspaces.map(\.name))
        let workspace = Workspace(
            name: unique,
            leftPath: leftPane.url.path,
            rightPath: rightPane.url.path,
            showPreview: showPreview
        )
        workspaces.append(workspace)
        persistWorkspaces()
    }

    func applyWorkspace(_ workspace: Workspace) {
        leftPane.navigate(to: URL(fileURLWithPath: workspace.leftPath))
        rightPane.navigate(to: URL(fileURLWithPath: workspace.rightPath))
        showPreview = workspace.showPreview
    }

    func deleteWorkspace(_ workspace: Workspace) {
        workspaces.removeAll { $0.id == workspace.id }
        persistWorkspaces()
    }

    func renameWorkspace(_ workspace: Workspace, to newName: String) {
        guard let index = workspaces.firstIndex(where: { $0.id == workspace.id }) else { return }
        let others = workspaces.enumerated().filter { $0.offset != index }.map(\.element.name)
        workspaces[index].name = WorkspaceCodec.uniqueName(newName, existing: others)
        persistWorkspaces()
    }

    private func persistWorkspaces() {
        UserDefaults.standard.set(WorkspaceCodec.encode(workspaces), forKey: Self.workspacesKey)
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
