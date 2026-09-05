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

