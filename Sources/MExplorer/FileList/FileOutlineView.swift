import AppKit

/// 마우스·키·메뉴를 직접 받는 아웃라인 뷰.
///
/// NSTableView는 mouseDown 안에서 자체 추적 루프를 돌리고 mouseUp까지 다 처리한 뒤에야
/// 돌아온다. 그래서 `super.mouseDown`이 **돌아온 시점**이 곧 "클릭이 끝난 시점"이다.
/// 활성 패인 전환처럼 뷰를 다시 그리게 하는 일은 반드시 그 뒤에 한다 — 그 전에 하면
/// 이번 클릭이 통째로 사라진다(SwiftUI 시도에서 실측).
final class FileOutlineView: NSOutlineView {
    /// (누른 행이 이미 단독 선택이었는가, 이벤트). super.mouseDown 완료 후 호출.
    var onClickFinished: ((Bool, NSEvent) -> Void)?
    /// Tab 등으로 키보드 포커스를 받았을 때
    var onActivate: (() -> Void)?
    /// 이번 mouseDown 동안 드래그 세션이 시작됐는가. 컨트롤러가 세운다.
    var dragDidBegin = false
    /// mouseDown 처리 중인가. 이 동안의 선택 변경은 컨트롤러가 모델 후속 처리를
    /// (활성 패인 전환 포함) `clickFinished`까지 미루는 데 쓴다.
    private(set) var isHandlingClick = false

    /// 이 마우스 누름이 이름 편집을 끝내는(또는 이미 끝낸) 클릭인가. 컨트롤러가 알려 준다 —
    /// 필드 에디터는 셀의 텍스트 필드가 쥐어 이 뷰의 `currentEditor()`로는 알 수 없다.
    var clickEndsNameEditing: (NSEvent) -> Bool = { _ in false }

    /// 키 처리. true를 돌려주면 여기서 끝, 아니면 NSOutlineView 기본(↑↓·타입 셀렉트 등).
    var onKey: ((NSEvent) -> Bool)?

    /// (우클릭한 행, -1이면 빈 곳) → 메뉴
    var contextMenuProvider: ((Int) -> NSMenu?)?

    // MARK: - 트리 배치

    /// 한 단계 들여쓰기 폭.
    static let indentPerLevel: CGFloat = 16
    /// 펼침 삼각형 칸의 폭. 이름 열의 안쪽 여백(`contentLeadingInset`) 안, 아이콘 바로 왼쪽에 둔다.
    private static let disclosureWidth: CGFloat = 12

    /// 이름 열 셀의 위치. AppKit 기본은 펼칠 수 있는 행에만 삼각형 폭만큼 셀을 더 밀어,
    /// 폴더와 파일의 아이콘이 어긋나고 헤더 정렬(`NameHeaderCell`)도 깨진다.
    /// 여기서는 단계만큼만 민다 — 0단계 행은 트리 도입 전과 같은 자리다.
    override func frameOfCell(atColumn column: Int, row: Int) -> NSRect {
        let frame = super.frameOfCell(atColumn: column, row: row)
        guard column >= 0, column < tableColumns.count,
              tableColumns[column] === outlineTableColumn else { return frame }
        let columnRect = rect(ofColumn: column)
        let x = columnRect.minX + CGFloat(level(forRow: row)) * Self.indentPerLevel
        return NSRect(x: x, y: frame.minY, width: max(0, columnRect.maxX - x), height: frame.height)
    }

    /// 펼침 삼각형은 셀 안쪽 여백에, 아이콘 바로 왼쪽에.
    override func frameOfOutlineCell(atRow row: Int) -> NSRect {
        let frame = super.frameOfOutlineCell(atRow: row)
        guard !frame.isEmpty, let column = outlineTableColumn,
              let index = tableColumns.firstIndex(where: { $0 === column }) else { return frame }
        let x = rect(ofColumn: index).minX + CGFloat(level(forRow: row)) * Self.indentPerLevel
            + FileRowView.contentLeadingInset - Self.disclosureWidth - 1
        return NSRect(x: x, y: frame.minY, width: Self.disclosureWidth, height: frame.height)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        // Finder처럼: 선택에 없는 행을 우클릭하면 그 행만 선택, 빈 곳은 선택 해제
        if row >= 0 {
            if !selectedRowIndexes.contains(row) {
                selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
        } else {
            deselectAll(nil)
        }
        return contextMenuProvider?(row)
    }

    override func keyDown(with event: NSEvent) {
        if onKey?(event) == true { return }
        super.keyDown(with: event)
    }

    override var acceptsFirstResponder: Bool { true }

    /// 클릭으로 키보드 포커스를 받는 경우에는 여기서 활성 패인을 바꾸지 않는다.
    /// AppKit이 이걸 `mouseDown`보다 **먼저** 부르기 때문에, 그 자리에서 `activeSide`를
    /// 바꾸면 두 패인을 담은 상위 SwiftUI가 다시 그려지고 그 갱신이 추적 루프가 끝날
    /// 때까지 밀려 하이라이트도 뗄 때 그려진다(실측: 좌우 번갈아 0/6 → 억제하면 6/6).
    /// 클릭 경로의 활성화는 `super.mouseDown`이 돌아온 뒤 `clickFinished`가 한다.
    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted, !isBecomingFirstResponderByClick { onActivate?() }
        return accepted
    }

