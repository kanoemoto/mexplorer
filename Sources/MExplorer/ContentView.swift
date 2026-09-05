import SwiftUI
import MExplorerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 210)
            Divider()
            PaneView(side: .left)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            PaneView(side: .right)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.showPreview {
                Divider()
                PreviewPane()
                    .frame(width: 300)
            }
        }
        .toolbar { toolbarContent }
        .sheet(item: $model.sheet) { kind in
            if case .info(let url) = kind {
                InfoSheet(url: url)
            } else {
                InputSheet(kind: kind)
            }
        }
        .sheet(isPresented: $model.showPermissionSetup,
               onDismiss: { model.permissionSetupDismissed() }) {
            PermissionsView()
        }
        .alert(L("Error"), isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .overlay(alignment: .bottomTrailing) {
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
                    .padding(12)
            }
        }
        .frame(minWidth: 900, minHeight: 500)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                model.copySelectionToOtherPane()
            } label: {
                Label(L("Copy to Other Pane"), systemImage: "doc.on.doc")
            }
            .help(L("Copy selection to the other pane (⌘5)"))

            Button {
                model.moveSelectionToOtherPane()
            } label: {
                Label(L("Move to Other Pane"), systemImage: "arrow.right.doc.on.clipboard")
            }
            .help(L("Move selection to the other pane (⌘6)"))

            Divider()

            Button {
                model.sheet = .newFolder
            } label: {
                Label(L("New Folder"), systemImage: "folder.badge.plus")
            }
            .help(L("New folder (⇧⌘N)"))

            Button {
                model.sheet = .newFile
            } label: {
                Label(L("New File"), systemImage: "doc.badge.plus")
            }
            .help(L("New file (⌃⌘N)"))

            Button {
                model.trashSelection()
            } label: {
                Label(L("Trash"), systemImage: "trash")
            }
            .help(L("Move to Trash (⌘⌫)"))

            Divider()

            Button {
                model.sheet = .goTo
            } label: {
                Label(L("Go to Folder"), systemImage: "arrow.turn.down.right")
            }
            .help(L("Go to a folder path (⇧⌘G)"))

            Button {
                model.showPreview.toggle()
            } label: {
                Label(L("Preview"), systemImage: "sidebar.right")
            }
            .help(L("Toggle the preview panel (⌥⌘P)"))
        }
    }
}
