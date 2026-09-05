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
            switch kind {
            case .info(let url): InfoSheet(url: url)
            case .search: SearchSheet()
            case .batchRename: BatchRenameSheet()
            default: InputSheet(kind: kind)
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
        .confirmationDialog(
            L("Copy %d items here?", model.pendingDrop?.sources.count ?? 0),
            isPresented: Binding(
                get: { model.pendingDrop != nil },
                set: { if !$0 { model.cancelPendingDrop() } }
            ),
            titleVisibility: .visible
        ) {
            Button(L("Copy")) { model.confirmPendingDrop() }
            Button(L("Cancel"), role: .cancel) { model.cancelPendingDrop() }
        }
        .overlay(alignment: .bottomTrailing) {
            if model.isBusy || model.isSearching {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    if model.isSearching {
                        Text(L("Searching…")).font(.caption)
                        Button(L("Cancel")) { model.cancelSearch() }
                            .controlSize(.small)
                    }
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let transfer = model.transfer {
                TransferProgressView(transfer: transfer) { model.cancelTransfer() }
                    .padding(.bottom, 28)
            }
        }
        .frame(minWidth: 900, minHeight: 500)
        .onAppear { MenuBarController.shared.apply() }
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
