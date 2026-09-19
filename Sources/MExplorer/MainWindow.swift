import AppKit
import SwiftUI

/// 메인 창을 하나로 유지하기 위한 것들.
///
/// Scene을 `WindowGroup`이 아니라 `Window`로 둔 것이 1차 방어다 — 창이 둘 이상 생길 수 없다.
/// 그것만으로 막히지 않는 경로가 둘 더 있어서 여기서 함께 처리한다.
///   1. 같은 번들 ID의 **다른 프로세스**. 경로가 다르면 macOS는 둘 다 띄운다
///      (`/Applications/MExplorer.app`과 저장소의 `build/MExplorer.app`처럼).
///      사용자에게는 Dock 아이콘을 눌렀는데 창이 또 뜬 것으로 보인다.
///   2. `Window` Scene은 창을 닫으면 NSWindow가 **사라진다.** 그래서 전역 핫키와
///      메뉴바의 "Show MExplorer"가 `NSApp.windows`에서 아무것도 못 찾고 조용히 실패한다.
enum MainWindow {
    /// `Window(id:)`와 `openWindow(id:)`가 같은 값을 써야 한다.
    static let id = "main"
}

/// 이미 떠 있는 같은 앱이 있으면 그쪽을 깨우고 이 프로세스는 끝낸다.
enum SingleInstanceGuard {
    /// 앱이 뜨기 전에 가장 먼저 부른다.
    ///
    /// `swift run`처럼 번들이 없으면 번들 ID를 알 수 없어 그냥 넘어간다 — 개발 실행까지
    /// 막으면 앱을 띄워 둔 채 고칠 수가 없다.
    static func activateExistingAndExitIfRunning() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        let mine = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != mine && !$0.isTerminated }
        guard let existing = others.first else { return }

        existing.activate(options: [.activateAllWindows])
        // 저쪽이 창을 닫아 둔 상태일 수 있으니 reopen 이벤트도 보낸다.
        // 저쪽의 applicationShouldHandleReopen이 창을 다시 띄운다.
        if let url = existing.bundleURL {
            NSWorkspace.shared.openApplication(at: url,
                                               configuration: NSWorkspace.OpenConfiguration())
        }
        exit(0)
    }
}

/// 메인 창을 다시 보여 주는 단일 창구. AppKit 쪽(전역 핫키·메뉴바·Dock 클릭)에서 쓴다.
@MainActor
final class MainWindowPresenter {
    static let shared = MainWindowPresenter()

    /// SwiftUI의 `openWindow`를 담아 둔다. 창이 닫혀 NSWindow가 없을 때 쓸 유일한 수단이라
    /// 뷰가 살아 있는 동안 `ContentView`가 심어 둔다.
    var openMainWindow: (() -> Void)?

    /// 창이 있으면 앞으로 가져오고, 없으면 다시 연다. 어느 쪽이든 앱을 활성화한다.
    func show() {
        NSApp.setActivationPolicy(.regular)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Dock 아이콘 클릭(reopen)을 받아 창을 다시 띄운다.
///
/// 기본 동작에 맡기면 창이 없을 때 SwiftUI가 알아서 열어 주긴 하지만, Dock 숨김 상태
/// (`.accessory` 정책)에서 돌아오는 경로까지는 책임지지 않는다. 명시적으로 처리한다.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { MainWindowPresenter.shared.show() }
        return true
    }

    /// 창을 닫아도 앱을 끝내지 않는다.
    ///
    /// `Window` Scene은 마지막 창이 닫히면 앱을 종료시킨다(`WindowGroup`은 살아 있었다).
    /// 종료되면 Dock 아이콘을 누를 때마다 앱이 새로 떠서 **매번 새 창**이 뜨고 하던 상태가
    /// 사라진다 — 고치려던 증상 그대로다. 살려 두면 같은 창이 그대로 돌아온다.
    /// 끝내는 수단은 ⌘Q와 메뉴바 아이콘의 Quit이 있다.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
