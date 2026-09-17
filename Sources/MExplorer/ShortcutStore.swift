import SwiftUI
import AppKit
import Carbon.HIToolbox

/// 사용자 정의 가능한 앱 명령
enum AppCommand: String, CaseIterable, Identifiable {
    case newFolder, newFile, copyToOther, moveToOther, rename, trash
    case back, forward, up, find, goTo, saveWorkspace, switchPane
    case toggleHidden, togglePreview
    // 컨텍스트 메뉴에만 있던 동작들 (메뉴바 노출 + 사용자 정의 단축키)
    case open, quickLook, getInfo, duplicate, makeAlias, compress
    case copyItems, copyPath, paste, selectAll
    case batchRename, openInTerminal, openInTextEditor
    case revealInFinder, addToFavorites, refresh

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .newFolder: "New Folder…"
        case .newFile: "New File…"
        case .copyToOther: "Copy to Other Pane"
        case .moveToOther: "Move to Other Pane"
        case .rename: "Rename"   // 시트가 아니라 목록 안에서 바로 고친다 — 말줄임표 없음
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
        case .open: "Open"
        case .quickLook: "Quick Look"
        case .getInfo: "Get Info"
        case .duplicate: "Duplicate"
        case .makeAlias: "Make Alias"
        case .compress: "Compress"
        case .copyItems: "Copy"
        case .copyPath: "Copy Path"
        case .paste: "Paste"
        case .selectAll: "Select All"
        case .batchRename: "Batch Rename…"
        case .openInTerminal: "Open in Terminal"
        case .openInTextEditor: "Open in Text Editor"
        case .revealInFinder: "Reveal in Finder"
        case .addToFavorites: "Add to Favorites"
        case .refresh: "Refresh"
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
        // Finder가 정의한 조합은 근육 기억을 위해 그대로 따른다
        // (⌘I 정보, ⌘D 복제, ⌃⌘A 가상본, ⌘Y 훑어보기, ⌥⌘C 경로 복사, ⌃⌘T 사이드바에 추가)
        case .open: .init(key: "o", modifiers: ["cmd"])
        case .quickLook: .init(key: "y", modifiers: ["cmd"])
        case .getInfo: .init(key: "i", modifiers: ["cmd"])
        case .duplicate: .init(key: "d", modifiers: ["cmd"])
        case .makeAlias: .init(key: "a", modifiers: ["cmd", "ctrl"])
        case .compress: .init(key: "", modifiers: [])  // 기본 단축키 없음
        case .copyItems: .init(key: "c", modifiers: ["cmd"])
        case .copyPath: .init(key: "c", modifiers: ["cmd", "opt"])
        case .paste: .init(key: "v", modifiers: ["cmd"])
        case .selectAll: .init(key: "a", modifiers: ["cmd"])
        case .batchRename: .init(key: "r", modifiers: ["cmd", "opt"])
        case .openInTerminal: .init(key: "t", modifiers: ["cmd", "opt"])
        case .openInTextEditor: .init(key: "e", modifiers: ["cmd", "opt"])
        case .revealInFinder: .init(key: "f", modifiers: ["cmd", "shift"])
        case .addToFavorites: .init(key: "t", modifiers: ["cmd", "ctrl"])
        case .refresh: .init(key: "r", modifiers: ["cmd", "shift"])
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

    var eventModifiers: SwiftUI.EventModifiers {
        var result: SwiftUI.EventModifiers = []
        if modifiers.contains("cmd") { result.insert(.command) }
        if modifiers.contains("shift") { result.insert(.shift) }
        if modifiers.contains("opt") { result.insert(.option) }
        if modifiers.contains("ctrl") { result.insert(.control) }
        return result
    }

    /// ⌃⌥⇧⌘ + 키 형태의 표시 문자열. 키가 없으면 "미지정"임을 분명히 보여 준다.
    var display: String {
        guard !key.isEmpty else { return "—" }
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

/// 전역 핫키 바인딩 (Carbon 등록용 keyCode 포함)
struct HotKeyBinding: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: [String]

    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if modifiers.contains("cmd") { result |= UInt32(cmdKey) }
        if modifiers.contains("shift") { result |= UInt32(shiftKey) }
        if modifiers.contains("opt") { result |= UInt32(optionKey) }
        if modifiers.contains("ctrl") { result |= UInt32(controlKey) }
        return result
    }

    var display: String {
        var text = ""
        if modifiers.contains("ctrl") { text += "⌃" }
        if modifiers.contains("opt") { text += "⌥" }
        if modifiers.contains("shift") { text += "⇧" }
        if modifiers.contains("cmd") { text += "⌘" }
        text += Self.keyName(for: keyCode)
        return text
    }

    static func keyName(for keyCode: UInt32) -> String {
        let map: [UInt32: String] = [
            0: "A", 11: "B", 8: "C", 2: "D", 14: "E", 3: "F", 5: "G", 4: "H",
            34: "I", 38: "J", 40: "K", 37: "L", 46: "M", 45: "N", 31: "O", 35: "P",
            12: "Q", 15: "R", 1: "S", 17: "T", 32: "U", 9: "V", 13: "W", 7: "X",
            16: "Y", 6: "Z", 49: "␣", 36: "↩", 48: "⇥", 53: "⎋",
            18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        ]
        return map[keyCode] ?? "?"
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
