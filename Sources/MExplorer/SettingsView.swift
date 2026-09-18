import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MExplorerCore

/// 탭형 통합 설정 창 (⌘,)
struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label(L("General"), systemImage: "gearshape") }
            AppearanceSettingsView()
                .tabItem { Label(L("Appearance"), systemImage: "paintbrush") }
            ControlSettingsView()
                .tabItem { Label(L("Control"), systemImage: "hand.tap") }
            SidebarSettingsView()
                .tabItem { Label(L("Sidebar"), systemImage: "sidebar.left") }
            SearchSettingsView()
                .tabItem { Label(L("Search"), systemImage: "magnifyingglass") }
            ShortcutsSettingsView()
                .tabItem { Label(L("Shortcuts"), systemImage: "command") }
            AdvancedSettingsView()
                .tabItem { Label(L("Advanced"), systemImage: "wrench.and.screwdriver") }
            AboutSettingsView()
                .tabItem { Label(L("About"), systemImage: "info.circle") }
        }
        .frame(width: 520)
    }
}

private struct GeneralSettingsView: View {
    @State private var settings = SettingsStore.shared
    @State private var launchAtLogin = LoginItemService.isEnabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle(L("Launch at Login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            try LoginItemService.setEnabled(newValue)
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = LoginItemService.isEnabled
                        }
                    }
                Toggle(L("Restore Last Session"), isOn: $settings.restoreLastSession)
                Toggle(L("Show Menu Bar Icon"), isOn: $settings.showMenuBarIcon)
                Toggle(L("Hide Dock Icon"), isOn: $settings.hideDockIcon)
                    .disabled(!settings.showMenuBarIcon)
                if let loginError {
                    Text(loginError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Section {
                Toggle(L("Keep Folders on Top"), isOn: $settings.keepFoldersOnTop)
                Toggle(L("Use Thumbnails"), isOn: $settings.useThumbnails)
                Toggle(L("Show Folder Sizes"), isOn: $settings.showFolderSizes)
                Toggle(L("Sound Effects"), isOn: $settings.soundEffects)
            }
            Section(L("Date Format")) {
                Picker(L("Date Format"), selection: $settings.dateStyle) {
                    ForEach(DateDisplayStyle.allCases) { Text(L($0.titleKey)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Text(settings.dateText(for: Date()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AppearanceSettingsView: View {
    @State private var settings = SettingsStore.shared

    var body: some View {
        Form {
            Section {
                Picker(L("Appearance"), selection: $settings.appearance) {
                    ForEach(AppAppearance.allCases) { Text(L($0.titleKey)).tag($0) }
                }
                Picker(L("Path Bar Style"), selection: $settings.pathBarStyle) {
                    ForEach(PathBarStyle.allCases) { Text(L($0.titleKey)).tag($0) }
                }
                Picker(L("Language"), selection: Binding(
                    get: { L10n.shared.code },
                    set: { L10n.shared.code = $0 }
                )) {
                    ForEach(L10n.supported, id: \.code) { Text($0.name).tag($0.code) }
                }
            }
            Section {
                Toggle(L("Show Folders in Bold"), isOn: $settings.showFoldersInBold)
                Toggle(L("Dim Inactive Panels"), isOn: $settings.dimInactivePanels)
                Toggle(L("Show aliases as aliases"), isOn: $settings.showAliasBadges)
            } footer: {
                Text(L("Aliases and symbolic links are shown in italics with an arrow badge."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ControlSettingsView: View {
    @State private var settings = SettingsStore.shared

    var body: some View {
        Form {
            Section {
                Toggle(L("Use Return to Rename"), isOn: $settings.returnRenames)
                Toggle(L("Use Backspace/Delete to Trash Files"), isOn: $settings.deleteToTrash)
                Toggle(L("Enable Arrow Key Navigation"), isOn: $settings.arrowKeyNavigation)
                Toggle(L("Use Space for Quick Look"), isOn: $settings.spaceQuickLook)
            } footer: {
                Text(L("Change how keys behave in the file list."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section(L("Context Menu")) {
                ForEach(ContextMenuItem.allCases) { item in
                    Toggle(L(item.titleKey), isOn: Binding(
                        get: { settings.isContextItemVisible(item) },
                        set: { settings.setContextItem(item, visible: $0) }
                    ))
                }
            }
        }
        .formStyle(.grouped)
        .frame(minHeight: 420)
    }
}

private struct SidebarSettingsView: View {
    @State private var settings = SettingsStore.shared

    var body: some View {
        Form {
            Section(L("Sections")) {
                Toggle(L("Drives"), isOn: $settings.showDrives)
                Toggle(L("Favorites"), isOn: $settings.showFavorites)
                Toggle(L("Recent"), isOn: $settings.showRecents)
                Toggle(L("Workspaces"), isOn: $settings.showWorkspaces)
                Toggle(L("Tags"), isOn: $settings.showTags)
            }
            Section {
                Picker(L("Recent Items"), selection: $settings.recentsLimit) {
                    ForEach([5, 10, 20, 50], id: \.self) { Text("\($0)").tag($0) }
                }
                .disabled(!settings.showRecents)
            } footer: {
                Text(L("How many recently visited folders to list in the sidebar."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(L("Available Disk Space"), isOn: $settings.showDiskSpace)
            } footer: {
                Text(L("Display the available space for disks in the sidebar."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AdvancedSettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared

    var body: some View {
        Form {
            Section(L("Path Style for Copying")) {
                Picker(L("Path Style for Copying"), selection: $settings.pathCopyStyle) {
                    ForEach(PathCopyStyle.allCases) { Text(L($0.titleKey)).tag($0) }
                }
                Picker(L("Joined by"), selection: $settings.pathJoin) {
                    ForEach(PathJoin.allCases) { Text(L($0.titleKey)).tag($0) }
                }
            }
            Section {
                Toggle(L("Confirm before Dropping Files"), isOn: $settings.confirmDrops)
                Toggle(L("Confirm before Overwriting Files"), isOn: $settings.confirmOverwrite)
                Toggle(L("Show .DS_Store Files"), isOn: $settings.showDSStore)
            }
            Section(L("Global Hotkey")) {
                Toggle(L("Toggle Main Window"), isOn: $settings.globalHotKeyEnabled)
                if settings.globalHotKeyEnabled {
                    HStack {
                        Text(L("Shortcut"))
                        Spacer()
                        GlobalHotKeyRecorder()
                    }
                }
            }
            Section(L("External Apps")) {
                AppChooserRow(title: L("Terminal"),
                              resolved: settings.terminalApp,
                              path: $settings.terminalAppPath)
                AppChooserRow(title: L("Text Editor"),
                              resolved: settings.editorApp,
                              path: $settings.editorAppPath)
            }
            Section(L("Permissions")) {
                Button(L("Set Up Permissions…")) {
                    model.showPermissionSetup = true
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// 외부 앱 한 칸: 현재 앱 아이콘·이름 + 선택/기본값 복원.
/// path가 비면 시스템 기본을 쓰며, resolved에 실제 사용될 앱이 들어온다.
private struct AppChooserRow: View {
    let title: String
    let resolved: URL
    @Binding var path: String

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
            Spacer()
            Image(nsImage: PaneView.icon(for: resolved))
            Text(FileManager.default.displayName(atPath: resolved.path))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Button(L("Choose…")) { choose() }
            if !path.isEmpty {
                Button(L("Default")) { path = "" }
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        path = url.path
    }
}

private struct SearchSettingsView: View {
    @State private var settings = SettingsStore.shared
    private let limits = [100, 200, 500, 1000, 5000]

    var body: some View {
        Form {
            Section {
                Toggle(L("Use Regular Expression"), isOn: $settings.searchUseRegex)
                Toggle(L("Ignore Case"), isOn: $settings.searchIgnoreCase)
            }
            Section {
                Picker(L("Show Top Results"), selection: $settings.searchLimit) {
                    ForEach(limits, id: \.self) { Text("\($0)").tag($0) }
                }
            }
            Section {
                Toggle(L("Exclude Library and Cache"), isOn: $settings.searchExcludeLibraryCache)
            } footer: {
                Text(L("Ignoring these folders will make the search faster."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section(L("Excluded Folders")) {
                TextField(L("Excluded Folders"), text: $settings.searchExcludedFolders,
                          prompt: Text("node_modules, Pods"))
                    .labelsHidden()
                Text(L("Comma-separated folder names to skip while searching."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(L("Restore Defaults")) {
                    settings.searchExcludedFolders = SettingsStore.defaultExcludedFoldersText
                }
                .disabled(settings.searchExcludedFolders == SettingsStore.defaultExcludedFoldersText)
            }
        }
        .formStyle(.grouped)
    }
}

private struct ShortcutsSettingsView: View {
    var body: some View {
        Form {
            Section {
                ForEach(AppCommand.allCases) { command in
                    HStack {
                        Text(L(command.titleKey))
                        Spacer()
                        ShortcutRecorder(command: command)
                    }
                }
            } footer: {
                Text(L("Click a shortcut to record a new key combination."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minHeight: 420)
    }
}

private struct AboutSettingsView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("MExplorer")
                .font(.title.bold())
            Text(L("Version %@", appVersion))
                .foregroundStyle(.secondary)
            Text("ForkLift 스타일 듀얼 패인 파일 관리자")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    /// 표시용 버전 문자열. 유일한 출처는 루트의 `VERSION` 파일이다.
    /// 앱 번들로 실행하면 `make-app.sh`가 주입한 Info.plist 값을 쓰고,
    /// 번들이 없는 `swift run` 실행에서는 생성된 `AppVersion.marketing`으로 떨어진다.
    /// `MEBuildChannel`은 우리가 넣는 키라 이 키의 유무로 두 경우를 가른다.
    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        guard let channel = info?["MEBuildChannel"] as? String else {
            return "\(AppVersion.marketing) (dev)"
        }
        let marketing = info?["CFBundleShortVersionString"] as? String ?? AppVersion.marketing
        let build = info?["CFBundleVersion"] as? String ?? "?"
        guard channel != "release" else { return "\(marketing) (\(build))" }
        let commit = info?["MEGitCommit"] as? String ?? "?"
        return "\(marketing) (\(build)) · \(channel) \(commit)"
    }
}
