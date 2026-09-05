import SwiftUI
import MExplorerCore

/// 활성 패인 폴더 안에서 파일 검색.
struct SearchSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var settings = SettingsStore.shared
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Search"))
                .font(.headline)
            Text(L("Search in: %@", model.activePane.url.lastPathComponent))
                .font(.caption)
                .foregroundStyle(.secondary)

            TextField(L("File name or pattern"), text: $text)
                .textFieldStyle(.roundedBorder)
                .frame(width: 360)
                .onSubmit(confirm)

            HStack(spacing: 16) {
                Toggle(L("Use Regular Expression"), isOn: $settings.searchUseRegex)
                Toggle(L("Ignore Case"), isOn: $settings.searchIgnoreCase)
            }
            .toggleStyle(.checkbox)
            .font(.callout)

            if !FileSearchService.isValidQuery(text, useRegex: settings.searchUseRegex) {
                Label(L("Invalid regular expression."), systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(L("Search"), action: confirm)
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty
                              || !FileSearchService.isValidQuery(text, useRegex: settings.searchUseRegex))
            }
        }
        .padding(20)
    }

    private func confirm() {
        let value = text.trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty,
              FileSearchService.isValidQuery(value, useRegex: settings.searchUseRegex) else { return }
        model.runSearch(query: value)
        dismiss()
    }
}