    /// 지금 처리 중인 이벤트가 이 뷰 안을 누른 왼쪽 버튼 누름인가.
    /// (헤더·스크롤러 클릭은 `mouseDown`이 오지 않으므로 여기서 활성화해야 한다)
    private var isBecomingFirstResponderByClick: Bool {
        guard let event = NSApp.currentEvent, event.type == .leftMouseDown,
              let window, event.window === window else { return false }
        // `bounds`가 아니라 `visibleRect`다. 스크롤한 상태에서 헤더를 누르면 그 지점이
        // 내용 좌표로는 (스크롤된 만큼 아래인) `bounds` 안에 들어와, 목록을 누른 것으로
        // 오인해 활성화를 억제한다 — 헤더 클릭은 `mouseDown`이 오지 않으므로 그러면
        // 그 패인이 영영 활성화되지 않는다.
        return visibleRect.contains(convert(event.locationInWindow, from: nil))
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        // 삼각형을 누른 것은 선택이 아니라 펼치기다(Finder도 선택을 바꾸지 않는다).
        // 재클릭 이름 변경으로도 치지 않는다.
        let onDisclosure = row >= 0 && frameOfOutlineCell(atRow: row).contains(point)
        // 편집 중에 행(글자 밖)을 누르면 그 클릭은 편집을 끝내는 클릭이다. 행이 여전히 단독 선택이라
        // "선택된 행 재클릭"으로 치면 0.45초 뒤 편집이 다시 열려 끝낼 수가 없었다. 한 번 더 누르면 다시 연다.
        // AppKit은 대개 이 mouseDown에 오기 **전에** 편집을 끝내 버리므로(실측) "지금 편집 중인가"로는
        // 못 잡는다. 컨트롤러가 편집을 끝낸 이벤트를 기억해 두고, 같은 이벤트인지로 판정한다.
        let endsEditing = clickEndsNameEditing(event)
        if endsEditing {
            // 아이콘·빈 부분을 눌러도 필드 에디터가 first responder로 남아 편집이 그대로였다(실측).
            // 목록이 포커스를 되찾으면 편집이 끝나고 이름이 확정된다(controlTextDidEndEditing).
            // 글자 칸 안의 클릭은 필드가 받아 여기까지 오지 않는다 — 마우스로 커서 옮기기는 그대로다.
            window?.makeFirstResponder(self)
        }
        let wasSoleSelection = !onDisclosure && !endsEditing && row >= 0
            && selectedRowIndexes == IndexSet(integer: row)
        dragDidBegin = false
        isHandlingClick = true
        defer { isHandlingClick = false }
        // 데이터소스가 `outlineView(_:pasteboardWriterForItem:)`를 구현하고 있으면 NSTableView는
        // 이 누름이 드래그의 시작인지 지켜보려고 **선택 변경을 통째로 mouseUp까지 미룬다** —
        // 하이라이트도 뗄 때서야 그려져 "누르는 즉시 선택"이 깨진다. 최소 재현 앱으로 확인:
        // 드래그 소스 메서드를 떼면 6/6 즉시, 두면 0/6(nil을 돌려주거나 registerForDraggedTypes를
        // 빼도 그대로 — respondsToSelector 여부만 본다). 화면 플러시 문제가 아니라 선택 자체가
        // 늦는 것이라 displayIfNeeded·CATransaction.flush로는 고쳐지지 않는다(실측 0/6).
        // 그래서 수식키 없는 단순 누름이면 눌린 행을 먼저 선택해 하이라이트를 지금 그린다.
        // 이미 선택된 행은 건드리지 않는다 — 다중 선택을 끌기 시작하는 누름이 선택을 무너뜨린다.
        if row >= 0, !onDisclosure, !selectedRowIndexes.contains(row),
           event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        super.mouseDown(with: event)   // 추적 루프. mouseUp(또는 드롭)까지 여기서 끝난다.
        isHandlingClick = false
        onClickFinished?(wasSoleSelection, event)
    }
}
