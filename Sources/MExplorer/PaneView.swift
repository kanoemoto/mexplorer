import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MExplorerCore

struct PaneView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    let side: PaneSide

    private var showAliasBadges: Bool { settings.showAliasBadges }

    private var pane: PaneModel { model.pane(for: side) }
    private var isActive: Bool { model.activeSide == side }

    var body: some View {
        @Bindable var pane = pane
        @Bindable var settings = settings
        VStack(spacing: 0) {
            PathBar(side: side)
            statusBar
            Divider()

            if let errorText = pane.errorText {
                banner(errorText, color: .orange)
            }

            Table(of: FileItem.self,
                  selection: $pane.selection,
                  sortOrder: $pane.sortOrder,
                  columnCustomization: $settings.columnCustomization) {
                TableColumn(L("Name"), value: \.name, comparator: .localizedStandard) { item in
                    HStack(spacing: 6) {
                        itemIcon(item)
                        Text(item.name)
                            .foregroundStyle(item.isHidden ? .secondary : .primary)
                            .italic(showAliasBadges && (item.isAlias || item.isSymlink))
                            .fontWeight(settings.showFoldersInBold && item.isDirectory ? .bold : .regular)
                    }
                }
                .width(min: 160)
                .customizationID("name")
                .disabledCustomizationBehavior(.visibility)

                TableColumn(L("Size"), value: \.sizeValue) { item in
                    Text(item.sizeText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .width(min: 60, ideal: 80)
                .customizationID("size")

                TableColumn(L("Modified"), value: \.modifiedValue) { item in
                    Text(settings.dateText(for: item.modified))
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 140)
                .customizationID("modified")

                TableColumn(L("Kind"), value: \.kind) { item in
                    Text(item.kind)
                        .foregroundStyle(.secondary)
                }
                .width(min: 80, ideal: 120)
                .customizationID("kind")
            } rows: {
                ForEach(pane.items) { item in
                    TableRow(item)
                        .itemProvider { NSItemProvider(object: item.url as NSURL) }
                }
            }
            .contextMenu(forSelectionType: URL.self) { urls in
                contextMenu(for: urls)
            } primaryAction: { urls in
                model.activeSide = side
                for url in urls {
                    if let item = pane.items.first(where: { $0.url == url }) {
                        model.open(item, in: side)
                    }
                }
            }
            .onChange(of: pane.selection) { _, newValue in
                if !newValue.isEmpty { model.activeSide = side }
                model.selectionChanged(in: side)
            }
            .onKeyPress(.return) {
                guard settings.returnOpensFiles, !pane.selection.isEmpty else { return .ignored }
                model.open(urls: pane.selection, in: side)
                return .handled
            }
            .onKeyPress(.delete) {
                guard settings.deleteToTrash, !pane.selection.isEmpty else { return .ignored }
                model.activeSide = side
                model.trashSelection()
                return .handled
            }
            .onKeyPress(.space) {
                guard settings.spaceQuickLook, !pane.selection.isEmpty else { return .ignored }
                model.toggleQuickLook(in: side)
                return .handled
            }
            .onKeyPress(.leftArrow) {
                guard settings.arrowKeyNavigation else { return .ignored }
                model.activeSide = side
                pane.goBack()
                return .handled
            }
            .onKeyPress(.rightArrow) {
                guard settings.arrowKeyNavigation, !pane.selection.isEmpty else { return .ignored }
                model.open(urls: pane.selection, in: side)
                return .handled
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .background(PaneClickActivator { model.activeSide = side })
        .opacity(settings.dimInactivePanels && !isActive ? 0.6 : 1)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(isActive ? Color.accentColor : .clear)
                .frame(height: 2)
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.drop(urls: urls, to: side)
        }
    }

    /// 경로 바 아래 상태 줄: 선택 개수·크기 + 볼륨 여유 공간(패인 내부는 소수 1자리).
    /// 경로 바와 같은 배경을 써서 머리글 한 덩어리로 보이게 한다.
    @ViewBuilder
    private var statusBar: some View {
        let selected = pane.selectedItems
        HStack(spacing: 6) {
            if selected.isEmpty {
                Text(L("%d items", pane.items.count))
            } else {
                let bytes = selected.compactMap { $0.isDirectory ? nil : $0.size }.reduce(0, +)
                Text(L("%1$d of %2$d selected", selected.count, pane.items.count))
                if bytes > 0 {
                    Text("·").foregroundStyle(.tertiary)
                    Text(ByteFormat.string(bytes, decimals: 1))
                }
            }
            Spacer()
            if let free = VolumeService.availableCapacity(at: pane.url) {
                Text(L("%@ available", ByteFormat.string(free, decimals: 1)))
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
        .background(alignment: .center) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                if model.activeSide == side {
                    Rectangle().fill(Color.accentColor.opacity(0.10))
                }
            }
        }
    }

    /// Finder식 컨텍스트 메뉴
    @ViewBuilder
    private func contextMenu(for urls: Set<URL>) -> some View {
        if !urls.isEmpty {
            let urlList = Array(urls)
            Button {
                model.open(urls: urls, in: side)
            } label: {
                Label(L("Open"), systemImage: "arrow.up.forward.app")
            }
            if urls.count == 1, let url = urls.first {
                Menu {
                    ForEach(model.applications(toOpen: url), id: \.self) { appURL in
                        Button {
                            model.open(urls: urlList, with: appURL)
                        } label: {
                            Label {
                                Text(appName(appURL))
                            } icon: {
                                Image(nsImage: Self.icon(for: appURL))
                            }
                        }
                    }
                } label: {
                    Label(L("Open With"), systemImage: "app.badge.checkmark")
                }
            }
            Divider()
            Button(role: .destructive) {
                model.activeSide = side
                pane.selection = urls
                model.trashSelection()
            } label: {
                Label(L("Move to Trash"), systemImage: "trash")
            }
            Divider()
            if urls.count == 1, let url = urls.first {
                Button {
                    model.sheet = .info(url)
                } label: {
                    Label(L("Get Info"), systemImage: "info.circle")
                }
                Button {
                    model.sheet = .rename(url)
                } label: {
                    Label(L("Rename…"), systemImage: "pencil")
                }
            } else {
                Button {
                    model.activeSide = side
                    pane.selection = urls
                    model.beginBatchRename()
                } label: {
                    Label(L("Batch Rename…"), systemImage: "pencil.and.list.clipboard")
                }
            }
            if settings.isContextItemVisible(.compress) {
                Button {
                    model.compress(urls: urlList)
                } label: {
                    Label(L("Compress"), systemImage: "archivebox")
                }
            }
            if settings.isContextItemVisible(.duplicate) {
                Button {
                    model.duplicate(urls: urlList)
                } label: {
                    Label(L("Duplicate"), systemImage: "plus.square.on.square")
                }
            }
            if settings.isContextItemVisible(.makeAlias) {
                Button {
                    model.makeAlias(urls: urlList)
                } label: {
                    Label(L("Make Alias"), systemImage: "link")
                }
            }
            if settings.isContextItemVisible(.quickLook) {
                Button {
                    model.quickLook(urls: urlList)
                } label: {
                    Label(L("Quick Look"), systemImage: "eye")
                }
            }
            Divider()
            Button {
                model.copyToPasteboard(urls: urlList)
            } label: {
                Label(L("Copy"), systemImage: "doc.on.doc")
            }
            if settings.isContextItemVisible(.copyPath) {
                Button {
                    model.copyPathToPasteboard(urls: urlList)
                } label: {
                    Label(L("Copy Path"), systemImage: "doc.on.clipboard")
                }
            }
            Divider()
            Button {
                model.activeSide = side
                pane.selection = urls
                model.copySelectionToOtherPane()
            } label: {
                Label(L("Copy to Other Pane"), systemImage: "rectangle.on.rectangle")
            }
            Button {
                model.activeSide = side
                pane.selection = urls
                model.moveSelectionToOtherPane()
            } label: {
                Label(L("Move to Other Pane"), systemImage: "arrow.right.doc.on.clipboard")
            }
            Divider()
            if settings.isContextItemVisible(.tags) {
                Menu {
                    ForEach(model.tags) { tag in
                        Toggle(isOn: Binding(
                            get: { model.hasTag(tag, urls: urls) },
                            set: { _ in model.toggleTag(tag, urls: urls) }
                        )) {
                            Text(tag.name)
                        }
                    }
                } label: {
                    Label(L("Tags"), systemImage: "tag")
                }
                Divider()
            }
            if urls.count == 1, let url = urls.first {
                if settings.isContextItemVisible(.share) {
                    ShareLink(item: url) {
                        Label(L("Share"), systemImage: "square.and.arrow.up")
                    }
                }
                if settings.isContextItemVisible(.openInTerminal) {
                    Button {
                        model.openInTerminal(url)
                    } label: {
                        Label(L("Open in Terminal"), systemImage: "terminal")
                    }
                }
                if settings.isContextItemVisible(.openInTextEditor), !isDirectory(url) {
                    Button {
                        model.openInTextEditor(url)
                    } label: {
                        Label(L("Open in Text Editor"), systemImage: "text.cursor")
                    }
                }
                if settings.isContextItemVisible(.revealInFinder) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    } label: {
                        Label(L("Reveal in Finder"), systemImage: "magnifyingglass")
                    }
                }
                if isDirectory(url) {
                    Button {
                        model.addFavorite(url)
                    } label: {
                        Label(L("Add to Favorites"), systemImage: "star")
                    }
                }
            }
        } else {
            Button {
                model.sheet = .newFolder
            } label: {
                Label(L("New Folder…"), systemImage: "folder.badge.plus")
            }
            Button {
                model.sheet = .newFile
            } label: {
                Label(L("New File…"), systemImage: "doc.badge.plus")
            }
            Divider()
            Button {
                model.activeSide = side
                model.pasteIntoActivePane()
            } label: {
                Label(L("Paste"), systemImage: "doc.on.clipboard")
            }
            .disabled(!model.canPaste)
            Divider()
            Button {
                model.openInTerminal(pane.url)
            } label: {
                Label(L("Open in Terminal"), systemImage: "terminal")
            }
            Button {
                model.sheet = .info(pane.url)
            } label: {
                Label(L("Get Info"), systemImage: "info.circle")
            }
            Button {
                model.addFavorite(pane.url)
            } label: {
                Label(L("Add to Favorites"), systemImage: "star")
            }
        }
    }

    private func appName(_ appURL: URL) -> String {
        FileManager.default.displayName(atPath: appURL.path)
    }

    /// 파일 아이콘. 얼라이어스/심볼릭 링크는 설정에 따라 화살표 배지 표시.
    @ViewBuilder
    private func itemIcon(_ item: FileItem) -> some View {
        let base = FileIconView(item: item, useThumbnails: settings.useThumbnails)
        if showAliasBadges && (item.isAlias || item.isSymlink) {
            base.overlay(alignment: .bottomLeading) {
                Image(systemName: "arrow.up.forward.circle.fill")
                    .font(.system(size: 8, weight: .bold))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.black, Color.white)
                    .offset(x: -2, y: 2)
            }
        } else {
            base
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    private func banner(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
            .background(color.opacity(0.15))
    }

    private static let iconCache = NSCache<NSURL, NSImage>()

    static func icon(for url: URL) -> NSImage {
        if let cached = iconCache.object(forKey: url as NSURL) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        iconCache.setObject(icon, forKey: url as NSURL)
        return icon
    }
}

/// 파일 아이콘 뷰. 썸네일이 켜져 있으면 QuickLook 썸네일을 비동기로 불러와 교체.
private struct FileIconView: View {
    let item: FileItem
    let useThumbnails: Bool
    @State private var thumbnail: NSImage?

    var body: some View {
        Image(nsImage: thumbnail ?? PaneView.icon(for: item.url))
            .resizable()
            .frame(width: 16, height: 16)
            .task(id: item.url) {
                thumbnail = nil
                guard useThumbnails, !item.isDirectory else { return }
                if let cached = ThumbnailCache.shared.cached(item.url) {
                    thumbnail = cached
                    return
                }
                let image = await ThumbnailCache.shared.thumbnail(for: item.url, points: 16)
                if !Task.isCancelled { thumbnail = image }
            }
    }
}

/// 패인 영역 안의 좌클릭을 감지해 활성화(이벤트는 소비하지 않음).
/// Table의 빈 영역 클릭까지 포함해 확실히 잡기 위해 로컬 이벤트 모니터 사용.
private struct PaneClickActivator: NSViewRepresentable {
    let onClick: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = ClickTrackingView()
        view.onClick = onClick
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? ClickTrackingView)?.onClick = onClick
    }

    final class ClickTrackingView: NSView {
        var onClick: (() -> Void)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard monitor == nil, window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window else { return event }
                let pointInView = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(pointInView) { self.onClick?() }
                return event
            }
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }
}
