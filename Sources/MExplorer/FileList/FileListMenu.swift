import AppKit
import MExplorerCore

/// 클로저를 실행하는 메뉴 항목. NSMenuItem은 target/action이 필요해서 감싼다.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, systemImage: String? = nil, image: NSImage? = nil,
         state: NSControl.StateValue = .off, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        self.state = state
        isEnabled = enabled
        if let image {
            self.image = image
        } else if let systemImage {
            self.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        }
    }

    required init(coder: NSCoder) { fatalError("코드로만 만든다") }

    @objc private func fire() { handler() }
}

/// Finder식 컨텍스트 메뉴. 항목 구성은 예전 SwiftUI `contextMenu(for:)`와 1:1이다.
@MainActor
enum FileListMenu {
    static func make(urls: [URL], rowRect: NSRect, in view: NSView,
                     model: AppModel, side: PaneSide, settings: SettingsStore) -> NSMenu {
        let menu = NSMenu()
        // 끄면 항목의 `isEnabled`가 그대로 쓰인다. 켜져 있으면(기본값) AppKit이 응답자
        // 체인으로 다시 판정해 `enabled:`로 꺼 둔 항목(붙여넣기)이 도로 켜진다.
        menu.autoenablesItems = false
        if urls.isEmpty {
            addEmptyAreaItems(to: menu, model: model, side: side)
        } else {
            addItemActions(to: menu, urls: urls, rowRect: rowRect, in: view,
                           model: model, side: side, settings: settings)
        }
        return menu
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    private static func selectAndRun(_ model: AppModel, _ side: PaneSide, _ urls: [URL],
                                     _ action: @escaping () -> Void) -> () -> Void {
        {
            model.activate(side)
            model.pane(for: side).selection = Set(urls)
            action()
        }
    }

    private static func addItemActions(to menu: NSMenu, urls: [URL], rowRect: NSRect, in view: NSView,
                                       model: AppModel, side: PaneSide, settings: SettingsStore) {
        let urlSet = Set(urls)
        let single = urls.count == 1 ? urls[0] : nil

        menu.addItem(ActionMenuItem(L("Open"), systemImage: "arrow.up.forward.app") {
            model.open(urls: urlSet, in: side)
        })
        if let single {
            let openWith = NSMenu()
            for app in model.applications(toOpen: single) {
                let icon = NSWorkspace.shared.icon(forFile: app.path)
                icon.size = NSSize(width: 16, height: 16)
                openWith.addItem(ActionMenuItem(FileManager.default.displayName(atPath: app.path), image: icon) {
                    model.open(urls: urls, with: app)
                })
            }
            let item = NSMenuItem(title: L("Open With"), action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "app.badge.checkmark", accessibilityDescription: nil)
            item.submenu = openWith
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Move to Trash"), systemImage: "trash",
                                    handler: selectAndRun(model, side, urls) { model.trashSelection() }))
        menu.addItem(.separator())
        if let single {
            menu.addItem(ActionMenuItem(L("Get Info"), systemImage: "info.circle") { model.sheet = .info(single) })
            menu.addItem(ActionMenuItem(L("Rename"), systemImage: "pencil",
                                        handler: selectAndRun(model, side, urls) { model.beginRename() }))
        } else {
            menu.addItem(ActionMenuItem(L("Batch Rename…"), systemImage: "pencil.and.list.clipboard",
                                        handler: selectAndRun(model, side, urls) { model.beginBatchRename() }))
        }
        if settings.isContextItemVisible(.compress) {
            menu.addItem(ActionMenuItem(L("Compress"), systemImage: "archivebox") { model.compress(urls: urls) })
        }
        if settings.isContextItemVisible(.duplicate) {
            menu.addItem(ActionMenuItem(L("Duplicate"), systemImage: "plus.square.on.square") { model.duplicate(urls: urls) })
        }
        if settings.isContextItemVisible(.makeAlias) {
            menu.addItem(ActionMenuItem(L("Make Alias"), systemImage: "link") { model.makeAlias(urls: urls) })
        }
        if settings.isContextItemVisible(.quickLook) {
            menu.addItem(ActionMenuItem(L("Quick Look"), systemImage: "eye") { model.quickLook(urls: urls) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Copy"), systemImage: "doc.on.doc") { model.copyToPasteboard(urls: urls) })
        if settings.isContextItemVisible(.copyPath) {
            menu.addItem(ActionMenuItem(L("Copy Path"), systemImage: "doc.on.clipboard") { model.copyPathToPasteboard(urls: urls) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Copy to Other Pane"), systemImage: "rectangle.on.rectangle",
                                    handler: selectAndRun(model, side, urls) { model.copySelectionToOtherPane() }))
        menu.addItem(ActionMenuItem(L("Move to Other Pane"), systemImage: "arrow.right.doc.on.clipboard",
                                    handler: selectAndRun(model, side, urls) { model.moveSelectionToOtherPane() }))
        menu.addItem(.separator())
        if settings.isContextItemVisible(.tags) {
            let tags = NSMenu()
            for tag in model.tags {
                tags.addItem(ActionMenuItem(tag.name, state: model.hasTag(tag, urls: urlSet) ? .on : .off) {
                    model.toggleTag(tag, urls: urlSet)
                })
            }
            let item = NSMenuItem(title: L("Tags"), action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "tag", accessibilityDescription: nil)
            item.submenu = tags
            menu.addItem(item)
            menu.addItem(.separator())
        }
        if let single {
            if settings.isContextItemVisible(.share) {
                menu.addItem(ActionMenuItem(L("Share"), systemImage: "square.and.arrow.up") {
                    NSSharingServicePicker(items: [single]).show(relativeTo: rowRect, of: view, preferredEdge: .minY)
                })
            }
            if settings.isContextItemVisible(.openInTerminal) {
                menu.addItem(ActionMenuItem(L("Open in Terminal"), systemImage: "terminal") { model.openInTerminal(single) })
            }
            if settings.isContextItemVisible(.openInTextEditor), !isDirectory(single) {
                menu.addItem(ActionMenuItem(L("Open in Text Editor"), systemImage: "text.cursor") { model.openInTextEditor(single) })
            }
            if settings.isContextItemVisible(.revealInFinder) {
                menu.addItem(ActionMenuItem(L("Reveal in Finder"), systemImage: "magnifyingglass") {
                    NSWorkspace.shared.activateFileViewerSelecting([single])
                })
            }
            if isDirectory(single) {
                menu.addItem(ActionMenuItem(L("Add to Favorites"), systemImage: "star") { model.addFavorite(single) })
            }
        }
    }

    private static func addEmptyAreaItems(to menu: NSMenu, model: AppModel, side: PaneSide) {
        let pane = model.pane(for: side)
        menu.addItem(ActionMenuItem(L("New Folder…"), systemImage: "folder.badge.plus") { model.sheet = .newFolder })
        menu.addItem(ActionMenuItem(L("New File…"), systemImage: "doc.badge.plus") { model.sheet = .newFile })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Paste"), systemImage: "doc.on.clipboard", enabled: model.canPaste) {
            model.activate(side)
            model.pasteIntoActivePane()
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Open in Terminal"), systemImage: "terminal") { model.openInTerminal(pane.url) })
        menu.addItem(ActionMenuItem(L("Get Info"), systemImage: "info.circle") { model.sheet = .info(pane.url) })
        menu.addItem(ActionMenuItem(L("Add to Favorites"), systemImage: "star") { model.addFavorite(pane.url) })
    }
}
