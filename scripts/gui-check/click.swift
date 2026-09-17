import CoreGraphics
import Foundation
// 사용: click <x> <y> [clickCount] [down|up|both]  — CGEvent로 마우스 down/up. 이 앱에 실제로 전달된다.
let x = Double(CommandLine.arguments[1])!, y = Double(CommandLine.arguments[2])!
let count = CommandLine.arguments.count > 3 ? Int64(CommandLine.arguments[3])! : 1
let src = CGEventSource(stateID: .hidSystemState)
let pt = CGPoint(x: x, y: y)
let only = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : "both"   // down | up | both
let types: [CGEventType] = only == "down" ? [.leftMouseDown] : only == "up" ? [.leftMouseUp] : [.leftMouseDown, .leftMouseUp]
for type in types {
    let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: pt, mouseButton: .left)!
    e.setIntegerValueField(.mouseEventClickState, value: count)
    e.post(tap: .cghidEventTap)
}
