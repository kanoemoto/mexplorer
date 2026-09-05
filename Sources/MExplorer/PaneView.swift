import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MExplorerCore

struct PaneView: View {
    @Environment(AppModel.self) private var model
    let side: PaneSide

    private var pane: PaneModel { model.pane(for: side) }
    private var isActive: Bool { model.activeSide == side }

    var body: some View {
        @Bindable var pane = pane
        VStack(spacing: 0) {
            PathBar(side: side)
            Divider()

            if let errorText = pane.errorText {
                banner(errorText, color: .orange)
            }

            Table(of: FileItem.self, selection: $pane.selection, sortOrder: $pane.sortOrder) {
                TableColumn(L("Name"), value: \.name, comparator: .localizedStandard) { item in
                    HStack(spacing: 6) {
                        Image(nsImage: Self.icon(for: item.url))
                        Text(item.name)
                            .foregroundStyle(item.isHidden ? .secondary : .primary)
                    }
                }
                .width(min: 160)

                TableColumn(L("Size"), value: \.sizeValue) { item in
                    Text(item.sizeText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .width(min: 60, ideal: 80)

                TableColumn(L("Modified"), value: \.modifiedValue) { item in
                    Text(item.dateText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 140)

                TableColumn(L("Kind"), value: \.kind) { item in
                    Text(item.kind)
                        .foregroundStyle(.secondary)
                }
                .width(min: 80, ideal: 120)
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
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(isActive ? Color.accentColor : .clear)
                .frame(height: 2)
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.drop(urls: urls, to: side)
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { model.activeSide = side })
    }

    /// Finder식 컨텍스트 메뉴
    @ViewBuilder
    private func contextMenu(for urls: Set<URL>) -> some View {
        if !urls.isEmpty {
            let urlList = Array(urls)
            Button(L("Open")) { model.open(urls: urls, in: side) }
            if urls.count == 1, let url = urls.first {
                Menu(L("Open With")) {
                    ForEach(model.applications(toOpen: url), id: \.self) { appURL in
                        Button(appName(appURL)) {
                            model.open(urls: urlList, with: appURL)
                        }
                    }
                }
            }
            Divider()
            Button(L("Move to Trash"), role: .destructive) {
                model.activeSide = side
                pane.selection = urls
                model.trashSelection()
            }
            Divider()
            if urls.count == 1, let url = urls.first {
                Button(L("Get Info")) { model.sheet = .info(url) }
                Button(L("Rename…")) { model.sheet = .rename(url) }
            }
            Button(L("Compress")) { model.compress(urls: urlList) }
            Button(L("Duplicate")) { model.duplicate(urls: urlList) }
            Button(L("Make Alias")) { model.makeAlias(urls: urlList) }
            Button(L("Quick Look")) { model.quickLook(urls: urlList) }
            Divider()
            Button(L("Copy")) { model.copyToPasteboard(urls: urlList) }
            Divider()
            Button(L("Copy to Other Pane")) {
                model.activeSide = side
                pane.selection = urls
                model.copySelectionToOtherPane()
            }
            Button(L("Move to Other Pane")) {
                model.activeSide = side
                pane.selection = urls
                model.moveSelectionToOtherPane()
            }
            Divider()
            Menu(L("Tags")) {
                ForEach(model.tags) { tag in
                    Toggle(isOn: Binding(
                        get: { model.hasTag(tag, urls: urls) },
                        set: { _ in model.toggleTag(tag, urls: urls) }
                    )) {
                        Text(tag.name)
                    }
                }
            }
            Divider()
            if urls.count == 1, let url = urls.first {
                ShareLink(L("Share"), item: url)
                Button(L("Reveal in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                if isDirectory(url) {
                    Button(L("Add to Favorites")) { model.addFavorite(url) }
                }
            }
        } else {
            Button(L("New Folder…")) { model.sheet = .newFolder }
            Button(L("New File…")) { model.sheet = .newFile }
            Divider()
            Button(L("Paste")) {
                model.activeSide = side
                model.pasteIntoActivePane()
            }
            .disabled(!model.canPaste)
            Divider()
            Button(L("Get Info")) { model.sheet = .info(pane.url) }
            Button(L("Add to Favorites")) { model.addFavorite(pane.url) }
        }
    }

    private func appName(_ appURL: URL) -> String {
        FileManager.default.displayName(atPath: appURL.path)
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
