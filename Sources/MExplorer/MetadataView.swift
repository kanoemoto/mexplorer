import SwiftUI
import MExplorerCore

/// 파일 메타정보 그리드. 프리뷰 패널과 정보 시트에서 공용.
struct MetadataView: View {
    let item: FileItem
    @State private var settings = SettingsStore.shared
    @State private var folderSize: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(2)

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    row(L("Kind"), item.kind)
                    row(L("Size"), sizeText)
                    if let created = item.created {
                        row(L("Created"), format(created))
                    }
                    if let modified = item.modified {
                        row(L("Modified"), format(modified))
                    }
                    row(L("Permissions"), permissions())
                    let tags = TagService.tags(of: item.url)
                    if !tags.isEmpty {
                        row(L("Tags"), tags.joined(separator: ", "))
                    }
                    row(L("Path"), item.url.path)
                }
                .font(.callout)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .frame(maxHeight: 240)
        .task(id: item.url) {
            folderSize = nil
            guard settings.showFolderSizes, item.isDirectory else { return }
            let url = item.url
            let bytes = await Task.detached(priority: .utility) {
                FolderSize.calculate(at: url) { Task.isCancelled }
            }.value
            if !Task.isCancelled {
                folderSize = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            }
        }
    }

    private var sizeText: String {
        if item.isDirectory, settings.showFolderSizes {
            return folderSize ?? L("Calculating…")
        }
        return item.sizeText
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            Text(value)
                .textSelection(.enabled)
        }
    }

    private func format(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    private func permissions() -> String {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: item.url.path),
              let posix = attributes[.posixPermissions] as? Int else { return "—" }
        return String(format: "%o", posix)
    }
}

/// Finder "정보 가져오기" 대응 시트.
struct InfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL

    var body: some View {
        let item = DirectoryLister.item(for: url)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: infoIcon())
                Text(item.name)
                    .font(.title3.bold())
                    .lineLimit(2)
            }
            Divider()
            MetadataView(item: item)
            HStack {
                Spacer()
                Button(L("OK")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func infoIcon() -> NSImage {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 40, height: 40)
        return icon
    }
}
