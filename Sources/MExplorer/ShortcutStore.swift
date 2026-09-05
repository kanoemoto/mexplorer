import SwiftUI
import AppKit

/// 사용자 정의 가능한 앱 명령
enum AppCommand: String, CaseIterable, Identifiable {
    case newFolder, newFile, copyToOther, moveToOther, rename, trash
    case back, forward, up, find, goTo, saveWorkspace, switchPane
    case toggleHidden, togglePreview

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .newFolder: "New Folder…"
        case .newFile: "New File…"
        case .copyToOther: "Copy to Other Pane"
        case .moveToOther: "Move to Other Pane"
        case .rename: "Rename…"
        case .trash: "Move to Trash"
        case .back: "Back"
        case .forward: "Forward"
        case .up: "Enclosing Folder"
        case .find: "Find…"
        case .goTo: "Go to Folder…"
        case .saveWorkspace: "Save as Workspace…"
        case .switchPane: "Switch Pane"
        case .toggleHidden: "Toggle Hidden Files"
        case .togglePreview: "Toggle Preview"
        }
    }

    var defaultBinding: ShortcutBinding {
        switch self {
        case .newFolder: .init(key: "n", modifiers: ["cmd", "shift"])
        case .newFile: .init(key: "n", modifiers: ["cmd", "ctrl"])
        case .copyToOther: .init(key: "5", modifiers: ["cmd"])
        case .moveToOther: .init(key: "6", modifiers: ["cmd"])
        case .rename: .init(key: "r", modifiers: ["cmd"])
        case .trash: .init(key: "delete", modifiers: ["cmd"])
        case .back: .init(key: "[", modifiers: ["cmd"])
        case .forward: .init(key: "]", modifiers: ["cmd"])
        case .up: .init(key: "up", modifiers: ["cmd"])
        case .find: .init(key: "f", modifiers: ["cmd"])
        case .goTo: .init(key: "g", modifiers: ["cmd", "shift"])
        case .saveWorkspace: .init(key: "s", modifiers: ["cmd", "shift"])
        case .switchPane: .init(key: "tab", modifiers: ["ctrl"])
        case .toggleHidden: .init(key: ".", modifiers: ["cmd", "shift"])
        case .togglePreview: .init(key: "p", modifiers: ["cmd", "opt"])
        }
    }
}

struct ShortcutBinding: Codable, Equatable {
    var key: String
    var modifiers: [String]

    var keyEquivalent: KeyEquivalent? {
        switch key {
        case "return": .return
        case "delete": .delete
        case "up": .upArrow
        case "down": .downArrow
        case "left": .leftArrow
        case "right": .rightArrow
        case "tab": .tab
        case "space": .space
        case "escape": .escape
        default: key.first.map { KeyEquivalent($0) }
        }
    }

    var eventModifiers: EventModifiers {
        var result: EventModifiers = []
        if modifiers.contains("cmd") { result.insert(.command) }
        if modifiers.contains("shift") { result.insert(.shift) }
        if modifiers.contains("opt") { result.insert(.option) }
        if modifiers.contains("ctrl") { result.insert(.control) }
        return result
    }

    /// ⌃⌥⇧⌘ + 키 형태의 표시 문자열
    var display: String {
        var text = ""
        if modifiers.contains("ctrl") { text += "⌃" }
        if modifiers.contains("opt") { text += "⌥" }
        if modifiers.contains("shift") { text += "⇧" }
        if modifiers.contains("cmd") { text += "⌘" }
        text += keyDisplay
        return text
    }

    private var keyDisplay: String {
        switch key {
        case "return": "↩"
        case "delete": "⌫"
        case "up": "↑"
        case "down": "↓"
        case "left": "←"
        case "right": "→"
        case "tab": "⇥"
        case "space": "␣"
        case "escape": "⎋"
        default: key.uppercased()
        }
    }
}

@MainActor
@Observable
final class ShortcutStore {
    static let shared = ShortcutStore()

    private(set) var bindings: [String: ShortcutBinding] = [:]
    private static let key = "shortcuts.json"

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode([String: ShortcutBinding].self, from: data) {
            bindings = decoded
        }
    }

    func binding(_ command: AppCommand) -> ShortcutBinding {
        bindings[command.rawValue] ?? command.defaultBinding
    }

    func keyboardShortcut(_ command: AppCommand) -> KeyboardShortcut? {
        let binding = binding(command)
        guard let key = binding.keyEquivalent else { return nil }
        return KeyboardShortcut(key, modifiers: binding.eventModifiers)
    }

    func set(_ command: AppCommand, to binding: ShortcutBinding) {
        bindings[command.rawValue] = binding
        persist()
    }

    func reset(_ command: AppCommand) {
        bindings[command.rawValue] = nil
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(bindings) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

extension View {
    /// 저장소의 사용자 정의 단축키를 적용 (없으면 그대로)
    @ViewBuilder
    func shortcut(_ command: AppCommand, store: ShortcutStore) -> some View {
        if let shortcut = store.keyboardShortcut(command) {
            self.keyboardShortcut(shortcut)
        } else {
            self
        }
    }
}
