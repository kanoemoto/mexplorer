import ApplicationServices
import AppKit
// 사용: status [rows]  — 각 패인의 상태 문자열("N of M selected")을, rows를 주면 첫 패인의 행 이름·좌표도 출력
let pid = NSWorkspace.shared.runningApplications.first { $0.localizedName == "MExplorer" }!.processIdentifier
let app = AXUIElementCreateApplication(pid)
let wantRows = CommandLine.arguments.contains("rows")
var outlines: [AXUIElement] = []
func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?; AXUIElementCopyAttributeValue(el, name as CFString, &v); return v
}
func walk(_ el: AXUIElement, _ depth: Int) {
    guard depth < 20 else { return }
    let role = attr(el, kAXRoleAttribute) as? String ?? ""
    if role == "AXRow" { return }
    if role == "AXOutline" || role == "AXTable" { outlines.append(el); return }
    if let s = attr(el, kAXValueAttribute) as? String, s.contains("selected") || s.hasSuffix("items") {
        var p = CGPoint.zero
        if let pv = attr(el, kAXPositionAttribute) { AXValueGetValue(pv as! AXValue, .cgPoint, &p) }
        print("status x=\(Int(p.x)) \(s)")
    }
    for kid in (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(kid, depth + 1) }
}
for w in (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
// outlines[0]는 사이드바, [1]/[2]가 좌/우 패인
if wantRows, outlines.count > 1 {
    for (i, row) in ((attr(outlines[1], kAXChildrenAttribute) as? [AXUIElement]) ?? []).enumerated() {
        var p = CGPoint.zero, s = CGSize.zero
        if let pv = attr(row, kAXPositionAttribute) { AXValueGetValue(pv as! AXValue, .cgPoint, &p) }
        if let sv = attr(row, kAXSizeAttribute) { AXValueGetValue(sv as! AXValue, .cgSize, &s) }
        var name = "?"
        func firstText(_ el: AXUIElement, _ d: Int) {
            guard name == "?", d < 6 else { return }
            if attr(el, kAXRoleAttribute) as? String == "AXStaticText", let v = attr(el, kAXValueAttribute) as? String { name = v; return }
            for k in (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { firstText(k, d + 1) }
        }
        firstText(row, 0)
        print("row\(i) \(name) center=\(Int(p.x + s.width / 3)),\(Int(p.y + s.height / 2))")
    }
}
