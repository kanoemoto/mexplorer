import SwiftUI
import AppKit
import MExplorerCore

/// 셀이 그릴 때 읽는 표시 설정의 묶음.
///
/// 이 값들은 셀 구성(`FileNameCell.configure`·날짜 열)에서 `SettingsStore.shared`를 직접
/// 읽으므로, 그것만으로는 **이미 그려진 목록이 설정 변경을 알 수 없다.** `PaneView.body`가
/// 이 구조체를 만들면서 각 설정을 읽어 관찰을 걸고, 값이 바뀌면 컨트롤러가 목록을 다시 그린다.
struct FileListDisplay: Equatable {
    let useThumbnails: Bool
    let showFoldersInBold: Bool
    let showAliasBadges: Bool
    let dateStyle: DateDisplayStyle

    @MainActor init(_ settings: SettingsStore) {
        useThumbnails = settings.useThumbnails
        showFoldersInBold = settings.showFoldersInBold
        showAliasBadges = settings.showAliasBadges
        dateStyle = settings.dateStyle
    }
}

/// 패인 목록. NSOutlineView를 감싼다. 모델의 items/selection/sortOrder를 프로퍼티로 받아
/// 바뀔 때마다 `updateNSView`가 컨트롤러에 넘긴다.
struct FileListView: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    let side: PaneSide
    let items: [FileItem]
    let children: [URL: [FileItem]]
    let expanded: Set<URL>
    let selection: Set<URL>
    let sortOrder: [KeyPathComparator<FileItem>]
    let renameRequest: URL?
    let display: FileListDisplay

    func makeCoordinator() -> FileListController {
        FileListController(model: model, side: side)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = FileOutlineView()
        // `style = .inset`은 이 구성에서 그리기에 반영되지 않는다 — effectiveStyle은 .inset(2)로
        // 바뀌는데 줄무늬도 선택 강조도 여전히 전폭·직각으로 그려졌다(실측). 그래서 여백과
        // 라운드는 `FileRowView`가 직접 그린다. 여기서는 기본 줄무늬를 끄기만 한다.
        outline.style = .plain
        outline.rowSizeStyle = .custom
        outline.rowHeight = 20
        outline.usesAlternatingRowBackgroundColors = false
        outline.allowsMultipleSelection = true
        outline.allowsEmptySelection = true
        outline.allowsColumnReordering = true
        outline.allowsColumnResizing = true
        outline.allowsTypeSelect = true
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        // 들여쓰기·삼각형 위치는 `FileOutlineView`가 직접 계산한다(이름 열의 18pt 안쪽 여백에 맞춤).
        outline.indentationPerLevel = FileOutlineView.indentPerLevel
        outline.indentationMarkerFollowsCell = false
        outline.registerForDraggedTypes([.fileURL])
        // 앱 안(패인끼리): 이동도 허락한다. 복사인지 이동인지는 `DropOperation`이 정한다.
        // `.generic`이 꼭 있어야 한다 — ⌘를 누르면 AppKit이 마스크를 `.generic`으로 좁히는데,
        // 소스 마스크에 없으면 교집합이 비어 ⌘ 드래그가 통째로 거부된다.
        outline.setDraggingSourceOperationMask([.copy, .move, .generic], forLocal: true)
        // 앱 밖(바탕화면·Finder·다른 앱): 항상 복사. 이동을 허락하면 Finder가 같은 볼륨에서는
        // 자기 규칙대로 원본을 옮겨 버린다(사용자 결정: 밖으로는 복사만).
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
        context.coordinator.apply(items: items, children: children, expanded: expanded,
                                  selection: selection,
                                  sortOrder: sortOrder, display: display)
        context.coordinator.handleRenameRequest(renameRequest)
    }
}
