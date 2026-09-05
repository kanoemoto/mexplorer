import SwiftUI

extension View {
    /// 떠 있는 패널용 Liquid Glass 배경 (macOS 26+), 이전 버전은 머티리얼로 폴백.
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat = 12) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                )
        }
    }

    /// 상단/하단 바 등 크롬 영역용 반투명 글래스 배경.
    func glassBar() -> some View {
        self.background(.ultraThinMaterial)
    }
}
