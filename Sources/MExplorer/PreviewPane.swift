import SwiftUI
import Quartz
import MExplorerCore

/// QuickLook 프리뷰 + 메타정보 패널. 활성 패인의 단일 선택 항목을 보여준다.
struct PreviewPane: View {
    @Environment(AppModel.self) private var model

    private var selectedItem: FileItem? {
        model.activePane.selectedItems.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if let item = selectedItem {
                QuickLookPreview(url: item.url)
                    .frame(maxWidth: .infinity, minHeight: 180, maxHeight: .infinity)
                Divider()
                MetadataView(item: item)
            } else {
                ContentUnavailableView(L("Select an item"),
                                       systemImage: "doc.text.magnifyingglass")
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

private struct QuickLookPreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.shouldCloseWithWindow = false
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) != (url as NSURL) {
            view.previewItem = url as NSURL
        }
    }
}

private struct MetadataView: View {
    let item: FileItem

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text(item.name)
                    .font(.headline)
                    .lineLimit(2)

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                    row(L("Kind"), item.kind)
                    row(L("Size"), item.sizeText)
                    if let created = item.created {
                        row(L("Created"), format(created))
                    }
                    if let modified = item.modified {
                        row(L("Modified"), format(modified))
                    }
                    row(L("Permissions"), permissions())
                    if let tags = tagNames(), !tags.isEmpty {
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

    private func tagNames() -> [String]? {
        (try? item.url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames
    }
}
