import SwiftUI
import MExplorerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    @State private var favoritesTargeted = false

    var body: some View {
        List {
            if settings.showDrives {
                Section(L("Drives")) {
                    ForEach(model.volumes) { volume in driveRow(volume) }
                }
            }
            if settings.showFavorites {
                Section(L("Favorites")) {
                    ForEach(model.favorites, id: \.self) { url in favoriteRow(url) }
                }
            }
            if settings.showRecents {
                Section(L("Recent")) {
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
            }
            if settings.showWorkspaces && !model.workspaces.isEmpty {
                Section(L("Workspaces")) {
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
            }
            if settings.showTags {
                Section(L("Tags")) {
                    ForEach(model.tags) { tag in
                        row(tag.name, systemImage: "circle.fill",
                            iconColor: tagColor(tag.colorName)) {
                            model.selectTag(tag)
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .dropDestination(for: URL.self) { urls, _ in
            let folders = urls.filter { isDirectory($0) }
            guard !folders.isEmpty else { return false }
            folders.forEach { model.addFavorite($0) }
            return true
        } isTargeted: { favoritesTargeted = $0 }
        .onAppear { model.refreshVolumes() }
    }

    /// 드라이브 행: 우측에 언마운트(꺼내기) 버튼 (제거 가능 볼륨만)
    private func driveRow(_ volume: VolumeItem) -> some View {
        Label {
            HStack(spacing: 6) {
                Text(volume.name).lineLimit(1)
                Spacer(minLength: 0)
                if settings.showDiskSpace, let detail = volume.availableText(decimals: 2) {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if volume.url.standardizedFileURL.path != "/" {
                    Button {
                        model.eject(volume)
                    } label: {
                        Image(systemName: "eject.fill").font(.system(size: 10))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L("Eject"))
                }
            }
        } icon: {
            Image(systemName: volume.isRemovable ? "externaldrive" : "internaldrive")
                .foregroundStyle(Color.accentColor)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            model.refreshVolumes()
            model.openInActivePane(volume.url)
        }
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
                     iconColor: Color = .accentColor,
                     action: @escaping () -> Void) -> some View {
        Label {
            Text(title).lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .font(systemImage == "circle.fill" ? .system(size: 9) : .body)
                .foregroundStyle(iconColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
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

