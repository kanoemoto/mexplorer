import AppKit

/// 목록의 행 배경을 직접 그린다.
///
/// **좌우에 여백을 두기** 위한 것이다. AppKit의 `NSTableView.Style.inset`으로는 되지 않았다 —
/// `effectiveStyle`은 `.inset`으로 바뀌는데 교차 줄무늬도 선택 강조도 전폭으로 그려졌다(실측).
/// 그래서 기본 줄무늬(`usesAlternatingRowBackgroundColors`)를 끄고 여기서 둘 다 그린다.
final class FileRowView: NSTableRowView {
    /// 좌우 여백.
    static let horizontalInset: CGFloat = 8

    /// 양끝 모서리 반지름. **0 = 직각이며, 의도한 값이다.**
    /// 한때 5pt로 둥글게 했다가 원래의 직각으로 되돌렸다. 여백은 그대로 두고
    /// 모서리만 되돌린 것이라 이 값만 바꾸면 언제든 다시 둥글어진다.
    static let cornerRadius: CGFloat = 0

    /// 줄무늬 **안쪽**의 왼쪽 여백. 셀 내용(아이콘)이 여기서부터 시작한다.
    /// 테이블 좌표 기준이라 `horizontalInset`을 포함한 값이다 — 셀의 선행 제약에 그대로 쓴다.
    /// 이걸 `horizontalInset`보다 작게 두면 아이콘이 줄무늬 **밖으로** 삐져나온다
    /// (예전 값 2pt가 그랬다: 줄무늬는 8pt에서 시작하는데 아이콘이 2pt에 있었다).
    static let contentLeadingInset: CGFloat = 18

    /// 줄무늬를 칠할 행인지. 행 번호는 정렬·스크롤로 계속 바뀌므로 저장하지 않고
    /// 그릴 때마다 테이블에 묻는다. 재사용된 행 뷰가 옛 번호를 들고 있는 일이 없다.
    private var isStripedRow: Bool {
        guard let table = superview as? NSTableView else { return false }
        let row = table.row(for: self)
        guard row >= 0 else { return false }
        return row.isMultiple(of: 2) == false
    }

    private var insetBounds: NSRect {
        bounds.insetBy(dx: Self.horizontalInset, dy: 0)
    }

    private func fill(_ color: NSColor) {
        let rect = insetBounds
        guard rect.width > 0 else { return }
        color.setFill()
        NSBezierPath(roundedRect: rect,
                     xRadius: Self.cornerRadius,
                     yRadius: Self.cornerRadius).fill()
    }

    override func drawBackground(in dirtyRect: NSRect) {
        // 패인 전체 배경은 상위 뷰가 칠한다. 여기서는 줄무늬만 얹는다.
        guard isStripedRow else { return }
        fill(.alternatingContentBackgroundColors[1])
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        // 활성 패인의 선택은 진한 강조색, 비활성 패인은 회색 — AppKit 기본과 같은 규칙이다.
        fill(isEmphasized ? .selectedContentBackgroundColor
                          : .unemphasizedSelectedContentBackgroundColor)
    }
}

/// 이름 열 헤더. 제목을 행 내용과 같은 x에서 시작시킨다.
///
/// `FileRowView.contentLeadingInset`만큼 행 내용을 들여쓰면 헤더만 왼쪽에 남아 어긋난다.
/// 다른 열은 셀도 헤더도 기본 여백이라 손대지 않는다 — 이름 열에만 붙인다.
final class NameHeaderCell: NSTableHeaderCell {
    /// NSTableHeaderCell이 제목에 이미 두고 있는 기본 여백. 이만큼은 빼고 밀어야
    /// 행 내용과 정확히 맞는다.
    private static let builtInPadding: CGFloat = 4

    override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
        let shift = FileRowView.contentLeadingInset - Self.builtInPadding
        var frame = cellFrame
        frame.origin.x += shift
        frame.size.width = max(0, frame.size.width - shift)
        super.drawInterior(withFrame: frame, in: controlView)
    }
}
