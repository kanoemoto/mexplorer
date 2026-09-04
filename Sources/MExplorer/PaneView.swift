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
                TableColumn("이름", value: \.name, comparator: .localizedStandard) { item in
                    HStack(spacing: 6) {
                        Image(nsImage: Self.icon(for: item.url))
                        Text(item.name)
                            .foregroundStyle(item.isHidden ? .secondary : .primary)
                    }
                }
                .width(min: 160)

                TableColumn("크기", value: \.sizeValue) { item in
                    Text(item.sizeText)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .width(min: 60, ideal: 80)

                TableColumn("수정일", value: \.modifiedValue) { item in
                    Text(item.dateText)
                        .foregroundStyle(.secondary)
                }
                .width(min: 100, ideal: 140)

                TableColumn("종류", value: \.kind) { item in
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

    @ViewBuilder
    private func contextMenu(for urls: Set<URL>) -> some View {
        if !urls.isEmpty {
            Button("반대 패인으로 복사") {
                model.activeSide = side
                pane.selection = urls
                model.copySelectionToOtherPane()
            }
            Button("반대 패인으로 이동") {
                model.activeSide = side
                pane.selection = urls
                model.moveSelectionToOtherPane()
            }
            Divider()
            if urls.count == 1, let url = urls.first {
                Button("이름 변경…") { model.sheet = .rename(url) }
                Button("Finder에서 보기") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
                if isDirectory(url) {
                    Button("즐겨찾기에 추가") { model.addFavorite(url) }
                }
                Divider()
            }
            Button("휴지통으로 이동", role: .destructive) {
                model.activeSide = side
                pane.selection = urls
                model.trashSelection()
            }
        } else {
            Button("새 폴더…") { model.sheet = .newFolder }
            Button("새 파일…") { model.sheet = .newFile }
            Button("즐겨찾기에 추가") { model.addFavorite(pane.url) }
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
