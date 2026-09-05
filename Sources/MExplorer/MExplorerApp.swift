import SwiftUI
import AppKit

@main
struct MExplorerApp: App {
    @State private var model: AppModel

    init() {
        // swift run 실행 시에도 GUI 앱으로 포그라운드에 뜨도록
        NSApplication.shared.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        SettingsStore.shared.applyAppearance()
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
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button(L("New File…")) { model.sheet = .newFile }
                    .keyboardShortcut("n", modifiers: [.command, .control])
            }

            CommandMenu(L("Actions")) {
                Button(L("Copy to Other Pane")) { model.copySelectionToOtherPane() }
                    .keyboardShortcut("5", modifiers: .command)
                Button(L("Move to Other Pane")) { model.moveSelectionToOtherPane() }
                    .keyboardShortcut("6", modifiers: .command)
                Divider()
                Button(L("Rename…")) { model.beginRename() }
                    .keyboardShortcut("r", modifiers: .command)
                Button(L("Move to Trash")) { model.trashSelection() }
                    .keyboardShortcut(.delete, modifiers: .command)
                Divider()
                Button(L("Permissions…")) { model.showPermissionSetup = true }
            }

            CommandMenu(L("Go")) {
                Button(L("Back")) { model.activePane.goBack() }
                    .keyboardShortcut("[", modifiers: .command)
                Button(L("Forward")) { model.activePane.goForward() }
                    .keyboardShortcut("]", modifiers: .command)
                Button(L("Enclosing Folder")) { model.activePane.goUp() }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Divider()
                Button(L("Save as Workspace…")) { model.sheet = .saveWorkspace }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button(L("Find…")) { model.beginSearch() }
                    .keyboardShortcut("f", modifiers: .command)
                Button(L("Go to Folder…")) { model.sheet = .goTo }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button(L("Switch Pane")) { model.switchPane() }
                    .keyboardShortcut(.tab, modifiers: .control)
                Divider()
                Button(L("Toggle Hidden Files")) {
                    model.activePane.showHidden.toggle()
                }
                .keyboardShortcut(".", modifiers: [.command, .shift])
                Button(L("Toggle Preview")) { model.showPreview.toggle() }
                    .keyboardShortcut("p", modifiers: [.command, .option])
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
