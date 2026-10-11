import SwiftUI
import MExplorerCore

/// 패인 상단 머리글: 홈 버튼 + 두 줄(브레드크럼 / 선택·용량 정보).
/// 아이콘은 두 줄 높이를 함께 차지하고, 두 줄은 같은 x에서 시작한다.
struct PathBar: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    let side: PaneSide

    /// 두 줄을 함께 덮는 크기
    private static let homeIconSize: CGFloat = 22

    private var pane: PaneModel { model.pane(for: side) }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                model.activate(side)
                pane.navigate(to: FileManager.default.homeDirectoryForCurrentUser)
            } label: {
                Image(systemName: "house")
                    .font(.system(size: Self.homeIconSize))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.borderless)
            .help(L("Home"))

            Divider()

            // 경로와 상태를 한 VStack에 담아 두 줄의 시작 x를 자동으로 맞춘다
            VStack(alignment: .leading, spacing: 1) {
                pathLine
                statusLine
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .fixedSize(horizontal: false, vertical: true)
        .background(alignment: .center) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                if model.activeSide == side {
                    Rectangle().fill(Color.accentColor.opacity(0.10))
                }
            }
        }
    }

    /// 첫 줄: 검색 결과 제목 또는 전체 경로/브레드크럼
    @ViewBuilder
    private var pathLine: some View {
        HStack(spacing: 4) {
            if let title = pane.virtualTitle {
                Label(title, systemImage: "magnifyingglass")
                    .font(.callout)
            } else if settings.pathBarStyle == .fullPath {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(pane.url.path)
                        .font(.callout)
                        .textSelection(.enabled)
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(breadcrumbs(), id: \.self) { crumb in
                            Button {
                                model.activate(side)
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
            Spacer(minLength: 0)
        }
    }

    /// 둘째 줄: 선택 개수·크기 + 볼륨 여유 공간(소수 1자리)
    @ViewBuilder
    private var statusLine: some View {
        let selected = pane.selectedItems
        HStack(spacing: 6) {
            if selected.isEmpty {
                Text(L("%d items", pane.items.count))
            } else {
                let bytes = selected.compactMap { $0.isDirectory ? nil : $0.size }.reduce(0, +)
                // 분모도 보이는 항목 전체다 — 펼친 폴더 안을 고르면 최상위 개수보다 많아질 수 있다.
                Text(L("%1$d of %2$d selected", selected.count, pane.visibleItems.count))
                if bytes > 0 {
                    Text("·").foregroundStyle(.tertiary)
                    Text(ByteFormat.string(bytes, decimals: 1))
                }
            }
            Spacer(minLength: 0)
            if let free = VolumeService.availableCapacity(at: pane.url) {
                Text(L("%@ available", ByteFormat.string(free, decimals: 1)))
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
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
