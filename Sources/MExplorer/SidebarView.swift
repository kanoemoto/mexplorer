import SwiftUI
import MExplorerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @State private var favoritesTargeted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                sectionHeader(L("Drives"))
                ForEach(model.volumes) { volume in
                    row(volume.name,
                        systemImage: volume.isRemovable ? "externaldrive" : "internaldrive",
                        detail: volume.availableText) {
                        model.openInActivePane(volume.url)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader(L("Favorites"))
                    ForEach(model.favorites, id: \.self) { url in
                        favoriteRow(url)
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(favoritesTargeted
                              ? Color.accentColor.opacity(0.15) : .clear)
                )
                .dropDestination(for: URL.self) { urls, _ in
                    let folders = urls.filter { isDirectory($0) }
                    guard !folders.isEmpty else { return false }
                    for url in folders {
                        model.addFavorite(url)
                    }
                    return true
                } isTargeted: {
                    favoritesTargeted = $0
                }

                sectionHeader(L("Recent"))
                ForEach(model.recents, id: \.self) { url in
                    row(displayName(url), systemImage: "clock") {
                        model.openInActivePane(url)
                    }
                }
                if !model.recents.isEmpty {
                    row(L("Clear History"), systemImage: "xmark.circle") {
                        model.clearRecents()
                    }
                    .foregroundStyle(.secondary)
                }

                sectionHeader(L("Tags"))
                ForEach(model.tags) { tag in
                    Button {
                        model.selectTag(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(tagColor(tag.colorName))
                            Text(tag.name)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SidebarRowButtonStyle())
                }
            }
            .padding(8)
        }
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { model.refreshVolumes() }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.top, 12)
            .padding(.bottom, 2)
    }

    /// 즐겨찾기 행: 폴더의 실제 아이콘 표시
    private func favoriteRow(_ url: URL) -> some View {
        Button {
            model.openInActivePane(url)
        } label: {
            HStack(spacing: 6) {
                Image(nsImage: PaneView.icon(for: url))
                Text(displayName(url))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowButtonStyle())
        .contextMenu {
            Button(L("Remove from Favorites")) { model.removeFavorite(url) }
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    private func row(_ title: String, systemImage: String,
                     detail: String? = nil,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(Color.accentColor)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowButtonStyle())
    }

    private func displayName(_ url: URL) -> String {
        if url.path == FileManager.default.homeDirectoryForCurrentUser.path {
            return L("Home")
        }
        if let volumeName = VolumeService.volumeName(forRoot: url) {
            return volumeName
        }
        return url.lastPathComponent
    }

    private func tagColor(_ name: String) -> Color {
        switch name {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "blue": .blue
        case "purple": .purple
        default: .gray
        }
    }
}

private struct SidebarRowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(configuration.isPressed
                          ? Color.accentColor.opacity(0.25)
                          : hovering ? Color.primary.opacity(0.07) : .clear)
            )
            .onHover { hovering = $0 }
    }
}
