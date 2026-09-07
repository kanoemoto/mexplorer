import SwiftUI
import AppKit

/// 창 반투명 여부를 설정에 맞춰 반영 (Tahoe 글래스 on/off).
struct WindowConfigurator: NSViewRepresentable {
    let glass: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { apply(to: view.window) }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { apply(to: nsView.window) }
    }

    private func apply(to window: NSWindow?) {
        guard let window else { return }
        window.titlebarAppearsTransparent = glass
        window.isOpaque = !glass
        window.backgroundColor = glass ? .clear : .windowBackgroundColor
    }
}
