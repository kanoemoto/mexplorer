import SwiftUI
import AppKit

/// 단축키 녹화 버튼. 클릭 후 키 조합을 누르면 바인딩으로 저장.
struct ShortcutRecorder: View {
    let command: AppCommand
    @State private var store = ShortcutStore.shared
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stopRecording() : startRecording()
            } label: {
                Text(recording ? L("Recording…") : store.binding(command).display)
                    .monospaced()
                    .frame(minWidth: 90)
                    .foregroundStyle(recording ? Color.accentColor : .primary)
            }
            .buttonStyle(.bordered)

            Button {
                store.reset(command)
            } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .buttonStyle(.borderless)
            .help(L("Reset to Default"))
        }
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if let binding = Self.binding(from: event) {
                store.set(command, to: binding)
            }
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        recording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    /// NSEvent에서 ShortcutBinding 생성 (수정자 1개 이상 필수)
    static func binding(from event: NSEvent) -> ShortcutBinding? {
        var modifiers: [String] = []
        let flags = event.modifierFlags
        if flags.contains(.control) { modifiers.append("ctrl") }
        if flags.contains(.option) { modifiers.append("opt") }
        if flags.contains(.shift) { modifiers.append("shift") }
        if flags.contains(.command) { modifiers.append("cmd") }
        guard !modifiers.isEmpty else { return nil }

        let specials: [UInt16: String] = [
            36: "return", 51: "delete", 48: "tab", 49: "space", 53: "escape",
            126: "up", 125: "down", 123: "left", 124: "right",
        ]
        let key: String
        if let special = specials[event.keyCode] {
            key = special
        } else if let chars = event.charactersIgnoringModifiers?.lowercased(),
                  let first = chars.first, first.isLetter || first.isNumber || "[]./\\-=`;',".contains(first) {
            key = String(first)
        } else {
            return nil
        }
        return ShortcutBinding(key: key, modifiers: modifiers)
    }
}

/// 전역 핫키 녹화 (keyCode 기반).
struct GlobalHotKeyRecorder: View {
    @State private var settings = SettingsStore.shared
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? L("Recording…") : (settings.globalHotKey?.display ?? "—"))
                .monospaced()
                .frame(minWidth: 80)
                .foregroundStyle(recording ? Color.accentColor : .primary)
        }
        .buttonStyle(.bordered)
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            var modifiers: [String] = []
            let flags = event.modifierFlags
            if flags.contains(.control) { modifiers.append("ctrl") }
            if flags.contains(.option) { modifiers.append("opt") }
            if flags.contains(.shift) { modifiers.append("shift") }
            if flags.contains(.command) { modifiers.append("cmd") }
            if !modifiers.isEmpty {
                settings.setGlobalHotKey(
                    HotKeyBinding(keyCode: UInt32(event.keyCode), modifiers: modifiers))
            }
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}
