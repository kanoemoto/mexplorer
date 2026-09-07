import SwiftUI

@MainActor
extension View {
    private var glassEnabled: Bool { SettingsStore.shared.liquidGlass }

    /// 떠 있는 패널용 Liquid Glass 배경 (설정 off 시 불투명 폴백).
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat = 12) -> some View {
        if glassEnabled, #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else if glassEnabled {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        } else {
            self.background(Color(nsColor: .windowBackgroundColor),
                            in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
        }
    }

    /// 상단/하단 바 등 크롬 영역용 배경.
    @ViewBuilder
    func glassBar() -> some View {
        if glassEnabled {
            self.background(.ultraThinMaterial)
        } else {
            self.background(Color(nsColor: .windowBackgroundColor))
        }
    }

    /// 인터랙티브 글래스 캡슐(툴바 버튼 그룹 등).
    @ViewBuilder
    func glassCapsule() -> some View {
        if glassEnabled, #available(macOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: .capsule)
        } else if glassEnabled {
            self.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
        } else {
            self.background(Color(nsColor: .controlBackgroundColor), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
        }
    }
}
