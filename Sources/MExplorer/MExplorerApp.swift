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

            // Edit 메뉴의 기본 Cut/Copy/Paste/Delete/Select All은 응답자 체인용이라
            // 패인 선택에 아무 동작도 하지 않는다. 통째로 우리 명령으로 갈아끼운다.
            CommandGroup(replacing: .pasteboard) {
                // 복사/붙여넣기는 비활성 조건을 두지 않는다. 텍스트 편집 중인지는
                // 관찰할 수 없어(위 forwardToTextEditor 주석 참고) 비활성으로 막으면
                // 텍스트 필드에서 단축키가 통째로 죽는다. 대상이 없으면 조용히 아무 일도 안 한다.
                Button(L("Copy")) { model.copySelectionToPasteboard() }
                    .shortcut(.copyItems, store: shortcuts)
                Button(L("Copy Path")) { model.copySelectionPathToPasteboard() }
                    .shortcut(.copyPath, store: shortcuts)
                    .disabled(!model.hasSelection)
                Button(L("Paste")) { model.pasteIntoActivePane() }
                    .shortcut(.paste, store: shortcuts)
                                    Divider()
                Button(L("Select All")) { model.selectAllInActivePane() }
                    .shortcut(.selectAll, store: shortcuts)
            }

            CommandMenu(L("Actions")) {
                Button(L("Open")) { model.openSelection() }
                    .shortcut(.open, store: shortcuts)
                    .disabled(!model.hasSelection)
                Menu(L("Open With")) {
                    ForEach(model.applicationsForSelection(), id: \.self) { appURL in
                        Button(FileManager.default.displayName(atPath: appURL.path)) {
                            model.open(urls: model.activePane.selectedURLs, with: appURL)
                        }
                    }
                }
                Button(L("Quick Look")) { model.quickLookSelection() }
                    .shortcut(.quickLook, store: shortcuts)
                    .disabled(!model.hasSelection)
                Divider()
                Button(L("Get Info")) { model.getInfoForSelection() }
                    .shortcut(.getInfo, store: shortcuts)
                    .disabled(!model.hasSingleSelection)
                Button(L("Rename")) { model.beginRename() }   // 목록 안에서 고친다 — 시트가 아니다
                    .shortcut(.rename, store: shortcuts)
                    .disabled(!model.hasSingleSelection)
                Button(L("Batch Rename…")) { model.beginBatchRename() }
                    .shortcut(.batchRename, store: shortcuts)
                    .disabled(!model.hasSelection)
                Divider()
                Button(L("Duplicate")) { model.duplicateSelection() }
                    .shortcut(.duplicate, store: shortcuts)
                    .disabled(!model.hasSelection)
                Button(L("Make Alias")) { model.makeAliasForSelection() }
                    .shortcut(.makeAlias, store: shortcuts)
                    .disabled(!model.hasSelection)
                Button(L("Compress")) { model.compressSelection() }
                    .shortcut(.compress, store: shortcuts)
                    .disabled(!model.hasSelection)
                Divider()
                Button(L("Copy to Other Pane")) { model.copySelectionToOtherPane() }
                    .shortcut(.copyToOther, store: shortcuts)
                    .disabled(!model.hasSelection)
                Button(L("Move to Other Pane")) { model.moveSelectionToOtherPane() }
                    .shortcut(.moveToOther, store: shortcuts)
                    .disabled(!model.hasSelection)
                Button(L("Move to Trash")) { model.trashSelection() }
                    .shortcut(.trash, store: shortcuts)
                    .disabled(!model.hasSelection)
                Divider()
                // Commands 안에서는 Menu에 건 .disabled가 먹지 않는다.
                // 하위 항목에 직접 걸어야 선택이 없을 때 눌리지 않는다.
                Menu(L("Tags")) {
                    ForEach(model.tags) { tag in
                        Toggle(isOn: Binding(
                            get: { model.selectionTags.contains(tag.name) },
                            set: { _ in model.toggleTagOnSelection(tag) }
                        )) {
                            Text(tag.name)
                        }
                        .disabled(!model.hasSelection)
                    }
                }
                if let shared = model.activePane.selectedURLs.first, model.hasSingleSelection {
                    ShareLink(item: shared) { Text(L("Share")) }
                }
                Divider()
                Button(L("Open in Terminal")) { model.openSelectionInTerminal() }
                    .shortcut(.openInTerminal, store: shortcuts)
                Button(L("Open in Text Editor")) { model.openSelectionInTextEditor() }
                    .shortcut(.openInTextEditor, store: shortcuts)
                    .disabled(!model.hasSingleSelection)
                Button(L("Reveal in Finder")) { model.revealSelectionInFinder() }
                    .shortcut(.revealInFinder, store: shortcuts)
                Button(L("Add to Favorites")) { model.addSelectionToFavorites() }
                    .shortcut(.addToFavorites, store: shortcuts)
                    .disabled(!model.canAddSelectionToFavorites)
                Divider()
                Button(L("Permissions…")) { model.showPermissionSetup = true }
            }

            CommandMenu(L("Go")) {
                Button(L("Refresh")) { model.refreshActivePane() }
                    .shortcut(.refresh, store: shortcuts)
                Divider()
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
