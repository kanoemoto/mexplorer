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

    /// 키 처리. true를 돌려주면 여기서 끝, 아니면 NSOutlineView 기본(↑↓·타입 셀렉트 등).
    var onKey: ((NSEvent) -> Bool)?

    /// (우클릭한 행, -1이면 빈 곳) → 메뉴
    var contextMenuProvider: ((Int) -> NSMenu?)?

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

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onActivate?() }
        return accepted
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        let wasSoleSelection = row >= 0 && selectedRowIndexes == IndexSet(integer: row)
        dragDidBegin = false
        // 데이터소스가 `outlineView(_:pasteboardWriterForItem:)`를 구현하고 있으면 NSTableView는
        // 이 누름이 드래그의 시작인지 지켜보려고 **선택 변경을 통째로 mouseUp까지 미룬다** —
        // 하이라이트도 뗄 때서야 그려져 "누르는 즉시 선택"이 깨진다. 최소 재현 앱으로 확인:
        // 드래그 소스 메서드를 떼면 6/6 즉시, 두면 0/6(nil을 돌려주거나 registerForDraggedTypes를
        // 빼도 그대로 — respondsToSelector 여부만 본다). 화면 플러시 문제가 아니라 선택 자체가
        // 늦는 것이라 displayIfNeeded·CATransaction.flush로는 고쳐지지 않는다(실측 0/6).
        // 그래서 수식키 없는 단순 누름이면 눌린 행을 먼저 선택해 하이라이트를 지금 그린다.
        // 이미 선택된 행은 건드리지 않는다 — 다중 선택을 끌기 시작하는 누름이 선택을 무너뜨린다.
        if row >= 0, !selectedRowIndexes.contains(row),
           event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        super.mouseDown(with: event)   // 추적 루프. mouseUp(또는 드롭)까지 여기서 끝난다.
        onClickFinished?(wasSoleSelection, event)
    }
}
