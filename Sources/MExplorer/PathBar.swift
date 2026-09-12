import SwiftUI
import MExplorerCore

/// 패인 상단의 브레드크럼 + 뒤로/앞으로/위로 버튼.
struct PathBar: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    let side: PaneSide

    private var pane: PaneModel { model.pane(for: side) }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                model.activeSide = side
                pane.navigate(to: FileManager.default.homeDirectoryForCurrentUser)
            } label: {
                Image(systemName: "house")
                    .foregroundStyle(Color.accentColor)
            }
            .help(L("Home"))

            Divider().frame(height: 14)

            if let title = pane.virtualTitle {
                Label(title, systemImage: "magnifyingglass")
                    .font(.callout)
                    .padding(.leading, 4)
            } else if settings.pathBarStyle == .fullPath {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(pane.url.path)
                        .font(.callout)
                        .textSelection(.enabled)
                        .padding(.leading, 4)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(breadcrumbs(), id: \.self) { crumb in
                            Button {
                                model.activeSide = side
                                pane.navigate(to: crumb)
                            } label: {
                                Text(label(for: crumb))
                                    .font(.callout)
                            }
                            .buttonStyle(.plain)
                            if crumb != pane.url {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }

            Spacer()
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 8)
        .padding(.top, 5)
        .padding(.bottom, 2)
        .background(alignment: .center) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                if model.activeSide == side {
                    Rectangle().fill(Color.accentColor.opacity(0.10))
                }
            }
        }
    }

    private func breadcrumbs() -> [URL] {
        var crumbs: [URL] = []
        var current = pane.url.standardizedFileURL
        while true {
            crumbs.insert(current, at: 0)
            if current.path == "/" { break }
            current = current.deletingLastPathComponent()
        }
        // 너무 길면 뒤쪽 5개만
        if crumbs.count > 5 { crumbs.removeFirst(crumbs.count - 5) }
        return crumbs
    }

    private func label(for url: URL) -> String {
        VolumeService.volumeName(forRoot: url) ?? url.lastPathComponent
    }
}
