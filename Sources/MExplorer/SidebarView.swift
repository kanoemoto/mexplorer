import SwiftUI
import MExplorerCore

/// 사이드바에서 "장소"에 해당하는 행. 선택 하이라이트의 대상이다.
/// 태그·워크스페이스·이력 지우기는 목적지가 아니라 동작이므로 여기에 들어가지 않는다.
/// 같은 URL이 즐겨찾기와 최근 모두에 있어도 한 행만 켜지도록 종류를 함께 구분한다.
enum SidebarTarget: Hashable {
    case drive(URL)
    case favorite(URL)
    case recent(URL)
}

struct SidebarView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    @State private var favoritesTargeted = false
    /// 재정렬 드래그가 올라가 있는 즐겨찾기 행 (삽입선 표시용)
    @State private var reorderTarget: URL?

    private static let insertionLineHeight: CGFloat = 2
    /// List가 넣던 행 여백(실측 약 7.75pt)을 대신할 값
    private static let rowVerticalPadding: CGFloat = 7

    var body: some View {
        List(selection: selectionBinding) {
            if settings.showDrives {
                Section(L("Drives")) {
                    ForEach(model.volumes) { volume in
                        driveRow(volume).tag(SidebarTarget.drive(volume.url))
                    }
                }
            }
            if settings.showFavorites {
                Section(L("Favorites")) {
                    ForEach(model.favorites, id: \.self) { url in
                        favoriteRow(url)
                            .tag(SidebarTarget.favorite(url))
                            // 경로를 문자열로 끈다. URL로 끌면 패인의 드롭 대상이 받아
                            // 의도치 않은 복사가 일어나므로 타입으로 갈라 놓는다.
                            .draggable(url.path)
                            .dropDestination(for: String.self) { items, _ in
                                guard let path = items.first else { return false }
                                return model.moveFavorite(fromPath: path, before: url)
                            } isTargeted: { targeted in
                                reorderTarget = targeted ? url : (reorderTarget == url ? nil : reorderTarget)
                            }
                            // 삽입선은 항목과 항목 "사이"(행 경계)에 놓여야 한다.
                            // 기본 상태에서 overlay(.top)은 행 전체가 아니라 내용(라벨) 위에
                            // 정렬돼 경계보다 7.75pt 아래에 그려지고, offset으로 끌어올리면
                            // 행 밖으로 나가 잘려 아예 사라진다.
                            // 그래서 List 행 여백을 없애고 같은 크기를 내용에 직접 넣는다.
                            // 이러면 뷰 경계 = 행 경계라 선이 정확히 사이에 걸린다.
                            .padding(.vertical, Self.rowVerticalPadding)
                            .listRowInsets(EdgeInsets())
                            .overlay(alignment: .top) {
                                if reorderTarget == url {
                                    Capsule()
                                        .fill(Color.accentColor)
                                        .frame(height: Self.insertionLineHeight)
                                        .padding(.horizontal, 6)
                                        .offset(y: -Self.insertionLineHeight / 2)
                                }
                            }
                    }
                }
            }
            if settings.showRecents {
                Section(L("Recent")) {
                    ForEach(visibleRecents, id: \.self) { url in
                        locationRow(displayName(url), systemImage: "clock")
                            .tag(SidebarTarget.recent(url))
                    }
                    if !model.recents.isEmpty {
                        actionRow(L("Clear History"), systemImage: "xmark.circle") {
                            model.clearRecents()
                        }
                        .foregroundStyle(.secondary)
                    }
                }
            }
            if settings.showWorkspaces && !model.workspaces.isEmpty {
                Section(L("Workspaces")) {
                    ForEach(model.workspaces) { workspace in
                        actionRow(workspace.name, systemImage: "rectangle.split.2x1") {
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
                        actionRow(tag.name, systemImage: "circle.fill",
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

    // MARK: - 선택

    /// 선택은 활성 패인의 현재 경로에서 파생된다. 그래서 패인에서 폴더를 옮기면
    /// 하이라이트가 따라오고, 이미 선택된 행을 다시 눌러도(= setter 미호출) 문제가 없다.
    private var selectionBinding: Binding<SidebarTarget?> {
        Binding(
            get: { currentTarget },
            set: { target in
                switch target {
                case .drive(let url):
                    model.refreshVolumes()
                    model.openInActivePane(url)
                case .favorite(let url), .recent(let url):
                    model.openInActivePane(url)
                case nil:
                    break
                }
            }
        )
    }

    /// 드라이브 → 즐겨찾기 → 최근 순으로 한 행만 고른다.
    /// 검색·태그 결과 같은 가상 목록일 때는 어떤 장소도 가리키지 않는다.
    /// 사이드바에 실제로 보이는 최근 항목. 선택 태그도 이 범위 안에서만 만들어야 한다.
    private var visibleRecents: ArraySlice<URL> {
        model.recents.prefix(settings.recentsLimit)
    }

    private var currentTarget: SidebarTarget? {
        let pane = model.activePane
        guard pane.virtualTitle == nil else { return nil }
        let current = pane.url.standardizedFileURL
        if let volume = model.volumes.first(where: { $0.url.standardizedFileURL == current }) {
            return .drive(volume.url)
        }
        if let favorite = model.favorites.first(where: { $0.standardizedFileURL == current }) {
            return .favorite(favorite)
        }
        if let recent = visibleRecents.first(where: { $0.standardizedFileURL == current }) {
            return .recent(recent)
        }
        return nil
    }

    // MARK: - 행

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
    }

    /// 즐겨찾기 행: Finder 사이드바식 단색 심볼
    private func favoriteRow(_ url: URL) -> some View {
        locationRow(displayName(url), systemImage: sidebarSymbol(for: url))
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

    /// 선택 가능한 장소 행 (탭 처리는 List의 selection이 맡는다)
    private func label(_ title: String, systemImage: String,
                       iconColor: Color) -> some View {
        Label {
            Text(title).lineLimit(1)
        } icon: {
            Image(systemName: systemImage)
                .font(systemImage == "circle.fill" ? .system(size: 9) : .body)
                .foregroundStyle(iconColor)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func locationRow(_ title: String, systemImage: String,
                             iconColor: Color = .accentColor) -> some View {
        label(title, systemImage: systemImage, iconColor: iconColor)
    }

    /// 목적지가 아닌 동작 행. 태그를 달지 않으므로 선택되지 않는다.
    private func actionRow(_ title: String, systemImage: String,
                           iconColor: Color = .accentColor,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            label(title, systemImage: systemImage, iconColor: iconColor)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
