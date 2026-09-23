import AppKit

/// 목록의 행 배경을 직접 그린다.
///
/// Finder 목록처럼 **좌우에 여백을 두고 양끝을 둥글게** 만들기 위한 것이다.
/// AppKit의 `NSTableView.Style.inset`으로는 되지 않았다 — `effectiveStyle`은 `.inset`으로
/// 바뀌는데 교차 줄무늬도 선택 강조도 전폭·직각으로 그려졌다(실측). 그래서 기본 줄무늬
/// (`usesAlternatingRowBackgroundColors`)를 끄고 여기서 둘 다 그린다.
final class FileRowView: NSTableRowView {
    /// 좌우 여백과 모서리 반지름.
    static let horizontalInset: CGFloat = 8
    static let cornerRadius: CGFloat = 5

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
