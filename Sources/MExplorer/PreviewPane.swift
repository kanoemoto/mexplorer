import SwiftUI
import Quartz
import MExplorerCore

/// QuickLook 프리뷰 + 메타정보 패널 (ForkLift식 인스펙터).
struct PreviewPane: View {
    @Environment(AppModel.self) private var model

    private var selection: [FileItem] { model.activePane.selectedItems }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "sidebar.right")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Text(L("Preview"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var content: some View {
        if selection.count > 1 {
            multiSelectionSummary
        } else if let item = selection.first {
            VStack(spacing: 0) {
                QuickLookPreview(url: item.url)
                    .frame(maxWidth: .infinity, minHeight: 200, maxHeight: .infinity)
                Divider()
                MetadataView(item: item)
            }
        } else {
            ContentUnavailableView(L("Select an item"),
                                   systemImage: "doc.text.magnifyingglass")
        }
    }

    private var multiSelectionSummary: some View {
        let bytes = selection.compactMap { $0.isDirectory ? nil : $0.size }.reduce(0, +)
        return VStack(spacing: 10) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(L("%d items", selection.count))
                .font(.headline)
            if bytes > 0 {
                Text(ByteFormat.string(bytes, decimals: 1))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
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

