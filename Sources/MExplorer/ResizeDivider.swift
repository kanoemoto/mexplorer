import SwiftUI
import AppKit

/// 영역 경계 드래그 리사이즈 핸들. onDrag는 프레임당 증분(px)을 전달.
struct ResizeDivider: View {
    var onDrag: (CGFloat) -> Void
    var onEnded: (() -> Void)? = nil

    @State private var previous: CGFloat = 0
    @State private var hovering = false

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 8)
            .overlay(
                Rectangle()
                    .fill(hovering ? Color.accentColor.opacity(0.5)
                          : Color(nsColor: .separatorColor))
                    .frame(width: hovering ? 2 : 1)
            )
            .contentShape(Rectangle())
            .onHover { inside in
                hovering = inside
                if inside { NSCursor.resizeLeftRight.set() }
                else { NSCursor.arrow.set() }
            }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let delta = value.translation.width - previous
                        previous = value.translation.width
                        onDrag(delta)
                    }
                    .onEnded { _ in
                        previous = 0
                        onEnded?()
                    }
            )
    }
}
