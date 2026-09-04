import SwiftUI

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
                Button("취소") { dismiss() }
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
            }
        }
    }

    private var title: String {
        switch kind {
        case .newFolder: "새 폴더"
        case .newFile: "새 파일"
        case .rename: "이름 변경"
        case .goTo: "폴더로 이동"
        }
    }

    private var placeholder: String {
        switch kind {
        case .newFolder: "폴더 이름"
        case .newFile: "파일 이름"
        case .rename: "새 이름"
        case .goTo: "~/Documents 또는 /Users/…"
        }
    }

    private var confirmLabel: String {
        switch kind {
        case .goTo: "이동"
        default: "확인"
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
        }
        dismiss()
    }
}
