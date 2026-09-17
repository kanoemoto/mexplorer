import ApplicationServices
import AppKit
import CoreGraphics

// 사용: latency <expectPrefix> [측정할 행 인덱스...]
//  - 왼쪽 패인의 첫 행들을 범위 조회(AXUIElementCopyAttributeValues)로만 읽는다.
//    10,000행짜리 폴더에서 children 전체를 열거하면 그 자체로 수십 초가 걸린다.
//  - 첫 행 이름이 expectPrefix로 시작하지 않으면 **클릭하지 않고 중단한다**(안전장치).
//  - 클릭을 보낸 순간부터 AXSelectedRows의 AXIndex가 목표 행이 될 때까지의 시간을 잰다.

let args = CommandLine.arguments
guard args.count >= 2 else { fputs("usage: latency <expectPrefix> [rows...]\n", stderr); exit(2) }
let expectPrefix = args[1]
let targetRows = args.dropFirst(2).compactMap { Int($0) }

guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == "MExplorer" }) else {
    fputs("MExplorer가 떠 있지 않다\n", stderr); exit(2)
}
let ax = AXUIElementCreateApplication(app.processIdentifier)

func attr(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
    var v: CFTypeRef?
    AXUIElementCopyAttributeValue(el, name as CFString, &v)
    return v
}
func ranged(_ el: AXUIElement, _ name: String, _ from: Int, _ count: Int) -> [AXUIElement] {
    var v: CFArray?
    AXUIElementCopyAttributeValues(el, name as CFString, from, count, &v)
    return (v as? [AXUIElement]) ?? []
}
func frame(_ el: AXUIElement) -> CGRect {
    var p = CGPoint.zero, s = CGSize.zero
    if let pv = attr(el, kAXPositionAttribute) { AXValueGetValue(pv as! AXValue, .cgPoint, &p) }
    if let sv = attr(el, kAXSizeAttribute) { AXValueGetValue(sv as! AXValue, .cgSize, &s) }
    return CGRect(origin: p, size: s)
}
func firstText(_ el: AXUIElement, _ depth: Int = 0) -> String? {
    if depth > 5 { return nil }
    if attr(el, kAXRoleAttribute) as? String == "AXStaticText",
       let v = attr(el, kAXValueAttribute) as? String { return v }
    for kid in (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] {
        if let found = firstText(kid, depth + 1) { return found }
    }
    return nil
}

// 아웃라인 찾기 (AXRow 안으로는 내려가지 않는다)
var outlines: [AXUIElement] = []
func walk(_ el: AXUIElement, _ depth: Int) {
    guard depth < 20, outlines.count < 3 else { return }
    let role = attr(el, kAXRoleAttribute) as? String ?? ""
    if role == "AXRow" { return }
    if role == "AXOutline" || role == "AXTable" { outlines.append(el); return }
    for kid in (attr(el, kAXChildrenAttribute) as? [AXUIElement]) ?? [] { walk(kid, depth + 1) }
}
for w in (attr(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? [] { walk(w, 0) }
guard outlines.count > 1 else { fputs("패인 아웃라인을 못 찾았다\n", stderr); exit(2) }
let pane = outlines[1]   // [0] 사이드바, [1] 좌패인

let total = (attr(pane, kAXChildrenAttribute + "Count") as? Int)
    ?? (attr(pane, "AXRowCount") as? Int) ?? -1
let head = ranged(pane, kAXChildrenAttribute, 0, 12)
guard !head.isEmpty else { fputs("행이 없다\n", stderr); exit(2) }
var centers: [CGPoint] = []
for (i, row) in head.enumerated() {
    let f = frame(row)
    let c = CGPoint(x: f.origin.x + f.width / 3, y: f.origin.y + f.height / 2)
    centers.append(c)
    print("row\(i) \(firstText(row) ?? "?") frame=\(Int(f.origin.x)),\(Int(f.origin.y)) \(Int(f.width))x\(Int(f.height)) center=\(Int(c.x)),\(Int(c.y))")
}
print("rowCount=\(total)")

// 안전장치: 스크래치 폴더가 아니면 클릭하지 않는다
let firstName = firstText(head[0]) ?? ""
guard firstName.hasPrefix(expectPrefix) else {
    fputs("!! 첫 행이 '\(firstName)' — '\(expectPrefix)'로 시작하지 않는다. 클릭하지 않고 중단.\n", stderr)
    exit(1)
}
if targetRows.isEmpty { exit(0) }

let source = CGEventSource(stateID: .hidSystemState)
func click(_ p: CGPoint) {
    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
        let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p, mouseButton: .left)!
        e.setIntegerValueField(.mouseEventClickState, value: 1)
        e.post(tap: .cghidEventTap)
    }
}
func selectedIndex() -> Int? {
    guard let rows = attr(pane, "AXSelectedRows") as? [AXUIElement], rows.count == 1 else { return nil }
    return attr(rows[0], "AXIndex") as? Int
}

// 워밍업 한 번(첫 reloadData·AX 캐시가 표본에 섞이지 않게) — 측정하지 않는다
if let warm = targetRows.first, warm < centers.count {
    click(centers[warm])
    Thread.sleep(forTimeInterval: 0.6)
}

var results: [Double] = []
for row in targetRows {
    guard row < centers.count else { continue }
    // 직전 선택과 다른 행이어야 변화를 감지할 수 있다
    let before = selectedIndex()
    if before == row { continue }
    let start = DispatchTime.now().uptimeNanoseconds
    click(centers[row])
    var elapsed = -1.0
    while DispatchTime.now().uptimeNanoseconds - start < 3_000_000_000 {
        if selectedIndex() == row {
            elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            break
        }
        usleep(300)
    }
    results.append(elapsed)
    print(String(format: "click row%d → %.1f ms", row, elapsed))
    Thread.sleep(forTimeInterval: 0.5)
}
let sorted = results.sorted()
if !sorted.isEmpty {
    let median = sorted.count % 2 == 1 ? sorted[sorted.count / 2]
        : (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
    print(String(format: "median=%.1f ms  min=%.1f max=%.1f  n=%d", median, sorted.first!, sorted.last!, sorted.count))
}
