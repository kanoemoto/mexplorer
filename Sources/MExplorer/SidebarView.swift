import SwiftUI
import MExplorerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    @State private var favoritesTargeted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                if settings.showDrives {
                    sectionHeader(L("Drives"))
                    ForEach(model.volumes) { volume in
                        driveRow(volume)
                    }
                }

                if settings.showFavorites {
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
                }

                if settings.showRecents {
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
                }

                if settings.showWorkspaces && !model.workspaces.isEmpty {
                    sectionHeader(L("Workspaces"))
                    ForEach(model.workspaces) { workspace in
                        row(workspace.name, systemImage: "rectangle.split.2x1") {
                            model.applyWorkspace(workspace)
                        }
                        .contextMenu {
                            Button(L("Rename…")) { model.sheet = .renameWorkspace(workspace) }
                            Button(L("Delete"), role: .destructive) {
                                model.deleteWorkspace(workspace)
                            }
                        }
                    }
                }

                if settings.showTags {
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
            }
            .padding(8)
        }
        .frame(maxHeight: .infinity)
        .glassBar()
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

    /// 드라이브 행: 우측에 언마운트(꺼내기) 버튼 (제거 가능 볼륨만)
    private func driveRow(_ volume: VolumeItem) -> some View {
        Button {
            model.refreshVolumes()          // 클릭 시 용량 최신화
            model.openInActivePane(volume.url)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: volume.isRemovable ? "externaldrive" : "internaldrive")
                    .frame(width: 16)
                    .foregroundStyle(Color.accentColor)
                Text(volume.name)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if settings.showDiskSpace, let detail = volume.availableText(decimals: 2) {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                // 부팅 볼륨("/")을 제외한 모든 볼륨에 꺼내기 버튼
                if volume.url.standardizedFileURL.path != "/" {
                    Button {
                        model.eject(volume)
                    } label: {
                        Image(systemName: "eject.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(L("Eject"))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowButtonStyle())
    }

    /// 즐겨찾기 행: Finder 사이드바식 단색 심볼
    private func favoriteRow(_ url: URL) -> some View {
        row(displayName(url), systemImage: sidebarSymbol(for: url)) {
            model.openInActivePane(url)
        }
        .contextMenu {
            Button(L("Remove from Favorites")) { model.removeFavorite(url) }
        }
    }

    /// 폴더 종류별 Finder 스타일 SF Symbol
    private func sidebarSymbol(for url: URL) -> String {
        let fm = FileManager.default
        let path = url.standardizedFileURL.path
        func std(_ dir: FileManager.SearchPathDirectory) -> String? {
            fm.urls(for: dir, in: .userDomainMask).first?.standardizedFileURL.path
        }
        if path == fm.homeDirectoryForCurrentUser.standardizedFileURL.path { return "house" }
        switch path {
        case std(.desktopDirectory): return "menubar.dock.rectangle"
        case std(.documentDirectory): return "doc"
        case std(.downloadsDirectory): return "arrow.down.circle"
        case std(.moviesDirectory): return "film"
        case std(.musicDirectory): return "music.note"
        case std(.picturesDirectory): return "photo"
        default: break
        }
        if path == "/Applications" || path.hasSuffix("/Applications") { return "square.grid.2x2" }
        if VolumeService.volumeName(forRoot: url) != nil { return "internaldrive" }
        return "folder"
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
