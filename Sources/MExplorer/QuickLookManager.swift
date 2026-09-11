import AppKit
import Quartz
import Carbon.HIToolbox

/// Finder의 "훑어보기(Quick Look)" 패널 표시.
@MainActor
final class QuickLookManager: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLookManager()

    private var urls: [URL] = []
    /// 패널이 키를 가져간 동안 화살표 키를 돌려보낼 창 (훑어보기를 연 쪽)
    private weak var sourceWindow: NSWindow?

    /// 패널이 떠 있는지. sharedPreviewPanelExists()를 먼저 봐야
    /// shared()가 패널을 새로 만들어버리는 부작용이 없다.
    var isVisible: Bool {
        QLPreviewPanel.sharedPreviewPanelExists()
            && (QLPreviewPanel.shared()?.isVisible ?? false)
    }

    func show(urls: [URL]) {
        guard !urls.isEmpty, let panel = QLPreviewPanel.shared() else { return }
        self.urls = urls
        sourceWindow = NSApp.keyWindow ?? NSApp.mainWindow
        panel.dataSource = self
        panel.delegate = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        guard QLPreviewPanel.sharedPreviewPanelExists() else { return }
        QLPreviewPanel.shared()?.orderOut(nil)
    }

    /// 스페이스바용: 떠 있으면 닫고, 아니면 연다.
    /// (패널이 키를 가져가면 두 번째 스페이스는 패널이 직접 처리해 닫히므로
    ///  여기까지 오지 않는 경우가 정상이다.)
    func toggle(urls: [URL]) {
        if isVisible {
            hide()
        } else {
            show(urls: urls)
        }
    }

    /// 패널이 떠 있는 동안 선택이 바뀌면 미리보기도 따라간다(Finder 동작).
    /// 선택이 비면 마지막 미리보기를 그대로 둔다.
    func update(urls newURLs: [URL]) {
        guard isVisible, !newURLs.isEmpty, newURLs != urls else { return }
        urls = newURLs
        QLPreviewPanel.shared()?.reloadData()
    }

    // MARK: - QLPreviewPanelDataSource

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!,
                                  previewItemAt index: Int) -> QLPreviewItem! {
        MainActor.assumeIsolated { urls[index] as NSURL }
    }

    // MARK: - QLPreviewPanelDelegate

    /// 패널이 키 창이 되면 화살표 키가 패인 목록에 닿지 않는다.
    /// 위/아래는 원래 창으로 돌려보내 선택이 움직이게 하고, 나머지(Esc 등)는 패널이 처리하게 둔다.
    nonisolated func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        MainActor.assumeIsolated {
            guard let event, event.type == .keyDown,
                  event.keyCode == UInt16(kVK_UpArrow) || event.keyCode == UInt16(kVK_DownArrow),
                  let window = sourceWindow else { return false }
            window.sendEvent(event)
            return true
        }
    }
}
