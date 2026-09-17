import SwiftUI
import AppKit
import MExplorerCore

/// 패인 목록. NSOutlineView를 감싼다. 모델의 items/selection/sortOrder를 프로퍼티로 받아
/// 바뀔 때마다 `updateNSView`가 컨트롤러에 넘긴다.
struct FileListView: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    let side: PaneSide
    let items: [FileItem]
    let selection: Set<URL>
    let sortOrder: [KeyPathComparator<FileItem>]
    let renameRequest: URL?

    func makeCoordinator() -> FileListController {
        FileListController(model: model, side: side)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = FileOutlineView()
        outline.rowSizeStyle = .custom
        outline.rowHeight = 20
        outline.style = .plain
        outline.usesAlternatingRowBackgroundColors = true
        outline.allowsMultipleSelection = true
        outline.allowsEmptySelection = true
        outline.allowsColumnReordering = true
        outline.allowsColumnResizing = true
        outline.allowsTypeSelect = true
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.indentationPerLevel = 0
        outline.registerForDraggedTypes([.fileURL])
        outline.setDraggingSourceOperationMask(.copy, forLocal: true)
        outline.setDraggingSourceOperationMask(.copy, forLocal: false)
        context.coordinator.attach(to: outline)
        // autosave는 열이 다 만들어진 뒤에 켠다. 먼저 켜면 AppKit이 빈 열 구성을 붙잡아
        // 사용자가 폭·순서를 바꿔도 저장되지 않는다(실측).
        outline.autosaveName = "pane.columns"       // 두 패인이 같은 열 구성을 쓴다
        outline.autosaveTableColumns = true

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.apply(items: items, selection: selection, sortOrder: sortOrder)
        context.coordinator.handleRenameRequest(renameRequest)
    }
}
