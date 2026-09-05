import SwiftUI
import AppKit

@main
struct MExplorerApp: App {
    @State private var model: AppModel
    @State private var shortcuts = ShortcutStore.shared

    init() {
        // swift run 실행 시에도 GUI 앱으로 포그라운드에 뜨도록
        NSApplication.shared.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        SettingsStore.shared.applyAppearance()
        MenuBarController.shared.apply()
        GlobalHotKeyManager.shared.apply()
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup("MExplorer") {
            ContentView()
                .environment(model)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(L("New Folder…")) { model.sheet = .newFolder }
                    .shortcut(.newFolder, store: shortcuts)
                Button(L("New File…")) { model.sheet = .newFile }
                    .shortcut(.newFile, store: shortcuts)
            }

            CommandMenu(L("Actions")) {
                Button(L("Copy to Other Pane")) { model.copySelectionToOtherPane() }
                    .shortcut(.copyToOther, store: shortcuts)
                Button(L("Move to Other Pane")) { model.moveSelectionToOtherPane() }
                    .shortcut(.moveToOther, store: shortcuts)
                Divider()
                Button(L("Rename…")) { model.beginRename() }
                    .shortcut(.rename, store: shortcuts)
                Button(L("Batch Rename…")) { model.beginBatchRename() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button(L("Move to Trash")) { model.trashSelection() }
                    .shortcut(.trash, store: shortcuts)
                Divider()
                Button(L("Permissions…")) { model.showPermissionSetup = true }
            }

            CommandMenu(L("Go")) {
                Button(L("Back")) { model.activePane.goBack() }
                    .shortcut(.back, store: shortcuts)
                Button(L("Forward")) { model.activePane.goForward() }
                    .shortcut(.forward, store: shortcuts)
                Button(L("Enclosing Folder")) { model.activePane.goUp() }
                    .shortcut(.up, store: shortcuts)
                Divider()
                Button(L("Save as Workspace…")) { model.sheet = .saveWorkspace }
                    .shortcut(.saveWorkspace, store: shortcuts)
                Divider()
                Button(L("Find…")) { model.beginSearch() }
                    .shortcut(.find, store: shortcuts)
                Button(L("Go to Folder…")) { model.sheet = .goTo }
                    .shortcut(.goTo, store: shortcuts)
                Button(L("Switch Pane")) { model.switchPane() }
                    .shortcut(.switchPane, store: shortcuts)
                Divider()
                Button(L("Toggle Hidden Files")) {
                    model.activePane.showHidden.toggle()
                }
                .shortcut(.toggleHidden, store: shortcuts)
                Button(L("Toggle Preview")) { model.showPreview.toggle() }
                    .shortcut(.togglePreview, store: shortcuts)
            }

            CommandMenu(L("Language")) {
                languagePicker
            }
        }

        Settings {
            SettingsView()
                .environment(model)
        }
    }

    private var languagePicker: some View {
        Picker(L("Language"), selection: Binding(
            get: { L10n.shared.code },
            set: { L10n.shared.code = $0 }
        )) {
            ForEach(L10n.supported, id: \.code) { language in
                Text(language.name).tag(language.code)
            }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }
}
