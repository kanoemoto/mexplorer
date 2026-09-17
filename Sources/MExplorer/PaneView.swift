import SwiftUI
import AppKit
import MExplorerCore

struct PaneView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    let side: PaneSide

    private var pane: PaneModel { model.pane(for: side) }
    private var isActive: Bool { model.activeSide == side }

    var body: some View {
        VStack(spacing: 0) {
            PathBar(side: side)
            Divider()

            if let errorText = pane.errorText {
                banner(errorText, color: .orange)
            }

            FileListView(side: side,
                         items: pane.items,
                         selection: pane.selection,
                         sortOrder: pane.sortOrder,
                         renameRequest: model.inlineRenameRequest)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .opacity(settings.dimInactivePanels && !isActive ? 0.6 : 1)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(isActive ? Color.accentColor : .clear)
                .frame(height: 2)
        }
    }

    private func banner(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
            .background(color.opacity(0.15))
    }

    private static let iconCache = NSCache<NSURL, NSImage>()

    /// 파일 아이콘(16pt). 설정 화면의 외부 앱 표시도 이걸 쓴다.
    static func icon(for url: URL) -> NSImage {
        if let cached = iconCache.object(forKey: url as NSURL) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        iconCache.setObject(icon, forKey: url as NSURL)
        return icon
    }
}
