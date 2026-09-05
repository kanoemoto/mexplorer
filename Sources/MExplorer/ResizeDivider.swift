import SwiftUI
import AppKit

/// 영역 경계 드래그 리사이즈 핸들.
/// 드래그 시작 시점의 base 값을 스냅샷해 전역 좌표 기준 절대 변위로 계산 → 떨림 없음.
struct ResizeDivider: View {
    /// 드래그 시작 시점의 기준 값(폭 등). 드래그 중 뷰가 재배치돼도 스냅샷을 유지.
    let base: Double
    let range: ClosedRange<Double>
    /// 프리뷰처럼 왼쪽으로 드래그할수록 값이 커지는 경우 true
    var invert: Bool = false
    let onChange: (Double) -> Void
    var onEnded: ((Double) -> Void)? = nil

    @State private var start: Double? = nil
    @State private var hovering = false

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 8)
            .overlay(
                RoundedRectangle(cornerRadius: 1)
                    .fill(hovering ? Color.accentColor.opacity(0.6)
                          : Color(nsColor: .separatorColor).opacity(0.6))
                    .frame(width: hovering ? 3 : 1)
            )
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        if start == nil { start = base }
                        onChange(clamped(from: value.translation.width))
                    }
                    .onEnded { value in
                        let result = clamped(from: value.translation.width)
                        (onEnded ?? onChange)(result)
                        start = nil
                    }
            )
    }

    private func clamped(from translation: CGFloat) -> Double {
        let delta = invert ? -Double(translation) : Double(translation)
        return min(range.upperBound, max(range.lowerBound, (start ?? base) + delta))
    }
}
