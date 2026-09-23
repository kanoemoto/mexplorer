import AppKit
import Foundation
import Observation
import SwiftUI
import MExplorerCore

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .system: "Follow System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

enum DateDisplayStyle: String, CaseIterable, Identifiable {
    case short, medium, long
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .short: "Short"
        case .medium: "Medium"
        case .long: "Long"
        }
    }
    var dateStyle: DateFormatter.Style {
        switch self {
        case .short: .short
        case .medium: .medium
        case .long: .long
        }
    }
}

/// 컨텍스트 메뉴에서 표시 여부를 켜고 끌 수 있는 항목
enum ContextMenuItem: String, CaseIterable, Identifiable {
    case compress, duplicate, makeAlias, quickLook, copyPath, tags
    case share, openInTerminal, openInTextEditor, revealInFinder

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .compress: "Compress"
        case .duplicate: "Duplicate"
        case .makeAlias: "Make Alias"
        case .quickLook: "Quick Look"
        case .copyPath: "Copy Path"
        case .tags: "Tags"
        case .share: "Share"
        case .openInTerminal: "Open in Terminal"
        case .openInTextEditor: "Open in Text Editor"
        case .revealInFinder: "Reveal in Finder"
        }
    }
}

enum PathBarStyle: String, CaseIterable, Identifiable {
    case breadcrumb, fullPath
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .breadcrumb: "Breadcrumb"
        case .fullPath: "Full Path"
        }
    }
}

enum PathCopyStyle: String, CaseIterable, Identifiable {
    case posixPath, name, fileURL
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .posixPath: "File Path"
        case .name: "Name"
        case .fileURL: "URL"
        }
    }
    func format(_ url: URL) -> String {
        switch self {
        case .posixPath: url.path
        case .name: url.lastPathComponent
        case .fileURL: url.absoluteString
        }
    }
}

enum PathJoin: String, CaseIterable, Identifiable {
    case lineBreak, space, comma
    var id: String { rawValue }
    var titleKey: String {
        switch self {
        case .lineBreak: "Line Break"
        case .space: "Space"
        case .comma: "Comma"
        }
    }
    var separator: String {
        switch self {
        case .lineBreak: "\n"
        case .space: " "
        case .comma: ", "
        }
    }
}

/// 앱 전역 설정의 단일 소스. UserDefaults 백킹, 변경 시 패인 새로고침 콜백.
@MainActor
@Observable
final class SettingsStore {
    static let shared = SettingsStore()

    /// 목록/정렬에 영향을 주는 설정 변경 시 호출 (AppModel이 등록)
    var onListingAffectingChange: (() -> Void)?

    // General
    var keepFoldersOnTop: Bool { didSet { set(oldValue, keepFoldersOnTop, "keepFoldersOnTop", listing: true) } }
    var dateStyle: DateDisplayStyle { didSet { setRaw(dateStyle, "dateStyle") } }
    var restoreLastSession: Bool { didSet { setBool(restoreLastSession, "restoreLastSession") } }
    var showMenuBarIcon: Bool { didSet { setBool(showMenuBarIcon, "showMenuBarIcon"); if loaded { MenuBarController.shared.apply() } } }
    var hideDockIcon: Bool { didSet { setBool(hideDockIcon, "hideDockIcon"); if loaded { MenuBarController.shared.apply() } } }
    var useThumbnails: Bool { didSet { setBool(useThumbnails, "useThumbnails") } }
    var showFolderSizes: Bool { didSet { setBool(showFolderSizes, "showFolderSizes") } }

    // Control
    var arrowKeyNavigation: Bool { didSet { setBool(arrowKeyNavigation, "arrowKeyNavigation") } }

    // Advanced
    var confirmDrops: Bool { didSet { setBool(confirmDrops, "confirmDrops") } }
    var confirmOverwrite: Bool { didSet { setBool(confirmOverwrite, "confirmOverwrite") } }

    // Appearance
    var appearance: AppAppearance { didSet { setRaw(appearance, "appearance"); applyAppearance() } }
    var showFoldersInBold: Bool { didSet { setBool(showFoldersInBold, "showFoldersInBold") } }
    var dimInactivePanels: Bool { didSet { setBool(dimInactivePanels, "dimInactivePanels") } }
    var showAliasBadges: Bool { didSet { setBool(showAliasBadges, "showAliasBadges") } }
    var pathBarStyle: PathBarStyle { didSet { setRaw(pathBarStyle, "pathBarStyle") } }

    // General(추가)
    var soundEffects: Bool { didSet { setBool(soundEffects, "soundEffects") } }

    // Advanced(추가)
    var showDSStore: Bool { didSet { setBool(showDSStore, "showDSStore"); onListingAffectingChange?() } }

    // Control(추가): 숨긴 컨텍스트 메뉴 항목
    private(set) var hiddenContextItems: Set<String> {
        didSet { defaults.set(Array(hiddenContextItems), forKey: "hiddenContextItems") }
    }

