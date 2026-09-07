import SwiftUI
import AppKit

/// 창을 반투명으로 설정해 사이드바·툴바의 글래스가 배경(데스크탑)을 비추도록 함(Tahoe 스타일).
struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            window.titlebarAppearsTransparent = true
            window.isOpaque = false
            window.backgroundColor = .clear
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
