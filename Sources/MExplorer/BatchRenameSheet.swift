import SwiftUI
import MExplorerCore

/// 여러 파일 일괄 이름 변경 + 실시간 미리보기.
struct BatchRenameSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var find = ""
    @State private var replace = ""
    @State private var prefix = ""
    @State private var suffix = ""
    @State private var useNumbering = false
    @State private var numberStart = 1
    @State private var numberPadding = 2

    private var sources: [URL] { model.activePane.selectedURLs }

    private var options: BatchRenameOptions {
        BatchRenameOptions(find: find, replace: replace, prefix: prefix, suffix: suffix,
                           useNumbering: useNumbering, numberStart: numberStart,
                           numberPadding: numberPadding)
    }

    private var previews: [(old: String, new: String)] {
        let names = sources.map(\.lastPathComponent)
        return zip(names, BatchRename.newNames(for: names, options: options))
            .map { (old: $0, new: $1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Batch Rename")).font(.headline)
            Text(L("%d items", sources.count))
                .font(.caption).foregroundStyle(.secondary)

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text(L("Find")); TextField("", text: $find).textFieldStyle(.roundedBorder)
                    Text(L("Replace")); TextField("", text: $replace).textFieldStyle(.roundedBorder)
                }
                GridRow {
                    Text(L("Prefix")); TextField("", text: $prefix).textFieldStyle(.roundedBorder)
                    Text(L("Suffix")); TextField("", text: $suffix).textFieldStyle(.roundedBorder)
                }
            }

            HStack(spacing: 10) {
                Toggle(L("Sequential Numbering"), isOn: $useNumbering)
                if useNumbering {
                    Stepper(L("Start: %d", numberStart), value: $numberStart, in: 0...9999)
                        .fixedSize()
                    Stepper(L("Digits: %d", numberPadding), value: $numberPadding, in: 1...6)
                        .fixedSize()
                }
            }

            Divider()
            Text(L("Preview")).font(.subheadline.bold())
            ScrollView {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 2) {
                    ForEach(previews.prefix(50), id: \.old) { item in
                        GridRow {
                            Text(item.old).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: "arrow.right").font(.caption2).foregroundStyle(.tertiary)
                            Text(item.new)
                                .foregroundStyle(item.new == item.old ? .secondary : .primary)
                                .lineLimit(1)
                        }
                    }
                }
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 160)

            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Rename")) {
                    model.batchRename(options: options)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(previews.allSatisfy { $0.old == $0.new })
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
