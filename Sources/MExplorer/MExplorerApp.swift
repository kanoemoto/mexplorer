import SwiftUI
import AppKit

@main
struct MExplorerApp: App {
    @State private var model: AppModel

    init() {
        // swift run 실행 시에도 GUI 앱으로 포그라운드에 뜨도록
        NSApplication.shared.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup("MExplorer") {
            ContentView()
                .environment(model)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("새 폴더…") { model.sheet = .newFolder }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Button("새 파일…") { model.sheet = .newFile }
                    .keyboardShortcut("n", modifiers: [.command, .control])
            }

            CommandMenu("작업") {
                Button("반대 패인으로 복사") { model.copySelectionToOtherPane() }
                    .keyboardShortcut("5", modifiers: .command)
                Button("반대 패인으로 이동") { model.moveSelectionToOtherPane() }
                    .keyboardShortcut("6", modifiers: .command)
                Divider()
                Button("이름 변경…") { model.beginRename() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("휴지통으로 이동") { model.trashSelection() }
                    .keyboardShortcut(.delete, modifiers: .command)
            }

            CommandMenu("이동") {
                Button("뒤로") { model.activePane.goBack() }
                    .keyboardShortcut("[", modifiers: .command)
                Button("앞으로") { model.activePane.goForward() }
                    .keyboardShortcut("]", modifiers: .command)
                Button("상위 폴더") { model.activePane.goUp() }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Divider()
                Button("폴더로 이동…") { model.sheet = .goTo }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("패인 전환") { model.switchPane() }
                    .keyboardShortcut(.tab, modifiers: .control)
                Divider()
                Button("숨김 파일 토글") {
                    model.activePane.showHidden.toggle()
                }
                .keyboardShortcut(".", modifiers: [.command, .shift])
                Button("프리뷰 토글") { model.showPreview.toggle() }
                    .keyboardShortcut("p", modifiers: [.command, .option])
            }
        }
    }
}