    func isContextItemVisible(_ item: ContextMenuItem) -> Bool {
        !hiddenContextItems.contains(item.rawValue)
    }

    func setContextItem(_ item: ContextMenuItem, visible: Bool) {
        if visible {
            hiddenContextItems.remove(item.rawValue)
        } else {
            hiddenContextItems.insert(item.rawValue)
        }
    }

    // Control
    /// Finder 기본 동작: Enter는 열기가 아니라 이름 변경. 끄면 Enter가 연다.
    var returnRenames: Bool { didSet { setBool(returnRenames, "returnRenames") } }
    var deleteToTrash: Bool { didSet { setBool(deleteToTrash, "deleteToTrash") } }
    var spaceQuickLook: Bool { didSet { setBool(spaceQuickLook, "spaceQuickLook") } }

    // Sidebar sections
    var showDrives: Bool { didSet { setBool(showDrives, "sb.drives") } }
    var showFavorites: Bool { didSet { setBool(showFavorites, "sb.favorites") } }
    var showRecents: Bool { didSet { setBool(showRecents, "sb.recents") } }
    /// 사이드바 최근 항목 표시 건수. 저장은 `AppModel.maxRecents`까지 하고 표시만 자른다.
    var recentsLimit: Int { didSet { defaults.set(recentsLimit, forKey: "sb.recentsLimit") } }
    var showTags: Bool { didSet { setBool(showTags, "sb.tags") } }
    var showWorkspaces: Bool { didSet { setBool(showWorkspaces, "sb.workspaces") } }
    var showDiskSpace: Bool { didSet { setBool(showDiskSpace, "sb.diskSpace") } }

    // Search
    var searchUseRegex: Bool { didSet { setBool(searchUseRegex, "search.useRegex") } }
    var searchIgnoreCase: Bool { didSet { setBool(searchIgnoreCase, "search.ignoreCase") } }
    var searchLimit: Int { didSet { defaults.set(searchLimit, forKey: "search.limit") } }
    var searchExcludeLibraryCache: Bool { didSet { setBool(searchExcludeLibraryCache, "search.excludeLibCache") } }
    /// 쉼표로 구분한 제외 폴더 이름 (설정 화면에서 직접 편집)
    var searchExcludedFolders: String { didSet { defaults.set(searchExcludedFolders, forKey: "search.excludedFolders") } }

    var searchOptions: SearchOptions {
        SearchOptions(useRegex: searchUseRegex, ignoreCase: searchIgnoreCase,
                      limit: searchLimit, excludeLibraryCache: searchExcludeLibraryCache,
                      excludedFolderNames: SearchOptions.parseExcludedFolders(searchExcludedFolders))
    }

    static let defaultExcludedFoldersText =
        SearchOptions.formatExcludedFolders(SearchOptions.defaultExcludedFolders)

    // 레이아웃 폭 (드래그 리사이즈)
    var sidebarWidth: Double { didSet { defaults.set(sidebarWidth, forKey: "layout.sidebarWidth") } }
    var previewWidth: Double { didSet { defaults.set(previewWidth, forKey: "layout.previewWidth") } }
    var centerFraction: Double { didSet { defaults.set(centerFraction, forKey: "layout.centerFraction") } }

    // Advanced
    /// 외부 앱 지정. 빈 문자열이면 시스템 기본(Terminal.app / TextEdit.app)을 쓴다.
    var terminalAppPath: String { didSet { defaults.set(terminalAppPath, forKey: "app.terminal") } }
    var editorAppPath: String { didSet { defaults.set(editorAppPath, forKey: "app.editor") } }

