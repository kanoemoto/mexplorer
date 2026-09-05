import SwiftUI
import MExplorerCore

/// 새 폴더 / 새 파일 / 이름 변경 / 경로 이동 입력 시트.
struct InputSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let kind: SheetKind

    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 340)
                .onSubmit(confirm)
            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(confirmLabel, action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .onAppear {
            if case .rename(let url) = kind {
                text = url.lastPathComponent
            } else if case .renameWorkspace(let workspace) = kind {
                text = workspace.name
            }
        }
    }

    private var title: String {
        switch kind {
        case .newFolder: L("New Folder")
        case .newFile: L("New File")
        case .rename: L("Rename")
        case .goTo: L("Go to Folder")
        case .saveWorkspace: L("Save Workspace")
        case .renameWorkspace: L("Rename Workspace")
        case .info, .search, .batchRename: ""
        }
    }

    private var placeholder: String {
        switch kind {
        case .newFolder: L("Folder name")
        case .newFile: L("File name")
        case .rename: L("New name")
        case .goTo: L("~/Documents or /Users/…")
        case .saveWorkspace, .renameWorkspace: L("Workspace name")
        case .info, .search, .batchRename: ""
        }
    }

    private var confirmLabel: String {
        switch kind {
        case .goTo: L("Go")
        default: L("OK")
        }
    }

    private func confirm() {
        let value = text.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else { return }
        switch kind {
        case .newFolder: model.createFolder(named: value)
        case .newFile: model.createFile(named: value)
        case .rename(let url): model.rename(url, to: value)
        case .goTo: model.goTo(path: value)
        case .saveWorkspace: model.saveCurrentAsWorkspace(name: value)
        case .renameWorkspace(let workspace): model.renameWorkspace(workspace, to: value)
        case .info, .search, .batchRename: break
        }
        dismiss()
    }
}