    /// 지정된 앱이 실제로 존재할 때만 URL을 돌려준다(앱 삭제 시 기본값으로 자동 폴백).
    private func appURL(_ path: String) -> URL? {
        guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    var terminalApp: URL {
        appURL(terminalAppPath)
            ?? URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
    }

    var editorApp: URL {
        appURL(editorAppPath) ?? URL(fileURLWithPath: "/System/Applications/TextEdit.app")
    }

    var pathCopyStyle: PathCopyStyle { didSet { setRaw(pathCopyStyle, "pathCopyStyle") } }
    var pathJoin: PathJoin { didSet { setRaw(pathJoin, "pathJoin") } }
    var globalHotKeyEnabled: Bool { didSet { setBool(globalHotKeyEnabled, "globalHotKeyEnabled"); if loaded { GlobalHotKeyManager.shared.apply() } } }
    private(set) var globalHotKey: HotKeyBinding? {
        didSet {
            if let data = try? JSONEncoder().encode(globalHotKey) {
                defaults.set(data, forKey: "globalHotKey")
            }
            if loaded { GlobalHotKeyManager.shared.apply() }
        }
    }

    func setGlobalHotKey(_ binding: HotKeyBinding) {
        globalHotKey = binding
    }

    private let defaults = UserDefaults.standard
    /// init 완료 전 didSet의 side-effect(다른 싱글턴 접근)를 막아 재귀 초기화 방지
    private var loaded = false

    private init() {
        let d = UserDefaults.standard
        func b(_ key: String, _ fallback: Bool) -> Bool {
            d.object(forKey: key) == nil ? fallback : d.bool(forKey: key)
        }
        keepFoldersOnTop = b("keepFoldersOnTop", true)
        dateStyle = DateDisplayStyle(rawValue: d.string(forKey: "dateStyle") ?? "") ?? .short
        restoreLastSession = b("restoreLastSession", false)
        showMenuBarIcon = b("showMenuBarIcon", false)
        hideDockIcon = b("hideDockIcon", false)
        useThumbnails = b("useThumbnails", true)
        showFolderSizes = b("showFolderSizes", false)
        arrowKeyNavigation = b("arrowKeyNavigation", false)
        confirmDrops = b("confirmDrops", false)
        confirmOverwrite = b("confirmOverwrite", true)
        appearance = AppAppearance(rawValue: d.string(forKey: "appearance") ?? "") ?? .system
        showFoldersInBold = b("showFoldersInBold", false)
        // 기본은 흐리게 하지 않는다. 어느 쪽이 활성인지는 위쪽 강조선으로 충분하고,
        // 흐려진 쪽 글자가 읽기 어려웠다. 원하면 설정 > Appearance에서 켤 수 있다.
        dimInactivePanels = b("dimInactivePanels", false)
        showAliasBadges = b("showAliasBadges", true)
        pathBarStyle = PathBarStyle(rawValue: d.string(forKey: "pathBarStyle") ?? "") ?? .breadcrumb
        soundEffects = b("soundEffects", false)
        showDSStore = b("showDSStore", false)
        hiddenContextItems = Set(d.stringArray(forKey: "hiddenContextItems") ?? [])
        returnRenames = b("returnRenames", true)
        deleteToTrash = b("deleteToTrash", false)
        spaceQuickLook = b("spaceQuickLook", true)
        showDrives = b("sb.drives", true)
        showFavorites = b("sb.favorites", true)
        showRecents = b("sb.recents", true)
        recentsLimit = d.object(forKey: "sb.recentsLimit") as? Int ?? 10
        showTags = b("sb.tags", true)
        showWorkspaces = b("sb.workspaces", true)
        showDiskSpace = b("sb.diskSpace", true)
        searchUseRegex = b("search.useRegex", false)
        searchIgnoreCase = b("search.ignoreCase", true)
        searchLimit = d.object(forKey: "search.limit") as? Int ?? 500
        searchExcludeLibraryCache = b("search.excludeLibCache", true)
        searchExcludedFolders = d.string(forKey: "search.excludedFolders")
            ?? SearchOptions.formatExcludedFolders(SearchOptions.defaultExcludedFolders)
        terminalAppPath = d.string(forKey: "app.terminal") ?? ""
        editorAppPath = d.string(forKey: "app.editor") ?? ""
        pathCopyStyle = PathCopyStyle(rawValue: d.string(forKey: "pathCopyStyle") ?? "") ?? .posixPath
        pathJoin = PathJoin(rawValue: d.string(forKey: "pathJoin") ?? "") ?? .lineBreak
        sidebarWidth = d.object(forKey: "layout.sidebarWidth") as? Double ?? 200
        previewWidth = d.object(forKey: "layout.previewWidth") as? Double ?? 300
        centerFraction = d.object(forKey: "layout.centerFraction") as? Double ?? 0.5
        globalHotKeyEnabled = b("globalHotKeyEnabled", false)
        if let data = d.data(forKey: "globalHotKey") {
            globalHotKey = try? JSONDecoder().decode(HotKeyBinding.self, from: data)
        } else {
            globalHotKey = HotKeyBinding(keyCode: 46, modifiers: ["cmd", "opt"]) // ⌥⌘M
        }
        // 더 이상 읽지 않는 옛 키를 한 번 치운다. `returnOpensFiles`는 `returnRenames`로
        // 뜻이 뒤집히며 대체됐고, `columnCustomization`은 SwiftUI Table 전용 타입이라
        // NSOutlineView autosave(`pane.columns`)로 옮겨 가며 쓸모가 없어졌다.
        for key in ["returnOpensFiles", "columnCustomization"] {
            d.removeObject(forKey: key)
        }
        loaded = true
    }

    func applyAppearance() {
        switch appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    func dateText(for date: Date?) -> String {
        guard let date else { return "—" }
        let formatter = DateFormatter()
        formatter.dateStyle = dateStyle.dateStyle
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private func setBool(_ value: Bool, _ key: String) { defaults.set(value, forKey: key) }
    private func setRaw<T: RawRepresentable>(_ value: T, _ key: String) where T.RawValue == String {
        defaults.set(value.rawValue, forKey: key)
    }
    private func set(_ old: Bool, _ new: Bool, _ key: String, listing: Bool) {
        defaults.set(new, forKey: key)
        if listing, old != new { onListingAffectingChange?() }
    }
}
