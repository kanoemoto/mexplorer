# 패인 목록 NSOutlineView 재구축 — 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** SwiftUI `Table` 기반 패인 목록을 `NSOutlineView`를 직접 감싼 구조로 바꿔, 즉시 선택·인라인 이름 변경·네이티브 다중 드래그·열 조작·타입 셀렉트를 한 번에 얻는다.

**Architecture:** `PaneModel`(items/selection/sortOrder)이 진실이고, `FileListController`(NSOutlineView DataSource/Delegate)는 양방향 동기화만 한다. 열 정의와 정렬 변환은 Core의 순수 타입으로 두고 테스트한다. 마우스·키는 `NSOutlineView` 서브클래스가 직접 받아, 지난 SwiftUI 시도에서 실측된 제약(선택 지연·mouseUp 유실·클릭 소실)을 구조적으로 피한다.

**Tech Stack:** Swift 6, SwiftUI(`NSViewRepresentable`), AppKit(`NSOutlineView`, `NSSharingServicePicker`), XCTest

**Spec:** `docs/superpowers/specs/2026-09-17-file-list-outline-view-design.md`

## Global Constraints

- macOS 14+, Swift 6 strict concurrency. AppKit 델리게이트 메서드에서 isolation 오류가 나면 `QuickLookManager.swift`의 방식대로 `nonisolated func` + `MainActor.assumeIsolated { }`로 감싼다.
- 주석·문서·커밋 메시지는 한국어. 커밋 끝에 `Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>`.
- 사용자에게 보이는 문자열은 `L("key")`. 새 키는 `Sources/MExplorer/Resources/{en,ko,ja,de,es}.lproj/Localizable.strings` 다섯 파일에 모두 넣는다 (누락 검사 스크립트는 `CLAUDE.md`).
- Core(`Sources/MExplorerCore/`)는 AppKit·SwiftUI를 import하지 않는다.
- 커밋은 `git -c user.name="kyungwon_min" commit`.
- **GUI 검증 전 안전 확인:** 키·클릭을 보내기 전에 패인이 스크래치 폴더를 보고 있는지 AX로 확인한다(`scripts/gui-check/status.swift`). 홈 디렉토리에서 이름 변경을 보낸 사고가 있었다.
- `swift run`은 UserDefaults 도메인이 `MExplorer`, 번들은 `dev.jxpower.mexplorer`. GUI 검증은 항상 `scripts/make-app.sh` → `open build/MExplorer.app`으로, 인스턴스 하나만.

---

## 파일 구조

| 파일 | 책임 | 작업 |
|---|---|---|
| `Sources/MExplorerCore/PaneColumn.swift` | 열 정의(식별자·제목 키·폭·정렬 keyPath) | 1 |
| `Sources/MExplorerCore/SortBridge.swift` | `(key, ascending)` ↔ `KeyPathComparator<FileItem>` | 2 |
| `Tests/MExplorerCoreTests/PaneColumnTests.swift`, `SortBridgeTests.swift` | Core 테스트 | 1, 2 |
| `Sources/MExplorer/AppModel.swift` | `activate`, `inlineRenameRequest`, `drop(urls:destination:)` | 3 |
| `Sources/MExplorer/SettingsStore.swift`, `SettingsView.swift`, `Sheets.swift`, 지역화 5개 | `returnRenames`, `.rename` 시트 제거, 열 설정 제거 | 3, 10 |
| `Sources/MExplorer/FileList/FileNode.swift` | 행 identity | 4 |
| `Sources/MExplorer/FileList/FileOutlineView.swift` | NSOutlineView 서브클래스: 마우스·키·메뉴 훅 | 4, 5, 7 |
| `Sources/MExplorer/FileList/FileListController.swift` | DataSource/Delegate, 모델 동기화, 편집, 드래그 | 4, 6, 8, 10 |
| `Sources/MExplorer/FileList/FileNameCell.swift` | 이름 셀(아이콘·편집 필드·배지) | 4, 6, 9 |
| `Sources/MExplorer/FileList/FileListMenu.swift` | 컨텍스트 메뉴 | 7 |
| `Sources/MExplorer/FileList/FileListView.swift` | representable | 4 |
| `Sources/MExplorer/PaneView.swift` | PathBar + 배너 + FileListView | 4 |
| `scripts/gui-check/*` | 재사용 검증 도구 | 11 |
| `CHANGELOG.md`, `HANDOFF.md`, `CLAUDE.md` | 기록 | 11 |

---

### Task 1: `PaneColumn` (Core)

**Files:**
- Create: `Sources/MExplorerCore/PaneColumn.swift`
- Test: `Tests/MExplorerCoreTests/PaneColumnTests.swift`

**Interfaces:**
- Produces: `public enum PaneColumn: String, CaseIterable, Sendable { case name, size, modified, kind }` with `identifier: String`, `titleKey: String`, `defaultWidth: Double`, `minWidth: Double`, `isNumeric: Bool`, `sortKeyPath: PartialKeyPath<FileItem>`, `comparator(ascending: Bool) -> KeyPathComparator<FileItem>`, `init?(identifier: String)`, `static func matching(_ comparator: KeyPathComparator<FileItem>) -> PaneColumn?`

- [ ] **Step 1: 실패하는 테스트 작성**

`Tests/MExplorerCoreTests/PaneColumnTests.swift`:
```swift
import XCTest
@testable import MExplorerCore

final class PaneColumnTests: XCTestCase {
    private func item(_ name: String, size: Int64, modified: TimeInterval, kind: String,
                      dir: Bool = false) -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/tmp/\(name)"), name: name, isDirectory: dir,
                 size: size, modified: Date(timeIntervalSince1970: modified), created: nil,
                 kind: kind, isHidden: false, isSymlink: false)
    }

    func testIdentifiersAreUniqueAndRoundTrip() {
        let ids = PaneColumn.allCases.map(\.identifier)
        XCTAssertEqual(Set(ids).count, ids.count)
        for column in PaneColumn.allCases {
            XCTAssertEqual(PaneColumn(identifier: column.identifier), column)
        }
        XCTAssertNil(PaneColumn(identifier: "bogus"))
    }

    func testComparatorSortsByEachColumn() {
        let a = item("b.txt", size: 30, modified: 2, kind: "Text")
        let b = item("a.txt", size: 10, modified: 3, kind: "Image")
        let c = item("c.txt", size: 20, modified: 1, kind: "Audio")
        let items = [a, b, c]

        XCTAssertEqual(items.sorted(using: [PaneColumn.name.comparator(ascending: true)]).map(\.name),
                       ["a.txt", "b.txt", "c.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.size.comparator(ascending: false)]).map(\.name),
                       ["b.txt", "c.txt", "a.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.modified.comparator(ascending: true)]).map(\.name),
                       ["c.txt", "b.txt", "a.txt"])
        XCTAssertEqual(items.sorted(using: [PaneColumn.kind.comparator(ascending: true)]).map(\.name),
                       ["c.txt", "a.txt", "b.txt"])
    }

    func testNameUsesLocalizedStandardOrder() {
        let items = [item("file 10.txt", size: 0, modified: 0, kind: "T"),
                     item("file 2.txt", size: 0, modified: 0, kind: "T")]
        XCTAssertEqual(items.sorted(using: [PaneColumn.name.comparator(ascending: true)]).map(\.name),
                       ["file 2.txt", "file 10.txt"], "Finder처럼 숫자를 자연스럽게 정렬한다")
    }

    func testMatchingFindsColumnOfComparator() {
        for column in PaneColumn.allCases {
            XCTAssertEqual(PaneColumn.matching(column.comparator(ascending: false)), column)
        }
        XCTAssertNil(PaneColumn.matching(KeyPathComparator(\FileItem.isHidden)))
    }

    func testOnlySizeIsNumeric() {
        XCTAssertEqual(PaneColumn.allCases.filter(\.isNumeric), [.size])
    }
}
```

- [ ] **Step 2: 실패 확인**

Run: `swift test --filter PaneColumnTests`
Expected: 컴파일 실패 — `cannot find 'PaneColumn' in scope`

- [ ] **Step 3: 구현**

`Sources/MExplorerCore/PaneColumn.swift`:
```swift
import Foundation

/// 패인 목록의 열.
///
/// 열 식별자는 `NSTableColumn.identifier`이자 autosave 키다. 이름을 바꾸면 사용자의
/// 열 폭·순서 저장값이 초기화되므로 식별자 문자열은 고정한다.
public enum PaneColumn: String, CaseIterable, Sendable {
    case name, size, modified, kind

    public var identifier: String { rawValue }

    public init?(identifier: String) {
        self.init(rawValue: identifier)
    }

    /// `L()`에 넘길 키. 앱 계층에서 지역화한다.
    public var titleKey: String {
        switch self {
        case .name: "Name"
        case .size: "Size"
        case .modified: "Modified"
        case .kind: "Kind"
        }
    }

    public var defaultWidth: Double {
        switch self {
        case .name: 260
        case .size: 80
        case .modified: 150
        case .kind: 120
        }
    }

    public var minWidth: Double {
        switch self {
        case .name: 120
        case .size: 60
        case .modified: 100
        case .kind: 80
        }
    }

    /// 오른쪽 정렬할 열. 크기만.
    public var isNumeric: Bool { self == .size }

    public var sortKeyPath: PartialKeyPath<FileItem> {
        switch self {
        case .name: \FileItem.name
        case .size: \FileItem.sizeValue
        case .modified: \FileItem.modifiedValue
        case .kind: \FileItem.kind
        }
    }

    public func comparator(ascending: Bool) -> KeyPathComparator<FileItem> {
        let order: SortOrder = ascending ? .forward : .reverse
        switch self {
        case .name: return KeyPathComparator(\FileItem.name, comparator: .localizedStandard, order: order)
        case .size: return KeyPathComparator(\FileItem.sizeValue, order: order)
        case .modified: return KeyPathComparator(\FileItem.modifiedValue, order: order)
        case .kind: return KeyPathComparator(\FileItem.kind, order: order)
        }
    }

    public static func matching(_ comparator: KeyPathComparator<FileItem>) -> PaneColumn? {
        allCases.first { $0.sortKeyPath == comparator.keyPath }
    }
}
```

- [ ] **Step 4: 통과 확인**

Run: `swift test --filter PaneColumnTests`
Expected: `Executed 5 tests, with 0 failures`

- [ ] **Step 5: 커밋**

```bash
git add Sources/MExplorerCore/PaneColumn.swift Tests/MExplorerCoreTests/PaneColumnTests.swift
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
Core: 패인 열 정의(PaneColumn) 추가

열 식별자·제목 키·폭·정렬 기준을 한곳에 둔다. 식별자는 NSTableColumn의
autosave 키가 되므로 고정한다. 정렬은 DirectoryLister.sorted가 쓰는
KeyPathComparator를 그대로 만든다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 2: `SortBridge` (Core)

**Files:**
- Create: `Sources/MExplorerCore/SortBridge.swift`
- Test: `Tests/MExplorerCoreTests/SortBridgeTests.swift`

**Interfaces:**
- Consumes: `PaneColumn` (Task 1)
- Produces: `public enum SortBridge { static func descriptor(for: KeyPathComparator<FileItem>) -> (key: String, ascending: Bool)?; static func comparator(key: String, ascending: Bool) -> KeyPathComparator<FileItem>? }`

- [ ] **Step 1: 실패하는 테스트 작성**

`Tests/MExplorerCoreTests/SortBridgeTests.swift`:
```swift
import XCTest
@testable import MExplorerCore

final class SortBridgeTests: XCTestCase {
    func testRoundTripForEveryColumnAndDirection() {
        for column in PaneColumn.allCases {
            for ascending in [true, false] {
                let original = column.comparator(ascending: ascending)
                let descriptor = SortBridge.descriptor(for: original)
                XCTAssertEqual(descriptor?.key, column.identifier)
                XCTAssertEqual(descriptor?.ascending, ascending)
                let back = SortBridge.comparator(key: column.identifier, ascending: ascending)
                XCTAssertEqual(back, original, "\(column) \(ascending)")
            }
        }
    }

    func testUnknownKeyReturnsNil() {
        XCTAssertNil(SortBridge.comparator(key: "created", ascending: true))
    }

    func testUnrelatedComparatorReturnsNil() {
        XCTAssertNil(SortBridge.descriptor(for: KeyPathComparator(\FileItem.isHidden)))
    }
}
```

- [ ] **Step 2: 실패 확인**

Run: `swift test --filter SortBridgeTests`
Expected: 컴파일 실패 — `cannot find 'SortBridge' in scope`

- [ ] **Step 3: 구현**

`Sources/MExplorerCore/SortBridge.swift`:
```swift
import Foundation

/// 모델의 `KeyPathComparator`와 AppKit 열 헤더의 정렬 설명자를 잇는다.
///
/// AppKit 타입을 Core에 들이지 않으려고 `NSSortDescriptor` 대신 `(key, ascending)`으로
/// 주고받는다. key는 `PaneColumn.identifier`다. 왕복은 항등이어야 한다(테스트).
public enum SortBridge {
    public static func descriptor(for comparator: KeyPathComparator<FileItem>)
        -> (key: String, ascending: Bool)? {
        guard let column = PaneColumn.matching(comparator) else { return nil }
        return (column.identifier, comparator.order == .forward)
    }

    public static func comparator(key: String, ascending: Bool) -> KeyPathComparator<FileItem>? {
        PaneColumn(identifier: key)?.comparator(ascending: ascending)
    }
}
```

- [ ] **Step 4: 통과 확인**

Run: `swift test --filter SortBridgeTests`
Expected: `Executed 3 tests, with 0 failures`

- [ ] **Step 5: 커밋**

```bash
git add Sources/MExplorerCore/SortBridge.swift Tests/MExplorerCoreTests/SortBridgeTests.swift
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
Core: 정렬 변환(SortBridge) 추가

열 헤더의 정렬 설명자(key, ascending)와 모델의 KeyPathComparator를 왕복
변환한다. AppKit 타입은 Core에 들이지 않는다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 3: 모델·설정 준비

**Files:**
- Modify: `Sources/MExplorer/AppModel.swift` (`enum SheetKind`, `var sheet` 근처, `beginRename`, `drop`)
- Modify: `Sources/MExplorer/Sheets.swift` (`.rename` 분기 4곳)
- Modify: `Sources/MExplorer/SettingsStore.swift`, `Sources/MExplorer/SettingsView.swift`
- Modify: `Sources/MExplorer/Resources/{en,ko,ja,de,es}.lproj/Localizable.strings`

**Interfaces:**
- Produces: `AppModel.activate(_ side: PaneSide)`, `AppModel.inlineRenameRequest: URL?`, `AppModel.drop(urls: [URL], destination: URL) -> Bool`, `SettingsStore.returnRenames: Bool`

- [ ] **Step 1: `activate`와 `inlineRenameRequest` 추가**

`AppModel.swift`에서 `var sheet: SheetKind?` 줄 아래에:
```swift
    /// 메뉴에서 들어온 인라인 이름 변경 요청. 활성 패인의 목록이 처리한 뒤 nil로 되돌린다.
    var inlineRenameRequest: URL?
```
`func selectionChanged(in side: PaneSide)` 바로 위에:
```swift
    /// 활성 패인 전환. 값이 같으면 건드리지 않는다 — `@Observable`은 같은 값을 다시
    /// 넣어도 관찰자에게 변경을 알려 불필요한 재그리기를 만든다.
    func activate(_ side: PaneSide) {
        guard activeSide != side else { return }
        activeSide = side
    }
```

- [ ] **Step 2: `beginRename`을 요청 방식으로, `.rename` 시트 제거**

`AppModel.swift`의 `beginRename()`을 교체:
```swift
    /// 이름 변경은 시트가 아니라 목록 안에서 한다. 활성 패인의 목록이 요청을 받아 편집을 연다.
    func beginRename() {
        guard activePane.selection.count == 1,
              let target = activePane.selectedURLs.first else { return }
        inlineRenameRequest = target
    }
```
`enum SheetKind`에서 `case rename(URL)` 줄과 `case .rename: "rename"` 줄을 지운다.

`Sheets.swift`에서:
- `.onAppear` 안의 `if case .rename(let url) = kind { text = url.lastPathComponent } else if case .renameWorkspace...`를 `if case .renameWorkspace(let workspace) = kind { ... }`로 줄인다.
- `title`의 `case .rename: L("Rename")`, `placeholder`의 `case .rename: L("New name")`, `confirm()`의 `case .rename(let url): model.rename(url, to: value)` 세 줄을 지운다.
- 파일 머리 주석을 `/// 새 폴더 / 새 파일 / 경로 이동 / 작업공간 이름 입력 시트. 파일 이름 변경은 목록 안에서 한다.`로.

- [ ] **Step 3: `drop(urls:destination:)` 추가**

`AppModel.swift`의 `drop(urls:to:)`를 다음 둘로 교체:
```swift
    /// 드래그&드롭: 해당 패인의 현재 디렉토리로 복사
    func drop(urls: [URL], to side: PaneSide) -> Bool {
        let target = pane(for: side)
        guard target.virtualTitle == nil else { return false }
        return drop(urls: urls, destination: target.url)
    }

    /// 드래그&드롭: 지정한 폴더로 복사. 목록의 폴더 행 위에 놓았을 때 쓴다.
    func drop(urls: [URL], destination: URL) -> Bool {
        let sources = urls.filter {
            $0.deletingLastPathComponent().standardizedFileURL != destination.standardizedFileURL
        }
        guard !sources.isEmpty else { return false }
        if SettingsStore.shared.confirmDrops {
            pendingDrop = PendingDrop(sources: sources, destination: destination)
        } else {
            performCopy(sources: sources, to: destination)
        }
        return true
    }
```

- [ ] **Step 4: `returnOpensFiles` → `returnRenames`**

`SettingsStore.swift`:
- `var returnOpensFiles: Bool { didSet { setBool(returnOpensFiles, "returnOpensFiles") } }` →
  ```swift
    /// Finder 기본 동작: Enter는 열기가 아니라 이름 변경. 끄면 Enter가 연다.
    var returnRenames: Bool { didSet { setBool(returnRenames, "returnRenames") } }
  ```
- init의 `returnOpensFiles = b("returnOpensFiles", true)` → `returnRenames = b("returnRenames", true)`

`SettingsView.swift`: `Toggle(L("Use Return to Open Files"), isOn: $settings.returnOpensFiles)` → `Toggle(L("Use Return to Rename"), isOn: $settings.returnRenames)`

지역화 다섯 파일에서 `"Use Return to Open Files" = ...;` 줄을 아래로 교체:
```
en: "Use Return to Rename" = "Use Return to Rename";
ko: "Use Return to Rename" = "Return 키로 이름 변경";
ja: "Use Return to Rename" = "Returnキーで名前を変更";
de: "Use Return to Rename" = "Mit Eingabetaste umbenennen";
es: "Use Return to Rename" = "Usar Retorno para renombrar";
```

- [ ] **Step 5: 빌드·테스트·키 동기화 확인**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`
Run: `swift test 2>&1 | grep "Executed"` → `Executed 82 tests, with 0 failures` (74 + 8)
Run: `CLAUDE.md`의 키 동기화 스크립트 → 다섯 언어 모두 `missing [] extra []`

(빌드 오류가 `PaneView.swift`의 `returnOpensFiles`에서 나면 그 줄을 `settings.returnRenames`의 반대 의미로 임시 수정한다: `if !settings.returnRenames { open } else { sheet = .rename }` → `.rename` 시트가 없으므로 `model.beginRename()` 호출로 바꾼다. PaneView는 Task 4에서 통째로 교체된다.)

- [ ] **Step 6: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 재구축 준비: activate(), 인라인 이름 변경 요청, 폴더 대상 드롭

- AppModel.activate(_:): 값이 같으면 건너뛴다.
- 이름 변경은 시트 대신 목록 안에서 하도록 inlineRenameRequest로 요청한다.
  SheetKind.rename 제거.
- drop(urls:destination:): 목록의 폴더 행 위 드롭용.
- 설정 returnOpensFiles → returnRenames(기본 켬, Finder와 같다).

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 4: 목록 뼈대 — 행·열·선택·정렬·더블클릭

이 작업이 끝나면 앱이 `NSOutlineView`로 파일을 보여주고, 클릭 즉시 선택되고, 더블클릭으로 열리고, 헤더로 정렬된다. 키보드·이름 변경·메뉴·드래그는 뒤 작업에서 붙는다(이 작업 동안은 잠시 없다).

**Files:**
- Create: `Sources/MExplorer/FileList/FileNode.swift`
- Create: `Sources/MExplorer/FileList/FileOutlineView.swift`
- Create: `Sources/MExplorer/FileList/FileNameCell.swift`
- Create: `Sources/MExplorer/FileList/FileListController.swift`
- Create: `Sources/MExplorer/FileList/FileListView.swift`
- Modify: `Sources/MExplorer/PaneView.swift` (전면 교체)

**Interfaces:**
- Consumes: `PaneColumn`, `SortBridge`, `AppModel.activate`, `PaneModel.items/selection/sortOrder`, `PaneView.icon(for:)`
- Produces:
  - `final class FileNode { let item: FileItem }`
  - `final class FileOutlineView: NSOutlineView { var onClickFinished: ((Bool, NSEvent) -> Void)?; var onActivate: (() -> Void)?; var dragDidBegin: Bool }`
  - `final class FileNameCell: NSTableCellView { func configure(item: FileItem, settings: SettingsStore); static let reuseID }`
  - `@MainActor final class FileListController: NSObject { init(model:side:); func attach(to: FileOutlineView); func apply(items:selection:sortOrder:); var nameColumnIndex: Int }`
  - `struct FileListView: NSViewRepresentable { let side; let items; let selection; let sortOrder; let renameRequest: URL? }`

- [ ] **Step 1: `FileNode`**

`Sources/MExplorer/FileList/FileNode.swift`:
```swift
import Foundation
import MExplorerCore

/// 목록의 한 행. NSOutlineView는 행 항목의 **객체 identity**로 펼침·선택을 추적하므로
/// 값 타입인 FileItem을 그대로 줄 수 없다. 같은 URL의 노드는 재사용한다(FileListController).
final class FileNode {
    var item: FileItem
    init(item: FileItem) { self.item = item }
}
```

- [ ] **Step 2: `FileOutlineView` (클릭 완료 훅)**

`Sources/MExplorer/FileList/FileOutlineView.swift`:
```swift
import AppKit

/// 마우스·키·메뉴를 직접 받는 아웃라인 뷰.
///
/// NSTableView는 mouseDown 안에서 자체 추적 루프를 돌리고 mouseUp까지 다 처리한 뒤에야
/// 돌아온다. 그래서 `super.mouseDown`이 **돌아온 시점**이 곧 "클릭이 끝난 시점"이다.
/// 활성 패인 전환처럼 뷰를 다시 그리게 하는 일은 반드시 그 뒤에 한다 — 그 전에 하면
/// 이번 클릭이 통째로 사라진다(SwiftUI 시도에서 실측).
final class FileOutlineView: NSOutlineView {
    /// (누른 행이 이미 단독 선택이었는가, 이벤트). super.mouseDown 완료 후 호출.
    var onClickFinished: ((Bool, NSEvent) -> Void)?
    /// Tab 등으로 키보드 포커스를 받았을 때
    var onActivate: (() -> Void)?
    /// 이번 mouseDown 동안 드래그 세션이 시작됐는가. 컨트롤러가 세운다.
    var dragDidBegin = false

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onActivate?() }
        return accepted
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        let wasSoleSelection = row >= 0 && selectedRowIndexes == IndexSet(integer: row)
        dragDidBegin = false
        super.mouseDown(with: event)   // 추적 루프. mouseUp(또는 드롭)까지 여기서 끝난다.
        onClickFinished?(wasSoleSelection, event)
    }
}
```

- [ ] **Step 3: `FileNameCell` (아이콘 + 이름, 편집은 Task 6)**

`Sources/MExplorer/FileList/FileNameCell.swift`:
```swift
import AppKit
import MExplorerCore

/// 이름 열 셀: 아이콘 + 이름. 편집 가능 여부는 컨트롤러가 편집을 열 때만 켠다.
final class FileNameCell: NSTableCellView {
    static let reuseID = NSUserInterfaceItemIdentifier("FileNameCell")

    /// 비동기 썸네일이 도착했을 때 셀이 아직 같은 파일을 보여주는지 확인하는 용도(셀 재사용)
    private(set) var representedURL: URL?

    init() {
        super.init(frame: .zero)
        identifier = Self.reuseID
        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.imageScaling = .scaleProportionallyDown
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingMiddle
        label.cell?.truncatesLastVisibleLine = true
        label.isEditable = false
        label.isSelectable = false
        label.isBordered = false
        label.drawsBackground = false
        addSubview(icon)
        addSubview(label)
        imageView = icon
        textField = label
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func configure(item: FileItem, settings: SettingsStore) {
        representedURL = item.url
        textField?.stringValue = item.name
        imageView?.image = PaneView.icon(for: item.url)
        textField?.textColor = item.isHidden ? .secondaryLabelColor : .labelColor
        textField?.font = settings.showFoldersInBold && item.isDirectory
            ? .boldSystemFont(ofSize: NSFont.systemFontSize)
            : .systemFont(ofSize: NSFont.systemFontSize)
    }
}
```

- [ ] **Step 4: `FileListController` (데이터소스·델리게이트·동기화·더블클릭)**

`Sources/MExplorer/FileList/FileListController.swift`:
```swift
import AppKit
import MExplorerCore

/// NSOutlineView의 DataSource/Delegate. **자기 상태를 갖지 않고** PaneModel과 뷰를 양방향으로
/// 맞추기만 한다. 모델 → 뷰는 `apply`, 뷰 → 모델은 델리게이트 콜백.
///
/// `isSyncing`: 모델 → 뷰 동기화 중에 델리게이트가 다시 모델을 쓰면 되돌림이 생긴다.
/// 동기화 동안 켜 두고 콜백에서 확인한다.
@MainActor
final class FileListController: NSObject {
    let model: AppModel
    let side: PaneSide
    private let settings = SettingsStore.shared

    private(set) weak var outlineView: FileOutlineView?
    private var nodes: [FileNode] = []
    private var nodeByURL: [URL: FileNode] = [:]
    private var lastItems: [FileItem] = []
    private var lastSortOrder: [KeyPathComparator<FileItem>] = []
    private var isSyncing = false

    private var pane: PaneModel { model.pane(for: side) }

    init(model: AppModel, side: PaneSide) {
        self.model = model
        self.side = side
    }

    // MARK: - 구성

    var nameColumnIndex: Int {
        outlineView?.column(withIdentifier: NSUserInterfaceItemIdentifier(PaneColumn.name.identifier)) ?? 0
    }

    func attach(to view: FileOutlineView) {
        outlineView = view
        view.dataSource = self
        view.delegate = self
        view.target = self
        view.doubleAction = #selector(doubleClicked(_:))
        view.onClickFinished = { [weak self] wasSole, event in
            self?.clickFinished(wasSoleSelection: wasSole, event: event)
        }
        view.onActivate = { [weak self] in
            guard let self else { return }
            self.model.activate(self.side)
        }

        for column in PaneColumn.allCases {
            let tableColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(column.identifier))
            tableColumn.title = L(column.titleKey)
            tableColumn.width = column.defaultWidth
            tableColumn.minWidth = column.minWidth
            tableColumn.resizingMask = [.userResizingMask, .autoresizingMask]
            tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: column.identifier, ascending: true)
            if column.isNumeric { tableColumn.headerCell.alignment = .right }
            view.addTableColumn(tableColumn)
        }
        view.outlineTableColumn = view.tableColumns[nameColumnIndex]
    }

    // MARK: - 모델 → 뷰

    func apply(items: [FileItem], selection: Set<URL>, sortOrder: [KeyPathComparator<FileItem>]) {
        guard let outlineView else { return }
        isSyncing = true
        defer { isSyncing = false }

        if items != lastItems {
            rebuildNodes(items)
            lastItems = items
            outlineView.reloadData()
        }
        if sortOrder != lastSortOrder {
            lastSortOrder = sortOrder
            if let first = sortOrder.first, let d = SortBridge.descriptor(for: first) {
                outlineView.sortDescriptors = [NSSortDescriptor(key: d.key, ascending: d.ascending)]
            }
        }
        let wanted = IndexSet(selection.compactMap { url in
            nodeByURL[url].map { outlineView.row(forItem: $0) }.flatMap { $0 >= 0 ? $0 : nil }
        })
        if wanted != outlineView.selectedRowIndexes {
            outlineView.selectRowIndexes(wanted, byExtendingSelection: false)
        }
    }

    /// 같은 URL의 노드는 재사용한다. 나중에 펼침 상태를 잃지 않기 위해서다.
    private func rebuildNodes(_ items: [FileItem]) {
        var next: [URL: FileNode] = [:]
        nodes = items.map { item in
            let node = nodeByURL[item.url] ?? FileNode(item: item)
            node.item = item
            next[item.url] = node
            return node
        }
        nodeByURL = next
    }

    private func node(at row: Int) -> FileNode? {
        outlineView?.item(atRow: row) as? FileNode
    }

    private func selectedURLs() -> Set<URL> {
        guard let outlineView else { return [] }
        return Set(outlineView.selectedRowIndexes.compactMap { node(at: $0)?.item.url })
    }

    // MARK: - 클릭

    /// super.mouseDown이 끝난 뒤. 이제 뷰를 다시 그려도 클릭을 잃지 않는다.
    private func clickFinished(wasSoleSelection: Bool, event: NSEvent) {
        model.activate(side)
    }

    @objc private func doubleClicked(_ sender: Any?) {
        guard let outlineView, outlineView.clickedRow >= 0 else { return }
        let urls = selectedURLs()
        guard !urls.isEmpty else { return }
        model.open(urls: urls, in: side)
    }
}

// MARK: - NSOutlineViewDataSource

extension FileListController: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        item == nil ? nodes.count : 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        nodes[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        false   // 폴더 펼침은 다음 스펙
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard !isSyncing, let d = outlineView.sortDescriptors.first, let key = d.key,
              let comparator = SortBridge.comparator(key: key, ascending: d.ascending) else { return }
        lastSortOrder = [comparator]
        pane.sortOrder = [comparator]
    }
}

// MARK: - NSOutlineViewDelegate

extension FileListController: NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode, let tableColumn,
              let column = PaneColumn(identifier: tableColumn.identifier.rawValue) else { return nil }

        if column == .name {
            let cell = (outlineView.makeView(withIdentifier: FileNameCell.reuseID, owner: nil) as? FileNameCell)
                ?? FileNameCell()
            cell.configure(item: node.item, settings: settings)
            return cell
        }

        let id = NSUserInterfaceItemIdentifier("TextCell." + column.identifier)
        let cell = (outlineView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView) ?? {
            let cell = NSTableCellView()
            cell.identifier = id
            let label = NSTextField(labelWithString: "")
            label.translatesAutoresizingMaskIntoConstraints = false
            label.lineBreakMode = .byTruncatingTail
            label.textColor = .secondaryLabelColor
            label.alignment = column.isNumeric ? .right : .left
            cell.addSubview(label)
            cell.textField = label
            NSLayoutConstraint.activate([
                label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
                label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
                label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
            return cell
        }()
        cell.textField?.stringValue = text(for: column, item: node.item)
        return cell
    }

    private func text(for column: PaneColumn, item: FileItem) -> String {
        switch column {
        case .name: item.name
        case .size: item.sizeText
        case .modified: settings.dateText(for: item.modified)
        case .kind: item.kind
        }
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncing else { return }
        let urls = selectedURLs()
        if pane.selection != urls { pane.selection = urls }
        model.activate(side)
        model.selectionChanged(in: side)
    }
}
```

- [ ] **Step 5: `FileListView` (representable)**

`Sources/MExplorer/FileList/FileListView.swift`:
```swift
import SwiftUI
import AppKit
import MExplorerCore

/// 패인 목록. NSOutlineView를 감싼다. 모델의 items/selection/sortOrder를 프로퍼티로 받아
/// 바뀔 때마다 `updateNSView`가 컨트롤러에 넘긴다.
struct FileListView: NSViewRepresentable {
    @Environment(AppModel.self) private var model
    let side: PaneSide
    let items: [FileItem]
    let selection: Set<URL>
    let sortOrder: [KeyPathComparator<FileItem>]
    let renameRequest: URL?

    func makeCoordinator() -> FileListController {
        FileListController(model: model, side: side)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = FileOutlineView()
        outline.rowSizeStyle = .custom
        outline.rowHeight = 20
        outline.style = .plain
        outline.usesAlternatingRowBackgrounds = true
        outline.allowsMultipleSelection = true
        outline.allowsEmptySelection = true
        outline.allowsColumnReordering = true
        outline.allowsColumnResizing = true
        outline.allowsTypeSelect = true
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.indentationPerLevel = 0
        outline.autosaveName = "pane.columns"       // 두 패인이 같은 열 구성을 쓴다
        outline.autosaveTableColumns = true
        context.coordinator.attach(to: outline)

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.apply(items: items, selection: selection, sortOrder: sortOrder)
    }
}
```

- [ ] **Step 6: `PaneView` 교체**

`Sources/MExplorer/PaneView.swift` 전체를 다음으로 바꾼다. (컨텍스트 메뉴 본문은 Task 7에서 `FileListMenu`로 옮긴다 — 지금 지우는 `contextMenu(for:)` 코드는 `git show ff3ac44:Sources/MExplorer/PaneView.swift`에서 다시 볼 수 있다.)
```swift
import SwiftUI
import AppKit
import MExplorerCore

struct PaneView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    let side: PaneSide

    private var pane: PaneModel { model.pane(for: side) }
    private var isActive: Bool { model.activeSide == side }

    var body: some View {
        VStack(spacing: 0) {
            PathBar(side: side)
            Divider()

            if let errorText = pane.errorText {
                banner(errorText, color: .orange)
            }

            FileListView(side: side,
                         items: pane.items,
                         selection: pane.selection,
                         sortOrder: pane.sortOrder,
                         renameRequest: model.inlineRenameRequest)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .opacity(settings.dimInactivePanels && !isActive ? 0.6 : 1)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(isActive ? Color.accentColor : .clear)
                .frame(height: 2)
        }
    }

    private func banner(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(6)
            .background(color.opacity(0.15))
    }

    private static let iconCache = NSCache<NSURL, NSImage>()

    /// 파일 아이콘(16pt). 설정 화면의 외부 앱 표시도 이걸 쓴다.
    static func icon(for url: URL) -> NSImage {
        if let cached = iconCache.object(forKey: url as NSURL) { return cached }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icon.size = NSSize(width: 16, height: 16)
        iconCache.setObject(icon, forKey: url as NSURL)
        return icon
    }
}
```

- [ ] **Step 7: 빌드**

Run: `swift build 2>&1 | grep -E "error|warning|Build complete"`
Expected: `Build complete!`. isolation 오류가 나면 Global Constraints의 방식으로 해당 메서드만 `nonisolated` + `MainActor.assumeIsolated`.

- [ ] **Step 8: GUI 확인 (기본 동작)**

```bash
SP=$(mktemp -d)/list; mkdir -p "$SP/SUB"; for n in aaa bbb ccc; do echo $n > "$SP/$n.txt"; done
for i in 1 2 3 4 5; do echo x > "$SP/SUB/s$i.txt"; done
D=dev.jxpower.mexplorer
defaults write $D restoreLastSession -bool true
defaults write $D session.left "$SP"; defaults write $D session.right "$SP"
pkill -x MExplorer; bash scripts/make-app.sh && open build/MExplorer.app; sleep 4
osascript -e 'tell application "System Events" to set frontmost of process "MExplorer" to true'
```
확인: 창에 `SUB, aaa.txt, bbb.txt, ccc.txt`가 4열로 보인다. 행을 누르면 **누르는 즉시** 파란 강조. `SUB` 더블클릭 → `s1..s5`. `Size` 헤더 클릭 → 정렬 표시 화살표와 순서 변경. 열 경계 드래그로 폭 변경, 헤더 드래그로 순서 변경, 재실행 후 유지.
(Task 11의 `scripts/gui-check/`가 있으면 `verify-list.sh basic`으로 대신한다.)

끝나면 `defaults delete $D session.left; defaults delete $D session.right; defaults delete $D restoreLastSession`.

- [ ] **Step 9: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
패인 목록을 NSOutlineView로 재구축: 행·열·선택·정렬·더블클릭

SwiftUI Table을 걷어내고 NSOutlineView를 직접 감싼다. PaneModel이 진실이고
FileListController는 양방향 동기화만 한다(isSyncing으로 되돌림 방지).
mouseDown은 super가 돌아온 뒤에야 활성 패인을 바꾼다 — 그 전에 바꾸면 클릭이
사라진다(SwiftUI 시도에서 실측). 열 폭·순서는 autosave로 저장한다.
키보드·이름 변경·메뉴·드래그는 다음 커밋들에서 붙인다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 5: 키보드

**Files:**
- Modify: `Sources/MExplorer/FileList/FileOutlineView.swift`
- Modify: `Sources/MExplorer/FileList/FileListController.swift`

**Interfaces:**
- Produces: `FileOutlineView.onKey: ((NSEvent) -> Bool)?` (true = 처리함), `FileListController.beginEditing(url:)`는 Task 6 — 여기서는 Return이 `pendingReturnRename` 훅을 부르도록 자리만 만든다.

- [ ] **Step 1: `keyDown` 오버라이드**

`FileOutlineView.swift`의 `dragDidBegin` 아래에:
```swift
    /// 키 처리. true를 돌려주면 여기서 끝, 아니면 NSOutlineView 기본(↑↓·타입 셀렉트 등).
    var onKey: ((NSEvent) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if onKey?(event) == true { return }
        super.keyDown(with: event)
    }
```

- [ ] **Step 2: 컨트롤러에서 키 배선**

`FileListController.attach(to:)`의 `view.onActivate = ...` 아래에:
```swift
        view.onKey = { [weak self] event in
            self?.handleKey(event) ?? false
        }
```
`// MARK: - 클릭` 섹션 앞에 새 섹션:
```swift
    // MARK: - 키보드

    private enum Key: UInt16 {
        case `return` = 36, enter = 76, space = 49, delete = 51, forwardDelete = 117
        case left = 123, right = 124
    }

    /// Return/Space/Delete/←→만 여기서. 나머지(↑↓, Home/End, 타입 셀렉트)는 AppKit이 한다.
    private func handleKey(_ event: NSEvent) -> Bool {
        guard let key = Key(rawValue: event.keyCode),
              event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
        let selection = pane.selection
        switch key {
        case .return, .enter:
            if settings.returnRenames {
                guard selection.count == 1, let url = selection.first else { return false }
                beginEditing(url: url)
                return true
            }
            guard !selection.isEmpty else { return false }
            model.open(urls: selection, in: side)
            return true
        case .space:
            guard settings.spaceQuickLook, !selection.isEmpty else { return false }
            model.toggleQuickLook(in: side)
            return true
        case .delete, .forwardDelete:
            guard settings.deleteToTrash, !selection.isEmpty else { return false }
            model.activate(side)
            model.trashSelection()
            return true
        case .left:
            guard settings.arrowKeyNavigation else { return false }
            model.activate(side)
            pane.goBack()
            return true
        case .right:
            guard settings.arrowKeyNavigation, !selection.isEmpty else { return false }
            model.open(urls: selection, in: side)
            return true
        }
    }

    /// Task 6에서 실제 편집으로 채운다.
    func beginEditing(url: URL) {}
```

- [ ] **Step 3: 빌드·GUI 확인**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`

Task 4 Step 8의 스크래치로 앱을 띄우고: ↓로 선택 이동, `SUB`에서 Space → 훑어보기 창, Space 다시 → 닫힘. Enter(설정 기본 = 이름 변경)는 아직 아무 일도 안 한다(Task 6). 설정 > Control에서 "Return 키로 이름 변경"을 끄고 Enter → 폴더 진입. `aaa` 타이핑 → 타입 셀렉트로 `aaa.txt` 선택.

- [ ] **Step 4: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 키보드: Return/Space/Delete/←→ 를 아웃라인 뷰가 직접 받는다

↑↓·Home/End·타입 셀렉트는 NSOutlineView 기본 동작에 맡긴다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 6: 인라인 이름 변경

**Files:**
- Modify: `Sources/MExplorer/FileList/FileNameCell.swift`
- Modify: `Sources/MExplorer/FileList/FileListController.swift`
- Modify: `Sources/MExplorer/FileList/FileListView.swift`

**Interfaces:**
- Consumes: `AppModel.inlineRenameRequest`, `AppModel.rename(_:to:)`
- Produces: `FileListController.beginEditing(url:)` 구현, `FileListController: NSTextFieldDelegate`, `FileListView.updateNSView`가 `renameRequest`를 컨트롤러에 넘김

- [ ] **Step 1: 셀에 편집 켜기/끄기**

`FileNameCell.swift`의 `configure` 아래에:
```swift
    /// 편집 가능 여부. 평소엔 꺼 둔다 — 켜 두면 선택된 행의 글자를 누르기만 해도 편집이
    /// 시작돼 더블클릭·드래그와 부딪힌다. 컨트롤러가 편집을 열 때만 켠다.
    func setEditing(_ editing: Bool, delegate: NSTextFieldDelegate?) {
        textField?.isEditable = editing
        textField?.isSelectable = editing
        textField?.delegate = editing ? delegate : nil
    }
```

- [ ] **Step 2: 컨트롤러 편집 흐름**

`FileListController`에 프로퍼티 추가(`isSyncing` 아래):
```swift
    /// 선택된 행 재클릭으로 예약된 편집. 더블클릭·드래그·다음 클릭이 취소한다.
    private var pendingEdit: Task<Void, Never>?
    /// Escape로 취소하는 중. abortEditing이 종료 알림을 보내더라도 확정하지 않게.
    private var isCancellingEdit = false
```

`beginEditing(url:)`의 빈 구현을 교체하고 그 아래에 편집 종료 처리를 붙인다:
```swift
    // MARK: - 이름 변경

    func beginEditing(url: URL) {
        pendingEdit?.cancel()
        guard let outlineView, let node = nodeByURL[url] else { return }
        let row = outlineView.row(forItem: node)
        guard row >= 0,
              let cell = outlineView.view(atColumn: nameColumnIndex, row: row, makeIfNecessary: true) as? FileNameCell
        else { return }
        outlineView.scrollRowToVisible(row)
        cell.setEditing(true, delegate: self)
        outlineView.editColumn(nameColumnIndex, row: row, with: nil, select: true)
        // Finder처럼 확장자를 뺀 이름만 선택한다. 폴더는 전체.
        if !node.item.isDirectory, let editor = outlineView.currentEditor() {
            let base = (node.item.name as NSString).deletingPathExtension
            if !base.isEmpty, base != node.item.name {
                editor.selectedRange = NSRange(location: 0, length: (base as NSString).length)
            }
        }
    }

    /// 편집이 끝난 뒤 목록이 다시 키보드를 받는다. 빼먹으면 first responder가 창으로
    /// 떨어져 방향키·Return이 죽는다.
    private func finishEditing(cell: FileNameCell) {
        cell.setEditing(false, delegate: nil)
        if let outlineView { outlineView.window?.makeFirstResponder(outlineView) }
    }

    private func cellAndNode(for field: NSTextField) -> (FileNameCell, FileNode)? {
        guard let outlineView, let cell = field.superview as? FileNameCell else { return nil }
        let row = outlineView.row(for: cell)
        guard row >= 0, let node = node(at: row) else { return nil }
        return (cell, node)
    }
```

파일 끝에 델리게이트 확장:
```swift
// MARK: - NSTextFieldDelegate (이름 편집)

extension FileListController: NSTextFieldDelegate {
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.cancelOperation(_:)),
              let field = control as? NSTextField, let (cell, node) = cellAndNode(for: field) else { return false }
        isCancellingEdit = true
        control.abortEditing()
        isCancellingEdit = false
        field.stringValue = node.item.name
        finishEditing(cell: cell)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard !isCancellingEdit,
              let field = notification.object as? NSTextField,
              let (cell, node) = cellAndNode(for: field) else { return }
        let newName = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = node.item.url
        finishEditing(cell: cell)
        guard !newName.isEmpty, newName != url.lastPathComponent else {
            field.stringValue = url.lastPathComponent
            return
        }
        model.rename(url, to: newName)
        // 바뀐 이름으로 선택을 잇는다. 새로고침은 selection을 건드리지 않아 예전 URL이
        // 남으면 선택이 통째로 사라진다.
        pane.selection = [url.deletingLastPathComponent().appendingPathComponent(newName)]
    }
}
```

- [ ] **Step 3: 재클릭 → 편집 예약**

`clickFinished(wasSoleSelection:event:)`를 교체:
```swift
    /// super.mouseDown이 끝난 뒤. 이제 뷰를 다시 그려도 클릭을 잃지 않는다.
    ///
    /// Finder처럼 이미 선택된 항목을 한 번 더 누르면 이름 변경으로 들어간다.
    /// 더블클릭과 구분하려고 잠깐 기다린다 — 두 번째 mouseDown과 doubleAction이 취소한다.
    private func clickFinished(wasSoleSelection: Bool, event: NSEvent) {
        model.activate(side)
        pendingEdit?.cancel()
        guard wasSoleSelection, event.clickCount == 1,
              event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty,
              outlineView?.dragDidBegin == false,
              let url = pane.selection.first, pane.selection.count == 1 else { return }
        pendingEdit = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self, self.pane.selection == [url] else { return }
            self.beginEditing(url: url)
        }
    }
```
`doubleClicked(_:)` 첫 줄에 `pendingEdit?.cancel()` 추가.

- [ ] **Step 4: 메뉴 요청 처리**

`FileListView.updateNSView`:
```swift
    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.apply(items: items, selection: selection, sortOrder: sortOrder)
        context.coordinator.handleRenameRequest(renameRequest)
    }
```
`FileListController`의 `apply` 아래에:
```swift
    /// 메뉴의 "이름 변경…". 활성 패인만 받는다. 뷰 갱신 중 모델을 고치면 SwiftUI가
    /// 경고하므로 다음 턴으로 미룬다.
    func handleRenameRequest(_ url: URL?) {
        guard let url, model.activeSide == side, nodeByURL[url] != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.inlineRenameRequest == url else { return }
            self.model.inlineRenameRequest = nil
            self.beginEditing(url: url)
        }
    }
```

- [ ] **Step 5: 빌드·GUI 확인**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`

스크래치에서: `aaa.txt` 선택 → Enter → 필드가 열리고 `aaa`만 선택돼 있다 → `zzz` 입력 → Return → 파일이 `zzz.txt`, 선택 유지, ↓가 바로 먹는다. Enter → `GHOST` 입력 → Escape → 이름 그대로. `bbb.txt` 클릭 → 0.5초 뒤 다시 클릭 → 편집 열림. `ccc.txt` 클릭 후 곧바로 `bbb.txt` 클릭 → 편집 안 열림. 메뉴 파일 > 이름 변경… → 편집 열림. `ls`로 파일명 확인.

- [ ] **Step 6: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 안에서 이름 변경 (Finder와 같은 사양)

Enter, 선택된 항목 재클릭, 메뉴 "이름 변경…"으로 셀 편집을 연다. 확장자를 뺀
부분만 선택. Return 확정·Escape 취소·포커스 상실 확정. 끝나면 목록이 다시
first responder가 되고 바뀐 이름으로 선택을 잇는다. 재클릭 판정은 서브클래스가
mouseUp까지 직접 받으므로 이벤트 모니터가 필요 없다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 7: 컨텍스트 메뉴

**Files:**
- Create: `Sources/MExplorer/FileList/FileListMenu.swift`
- Modify: `Sources/MExplorer/FileList/FileOutlineView.swift`
- Modify: `Sources/MExplorer/FileList/FileListController.swift`

**Interfaces:**
- Consumes: `AppModel` 동작들(`open(urls:in:)`, `applications(toOpen:)`, `open(urls:with:)`, `trashSelection`, `sheet = .info`, `beginBatchRename`, `compress/duplicate/makeAlias/quickLook(urls:)`, `copyToPasteboard/copyPathToPasteboard(urls:)`, `copySelectionToOtherPane/moveSelectionToOtherPane`, `tags`, `hasTag/toggleTag(_:urls:)`, `openInTerminal/openInTextEditor`, `addFavorite`, `pasteIntoActivePane`, `canPaste`), `SettingsStore.isContextItemVisible`
- Produces: `enum FileListMenu { static func make(urls: [URL], row rect: NSRect, in view: NSView, model:, side:, settings:) -> NSMenu }`, `FileOutlineView.contextMenuProvider: ((Int) -> NSMenu?)?`

- [ ] **Step 1: 클로저 메뉴 항목과 메뉴 생성**

`Sources/MExplorer/FileList/FileListMenu.swift`:
```swift
import AppKit
import MExplorerCore

/// 클로저를 실행하는 메뉴 항목. NSMenuItem은 target/action이 필요해서 감싼다.
final class ActionMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, systemImage: String? = nil, image: NSImage? = nil,
         state: NSControl.StateValue = .off, enabled: Bool = true, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        self.state = state
        isEnabled = enabled
        if let image {
            self.image = image
        } else if let systemImage {
            self.image = NSImage(systemSymbolName: systemImage, accessibilityDescription: nil)
        }
    }

    required init(coder: NSCoder) { fatalError("코드로만 만든다") }

    @objc private func fire() { handler() }
}

/// Finder식 컨텍스트 메뉴. 항목 구성은 예전 SwiftUI `contextMenu(for:)`와 1:1이다.
@MainActor
enum FileListMenu {
    static func make(urls: [URL], rowRect: NSRect, in view: NSView,
                     model: AppModel, side: PaneSide, settings: SettingsStore) -> NSMenu {
        let menu = NSMenu()
        if urls.isEmpty {
            addEmptyAreaItems(to: menu, model: model, side: side)
        } else {
            addItemActions(to: menu, urls: urls, rowRect: rowRect, in: view,
                           model: model, side: side, settings: settings)
        }
        return menu
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
    }

    private static func selectAndRun(_ model: AppModel, _ side: PaneSide, _ urls: [URL],
                                     _ action: @escaping () -> Void) -> () -> Void {
        {
            model.activate(side)
            model.pane(for: side).selection = Set(urls)
            action()
        }
    }

    private static func addItemActions(to menu: NSMenu, urls: [URL], rowRect: NSRect, in view: NSView,
                                       model: AppModel, side: PaneSide, settings: SettingsStore) {
        let urlSet = Set(urls)
        let single = urls.count == 1 ? urls[0] : nil

        menu.addItem(ActionMenuItem(L("Open"), systemImage: "arrow.up.forward.app") {
            model.open(urls: urlSet, in: side)
        })
        if let single {
            let openWith = NSMenu()
            for app in model.applications(toOpen: single) {
                let icon = NSWorkspace.shared.icon(forFile: app.path)
                icon.size = NSSize(width: 16, height: 16)
                openWith.addItem(ActionMenuItem(FileManager.default.displayName(atPath: app.path), image: icon) {
                    model.open(urls: urls, with: app)
                })
            }
            let item = NSMenuItem(title: L("Open With"), action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "app.badge.checkmark", accessibilityDescription: nil)
            item.submenu = openWith
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Move to Trash"), systemImage: "trash",
                                    handler: selectAndRun(model, side, urls) { model.trashSelection() }))
        menu.addItem(.separator())
        if let single {
            menu.addItem(ActionMenuItem(L("Get Info"), systemImage: "info.circle") { model.sheet = .info(single) })
            menu.addItem(ActionMenuItem(L("Rename"), systemImage: "pencil",
                                        handler: selectAndRun(model, side, urls) { model.beginRename() }))
        } else {
            menu.addItem(ActionMenuItem(L("Batch Rename…"), systemImage: "pencil.and.list.clipboard",
                                        handler: selectAndRun(model, side, urls) { model.beginBatchRename() }))
        }
        if settings.isContextItemVisible(.compress) {
            menu.addItem(ActionMenuItem(L("Compress"), systemImage: "archivebox") { model.compress(urls: urls) })
        }
        if settings.isContextItemVisible(.duplicate) {
            menu.addItem(ActionMenuItem(L("Duplicate"), systemImage: "plus.square.on.square") { model.duplicate(urls: urls) })
        }
        if settings.isContextItemVisible(.makeAlias) {
            menu.addItem(ActionMenuItem(L("Make Alias"), systemImage: "link") { model.makeAlias(urls: urls) })
        }
        if settings.isContextItemVisible(.quickLook) {
            menu.addItem(ActionMenuItem(L("Quick Look"), systemImage: "eye") { model.quickLook(urls: urls) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Copy"), systemImage: "doc.on.doc") { model.copyToPasteboard(urls: urls) })
        if settings.isContextItemVisible(.copyPath) {
            menu.addItem(ActionMenuItem(L("Copy Path"), systemImage: "doc.on.clipboard") { model.copyPathToPasteboard(urls: urls) })
        }
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Copy to Other Pane"), systemImage: "rectangle.on.rectangle",
                                    handler: selectAndRun(model, side, urls) { model.copySelectionToOtherPane() }))
        menu.addItem(ActionMenuItem(L("Move to Other Pane"), systemImage: "arrow.right.doc.on.clipboard",
                                    handler: selectAndRun(model, side, urls) { model.moveSelectionToOtherPane() }))
        menu.addItem(.separator())
        if settings.isContextItemVisible(.tags) {
            let tags = NSMenu()
            for tag in model.tags {
                tags.addItem(ActionMenuItem(tag.name, state: model.hasTag(tag, urls: urlSet) ? .on : .off) {
                    model.toggleTag(tag, urls: urlSet)
                })
            }
            let item = NSMenuItem(title: L("Tags"), action: nil, keyEquivalent: "")
            item.image = NSImage(systemSymbolName: "tag", accessibilityDescription: nil)
            item.submenu = tags
            menu.addItem(item)
            menu.addItem(.separator())
        }
        if let single {
            if settings.isContextItemVisible(.share) {
                menu.addItem(ActionMenuItem(L("Share"), systemImage: "square.and.arrow.up") {
                    NSSharingServicePicker(items: [single]).show(relativeTo: rowRect, of: view, preferredEdge: .minY)
                })
            }
            if settings.isContextItemVisible(.openInTerminal) {
                menu.addItem(ActionMenuItem(L("Open in Terminal"), systemImage: "terminal") { model.openInTerminal(single) })
            }
            if settings.isContextItemVisible(.openInTextEditor), !isDirectory(single) {
                menu.addItem(ActionMenuItem(L("Open in Text Editor"), systemImage: "text.cursor") { model.openInTextEditor(single) })
            }
            if settings.isContextItemVisible(.revealInFinder) {
                menu.addItem(ActionMenuItem(L("Reveal in Finder"), systemImage: "magnifyingglass") {
                    NSWorkspace.shared.activateFileViewerSelecting([single])
                })
            }
            if isDirectory(single) {
                menu.addItem(ActionMenuItem(L("Add to Favorites"), systemImage: "star") { model.addFavorite(single) })
            }
        }
    }

    private static func addEmptyAreaItems(to menu: NSMenu, model: AppModel, side: PaneSide) {
        let pane = model.pane(for: side)
        menu.addItem(ActionMenuItem(L("New Folder…"), systemImage: "folder.badge.plus") { model.sheet = .newFolder })
        menu.addItem(ActionMenuItem(L("New File…"), systemImage: "doc.badge.plus") { model.sheet = .newFile })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Paste"), systemImage: "doc.on.clipboard", enabled: model.canPaste) {
            model.activate(side)
            model.pasteIntoActivePane()
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem(L("Open in Terminal"), systemImage: "terminal") { model.openInTerminal(pane.url) })
        menu.addItem(ActionMenuItem(L("Get Info"), systemImage: "info.circle") { model.sheet = .info(pane.url) })
        menu.addItem(ActionMenuItem(L("Add to Favorites"), systemImage: "star") { model.addFavorite(pane.url) })
    }
}
```

- [ ] **Step 2: 우클릭 훅**

`FileOutlineView.swift`에 추가:
```swift
    /// (우클릭한 행, -1이면 빈 곳) → 메뉴
    var contextMenuProvider: ((Int) -> NSMenu?)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        // Finder처럼: 선택에 없는 행을 우클릭하면 그 행만 선택, 빈 곳은 선택 해제
        if row >= 0 {
            if !selectedRowIndexes.contains(row) {
                selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            }
        } else {
            deselectAll(nil)
        }
        return contextMenuProvider?(row)
    }
```

- [ ] **Step 3: 컨트롤러 배선**

`attach(to:)`의 `view.onKey = ...` 아래에:
```swift
        view.contextMenuProvider = { [weak self] row in
            guard let self, let outlineView = self.outlineView else { return nil }
            let urls = row >= 0 ? Array(self.selectedURLs()) : []
            let rect = row >= 0 ? outlineView.rect(ofRow: row) : outlineView.bounds
            self.model.activate(self.side)
            return FileListMenu.make(urls: urls, rowRect: rect, in: outlineView,
                                     model: self.model, side: self.side, settings: self.settings)
        }
```

- [ ] **Step 4: 빌드·GUI 확인**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`

앱에서: 파일 우클릭 → 메뉴 전 항목이 아이콘과 함께 보인다. Open With에 앱 아이콘. 태그 서브메뉴 토글 → 체크 표시가 바뀌고 Finder에서도 태그가 보인다. 공유 → 공유 시트. 빈 곳 우클릭 → 새 폴더/붙여넣기 메뉴. 선택에 없는 행 우클릭 → 그 행만 선택된다.

- [ ] **Step 5: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 컨텍스트 메뉴를 NSMenu로 (항목은 예전과 1:1)

공유는 NSSharingServicePicker, 태그는 state 토글, Open With는 앱 아이콘.
선택에 없는 행을 우클릭하면 그 행만 선택한다(Finder).

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 8: 드래그 & 드롭

**Files:**
- Modify: `Sources/MExplorer/FileList/FileListController.swift`
- Modify: `Sources/MExplorer/FileList/FileListView.swift`

**Interfaces:**
- Consumes: `AppModel.drop(urls:destination:)`, `AppModel.drop(urls:to:)`
- Produces: DataSource 드래그 메서드 5개

- [ ] **Step 1: 드래그 타입 등록**

`FileListView.makeNSView`의 `context.coordinator.attach(to: outline)` 앞에:
```swift
        outline.registerForDraggedTypes([.fileURL])
        outline.setDraggingSourceOperationMask(.copy, forLocal: true)
        outline.setDraggingSourceOperationMask(.copy, forLocal: false)
```

- [ ] **Step 2: 데이터소스 드래그 메서드**

`extension FileListController: NSOutlineViewDataSource` 안에 추가:
```swift
    // 드래그 소스 — 선택 전체가 항목마다 한 번씩 불려 네이티브로 함께 실린다. Finder로도 간다.
    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        (item as? FileNode)?.item.url as NSURL?
    }

    func outlineView(_ outlineView: NSOutlineView, draggingSession session: NSDraggingSession,
                     willBeginAt screenPoint: NSPoint, forItems draggedItems: [Any]) {
        (outlineView as? FileOutlineView)?.dragDidBegin = true
        pendingEdit?.cancel()
    }

    // 드롭 대상 — 폴더 행 위면 그 폴더로, 그 외는 현재 디렉토리로 재조준
    func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo,
                     proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        guard !droppedURLs(info).isEmpty else { return [] }
        if let node = item as? FileNode, node.item.isDirectory, index == NSOutlineViewDropOnItemIndex {
            return .copy
        }
        // 같은 목록에서 끌어 자기 디렉토리에 놓는 건 의미 없다
        if let source = info.draggingSource as? NSOutlineView, source === outlineView { return [] }
        outlineView.setDropItem(nil, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return .copy
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo,
                     item: Any?, childIndex index: Int) -> Bool {
        let urls = droppedURLs(info)
        guard !urls.isEmpty else { return false }
        if let node = item as? FileNode, node.item.isDirectory {
            return model.drop(urls: urls, destination: node.item.url)
        }
        return model.drop(urls: urls, to: side)
    }

    private func droppedURLs(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                             options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
```

- [ ] **Step 3: 빌드·GUI 확인 (사용자 손으로)**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`

합성 드래그는 앱에 닿지 않는다. 직접: 왼쪽에서 두 개 선택 → 오른쪽 패인 빈 곳으로 끌기 → 둘 다 복사. 하나를 오른쪽의 폴더 행 위로 끌기 → 그 폴더 안으로. 두 개를 Finder 창으로 끌기 → 둘 다. Finder에서 파일을 패인으로 끌기 → 복사. 같은 패인 빈 곳에 놓기 → 금지 커서. 드래그 뒤 이름 변경 편집이 열리지 않는다.

- [ ] **Step 4: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 드래그&드롭: 선택 전체가 네이티브로 실리고 폴더 행 위 드롭을 받는다

pasteboardWriterForItem이 항목마다 불려 다중 드래그가 그냥 된다(Finder로도).
드롭은 폴더 행 위면 그 폴더, 아니면 현재 디렉토리로 재조준. 드래그가 시작되면
재클릭 편집 예약을 취소한다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 9: 썸네일·얼라이어스 배지

**Files:**
- Modify: `Sources/MExplorer/FileList/FileNameCell.swift`

**Interfaces:**
- Consumes: `ThumbnailCache.shared.cached(_:)`, `.thumbnail(for:points:)`, `SettingsStore.useThumbnails`, `.showAliasBadges`

- [ ] **Step 1: 배지 뷰와 비동기 썸네일**

`FileNameCell`에 프로퍼티 추가:
```swift
    private let badge = NSImageView()
```
`init()`의 `addSubview(label)` 아래에:
```swift
        badge.translatesAutoresizingMaskIntoConstraints = false
        badge.image = NSImage(systemSymbolName: "arrow.up.forward.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 8, weight: .bold))
        badge.contentTintColor = .white
        badge.isHidden = true
        addSubview(badge)
```
제약 배열에 추가:
```swift
            badge.leadingAnchor.constraint(equalTo: icon.leadingAnchor, constant: -2),
            badge.bottomAnchor.constraint(equalTo: icon.bottomAnchor, constant: 2),
            badge.widthAnchor.constraint(equalToConstant: 10),
            badge.heightAnchor.constraint(equalToConstant: 10),
```
`configure(item:settings:)` 끝에:
```swift
        badge.isHidden = !(settings.showAliasBadges && (item.isAlias || item.isSymlink))
        loadThumbnail(for: item, enabled: settings.useThumbnails)
```
그 아래 메서드:
```swift
    /// 셀은 재사용되므로, 결과가 도착했을 때 아직 같은 파일을 보여줄 때만 적용한다.
    private func loadThumbnail(for item: FileItem, enabled: Bool) {
        guard enabled, !item.isDirectory else { return }
        let url = item.url
        if let cached = ThumbnailCache.shared.cached(url) {
            imageView?.image = cached
            return
        }
        Task { [weak self] in
            guard let image = await ThumbnailCache.shared.thumbnail(for: url, points: 16) else { return }
            await MainActor.run {
                guard let self, self.representedURL == url else { return }
                self.imageView?.image = image
            }
        }
    }
```

- [ ] **Step 2: 빌드·확인**

Run: `swift build 2>&1 | grep -E "error|Build complete"` → `Build complete!`
이미지가 있는 폴더(예: `/System/Library/Desktop Pictures`)를 열면 아이콘 자리에 썸네일이 뜬다. 스크롤을 빠르게 해도 엉뚱한 행에 썸네일이 붙지 않는다. 얼라이어스를 하나 만들어(`ln -s`) 화살표 배지 확인. 설정에서 "썸네일 사용" 끄면 일반 아이콘.

- [ ] **Step 3: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
목록 이름 셀: 비동기 썸네일과 얼라이어스 배지

셀 재사용 경합은 representedURL로 막는다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 10: 열 표시 토글 + 예전 열 설정 제거

**Files:**
- Modify: `Sources/MExplorer/FileList/FileListController.swift`
- Modify: `Sources/MExplorer/SettingsStore.swift`

**Interfaces:**
- Produces: 헤더 우클릭 메뉴(이름 제외 열 표시/숨김), `SettingsStore.columnCustomization` 삭제

- [ ] **Step 1: 헤더 메뉴**

`attach(to:)` 끝(`view.outlineTableColumn = ...` 아래)에:
```swift
        let headerMenu = NSMenu()
        headerMenu.delegate = self
        view.headerView?.menu = headerMenu
```
파일 끝에:
```swift
// MARK: - NSMenuDelegate (헤더 우클릭: 열 표시/숨김)

extension FileListController: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let outlineView else { return }
        menu.removeAllItems()
        for tableColumn in outlineView.tableColumns {
            guard let column = PaneColumn(identifier: tableColumn.identifier.rawValue), column != .name else { continue }
            menu.addItem(ActionMenuItem(L(column.titleKey), state: tableColumn.isHidden ? .off : .on) {
                tableColumn.isHidden.toggle()   // autosave가 저장한다
            })
        }
    }
}
```

- [ ] **Step 2: `SettingsStore.columnCustomization` 제거**

`SettingsStore.swift`에서 `// 컬럼 표시/순서 커스터마이즈 (헤더 우클릭)` 주석부터 `var columnCustomization = ... { didSet { ... } }` 블록 전체와, init의 `if let data = d.data(forKey: "columnCustomization"), let decoded = ... { columnCustomization = decoded }` 블록을 지운다. 예전 UserDefaults 키 `columnCustomization`은 더 읽지 않는다(놔둬도 무해).

- [ ] **Step 3: 빌드·확인**

Run: `swift build 2>&1 | grep -E "error|warning|Build complete"` → `Build complete!`, 경고 없음
Run: `swift test 2>&1 | grep Executed` → `Executed 82 tests, with 0 failures`
앱: 헤더 우클릭 → Size/Modified/Kind 체크 항목. Kind 끄면 열이 사라지고, 재실행해도 꺼져 있다. 다른 패인도 같이 바뀐다.

- [ ] **Step 4: 커밋**

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
열 표시/숨김 헤더 메뉴, 예전 Table 열 설정 제거

열 폭·순서·표시는 NSOutlineView autosave가 저장한다. SwiftUI Table 전용이던
SettingsStore.columnCustomization은 지운다.

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

### Task 11: GUI 검증 도구와 문서

**Files:**
- Create: `scripts/gui-check/click.swift`, `scripts/gui-check/status.swift`, `scripts/gui-check/holdshot.sh`, `scripts/gui-check/verify-list.sh`, `scripts/gui-check/README.md`
- Modify: `CHANGELOG.md`, `HANDOFF.md`, `CLAUDE.md`

- [ ] **Step 1: 클릭 도구**

`scripts/gui-check/click.swift`:
```swift
import CoreGraphics
import Foundation
// 사용: click <x> <y> [clickCount]  — CGEvent로 마우스 down/up. 이 앱에 실제로 전달된다.
let x = Double(CommandLine.arguments[1])!, y = Double(CommandLine.arguments[2])!
let count = CommandLine.arguments.count > 3 ? Int64(CommandLine.arguments[3])! : 1
let src = CGEventSource(stateID: .hidSystemState)
let pt = CGPoint(x: x, y: y)
for type in [CGEventType.leftMouseDown, .leftMouseUp] {
    let e = CGEvent(mouseEventSource: src, mouseType: type, mouseCursorPosition: pt, mouseButton: .left)!
    e.setIntegerValueField(.mouseEventClickState, value: count)
    e.post(tap: .cghidEventTap)
}
```

- [ ] **Step 2: 상태 도구**

`scripts/gui-check/status.swift`:
```swift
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
```

- [ ] **Step 3: 누르는 동안 캡처**

`scripts/gui-check/holdshot.sh`:
```bash
#!/bin/bash
# 사용: holdshot.sh <x> <y> <캡처영역 x,y,w,h>
# 마우스를 누른 채 캡처해 "즉시 / 뗄 때만 / 무반응"을 판정한다. 영역은 선택이 옮겨갈 행들을 모두 덮어야 한다.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"; X=$1; Y=$2; R=$3; OUT=$(mktemp -d)
screencapture -o -x -R "$R" "$OUT/0.png"
"$DIR/bin/click-down" "$X" "$Y"
screencapture -o -x -R "$R" "$OUT/1.png"
"$DIR/bin/click-up" "$X" "$Y"
sleep 0.5
screencapture -o -x -R "$R" "$OUT/2.png"
python3 - "$OUT" <<'PY'
import sys, hashlib
d = sys.argv[1]; h = lambda n: hashlib.md5(open(f"{d}/{n}.png", "rb").read()).hexdigest()
b, m, u = h(0), h(1), h(2)
print("즉시" if m != b else ("뗄 때만" if u != b else "무반응"))
PY
```
`click.swift`는 down/up을 나눠 쓸 수 있게 인자 하나를 더 받는다 — 위 `click.swift`의 `for type in [...]` 줄을 다음으로:
```swift
let only = CommandLine.arguments.count > 4 ? CommandLine.arguments[4] : "both"   // down | up | both
let types: [CGEventType] = only == "down" ? [.leftMouseDown] : only == "up" ? [.leftMouseUp] : [.leftMouseDown, .leftMouseUp]
for type in types {
```
`holdshot.sh`의 `"$DIR/bin/click-down" "$X" "$Y"` → `"$DIR/bin/click" "$X" "$Y" 1 down`, `click-up` → `"$DIR/bin/click" "$X" "$Y" 1 up`.

- [ ] **Step 4: 검증 스크립트**

`scripts/gui-check/verify-list.sh`:
```bash
#!/bin/bash
# 목록 동작 검증. 사용: verify-list.sh  (앱은 이 스크립트가 띄운다)
# 합성 드래그는 앱에 닿지 않으므로 드래그는 여기 없다 — README의 사용자 확인 항목 참고.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"; ROOT="$DIR/../.."
mkdir -p "$DIR/bin"
swiftc -O -o "$DIR/bin/click" "$DIR/click.swift" 2>/dev/null
swiftc -O -o "$DIR/bin/status" "$DIR/status.swift" 2>/dev/null
K() { osascript -e "tell application \"System Events\" to tell process \"MExplorer\" to $1"; }

SP=$(mktemp -d)/list; mkdir -p "$SP/SUB"
for n in aaa bbb ccc ddd; do echo $n > "$SP/$n.txt"; done
for i in 1 2 3 4 5 6 7; do echo x > "$SP/SUB/s$i.txt"; done
D=dev.jxpower.mexplorer
defaults write $D restoreLastSession -bool true
defaults write $D session.left "$SP"; defaults write $D session.right "$SP"
pkill -x MExplorer 2>/dev/null || true; sleep 1
(cd "$ROOT" && bash scripts/make-app.sh >/dev/null)
open "$ROOT/build/MExplorer.app"; sleep 4
osascript -e 'tell application "System Events" to set frontmost of process "MExplorer" to true'; sleep 1

echo "== 안전 확인: 패인이 스크래치를 보는가 =="
"$DIR/bin/status" rows | grep -q "row1 aaa.txt" || { echo "!! 패인이 테스트 폴더가 아님. 중단."; exit 1; }
ROW1=$("$DIR/bin/status" rows | awk '/^row1 /{print $3}' | sed 's/center=//'); X=${ROW1%,*}; Y1=${ROW1#*,}
Y0=$((Y1-20)); Y2=$((Y1+20)); Y3=$((Y1+40))
REGION="$((X-150)),$((Y0-10)),300,90"

echo "== 1) 누르는 즉시 선택 =="
for y in $Y1 $Y3 $Y2; do "$DIR/holdshot.sh" $X $y "$REGION"; sleep 0.6; done

echo "== 2) 더블클릭 → SUB 진입 (7 items) =="
"$DIR/bin/click" $X $Y0 1; sleep 0.08; "$DIR/bin/click" $X $Y0 2; sleep 1.5
"$DIR/bin/status" | head -1
K 'key code 123'; sleep 1   # ← 뒤로 (설정 켜져 있을 때) — 꺼져 있으면 툴바 뒤로 버튼

echo "== 3) Enter 이름 변경 / Escape 취소 =="
"$DIR/bin/click" $X $Y1 1; sleep 0.6
K 'key code 36'; sleep 0.8; K 'keystroke "renamed"'; sleep 0.3; K 'key code 36'; sleep 1.2
K 'key code 36'; sleep 0.8; K 'keystroke "GHOST"'; sleep 0.3; K 'key code 53'; sleep 0.8
ls "$SP" | tr '\n' ' '; echo "   (renamed.txt 있고 GHOST 없어야)"

echo "== 4) 재클릭 → 편집 / 다른 행 클릭은 편집 안 뜸 =="
"$DIR/bin/click" $X $Y2 1; sleep 0.9; "$DIR/bin/click" $X $Y2 1; sleep 1.1
K 'keystroke "twice"'; sleep 0.3; K 'key code 36'; sleep 1.2
"$DIR/bin/click" $X $Y1 1; sleep 0.7; "$DIR/bin/click" $X $Y3 1; sleep 1.1
K 'keystroke "NOPE"'; sleep 0.3; K 'key code 53'; sleep 0.6
ls "$SP" | tr '\n' ' '; echo "   (twice.txt 있고 NOPE 없어야)"

echo "== 5) ⌘클릭 다중 선택 =="
"$DIR/bin/click" $X $Y1 1; sleep 0.5
osascript -e 'tell application "System Events" to key down command'
"$DIR/bin/click" $X $Y3 1
osascript -e 'tell application "System Events" to key up command'; sleep 0.6
"$DIR/bin/status" | head -1; echo "   (2 of 5 selected 이어야)"

for k in session.left session.right restoreLastSession; do defaults delete $D $k 2>/dev/null || true; done
echo "== 끝. 드래그·열 순서·열 숨김 유지는 README의 사용자 확인 항목 =="
```
`chmod +x scripts/gui-check/*.sh`.

`scripts/gui-check/README.md`:
```markdown
# GUI 검증 도구

`swift test`는 앱 계층을 덮지 않는다. 목록 동작은 여기 도구로 확인한다.

- `verify-list.sh` — 스크래치 폴더를 만들고 앱을 띄워 즉시 선택·더블클릭·이름 변경·재클릭·다중 선택을 돌린다.
  **먼저 패인이 스크래치를 보고 있는지 확인하고** 아니면 중단한다(홈 디렉토리에서 이름 변경을 보낸 사고가 있었다).
- `click.swift` — CGEvent 클릭. System Events의 `click at`은 이 앱에 닿지 않지만 이건 닿는다.
- `status.swift` — AX로 패인 상태·행 좌표.
- `holdshot.sh` — 마우스를 누른 채 캡처해 선택이 즉시인지 뗄 때인지 판정.

## 합성으로 못 하는 것 (사용자 확인)
- 드래그: 여러 개 선택 후 다른 패인/폴더 행/Finder로, Finder에서 패인으로
- 열 헤더 드래그로 순서 변경, 헤더 우클릭 열 숨김이 재실행 후 유지되는지
- 클립보드 관리 유틸리티가 ⌘C를 가로채면 ⌘C 검증이 어긋난다 — 잠시 끄고 볼 것
```

- [ ] **Step 5: 검증 실행**

Run: `scripts/gui-check/verify-list.sh`
Expected: 1) 세 번 모두 `즉시` 2) `7 items` 3) `renamed.txt` 있고 `GHOST` 없음 4) `twice.txt` 있고 `NOPE` 없음 5) `2 of 5 selected`

- [ ] **Step 6: 문서**

`CHANGELOG.md` `[Unreleased]`:
- `### Changed` 맨 위에:
  ```
  - 패인 목록을 SwiftUI `Table`에서 `NSOutlineView`(Finder 목록 보기와 같은 것)로 재구축.
    누르는 즉시 선택되고, 여러 개를 끌면 전부 실리며(Finder로도), 열 폭·순서·표시를
    헤더에서 바꾸고 저장하며, 이름 첫 글자로 이동(타입 셀렉트)한다
  - 파일 이름 변경을 목록 안에서 바로 한다 (Finder와 같은 사양). Enter 또는 선택된 항목
    재클릭으로 편집에 들어가고 확장자를 뺀 부분만 선택된다. Return 확정 / Escape 취소 /
    포커스를 잃으면 확정. 바뀐 이름으로 선택이 이어진다. 시트 방식은 없앴다
  - 컨텍스트 메뉴의 공유가 시스템 공유 피커로 바뀜
  ```
- `### Fixed`가 없으면 만들고: `- 텍스트를 편집하는 중에도 ⌘C/⌘V/⌘A가 패인의 파일을 대상으로 동작하던 문제` (이미 있으면 유지)

`HANDOFF.md` 4장 끝에:
```
- **패인 목록은 `NSOutlineView`다. SwiftUI `Table`/`List`로 되돌리지 말 것.** 실측:
  `Table` 셀의 TextField는 키보드 포커스를 못 받는다. `List`는 `.draggable`이 선택을 뗄 때까지
  미루고 더블클릭을 먹으며, `.onDrag`는 행 TapGesture를 죽이고, 클릭 비용이 항목 수에 비례한다
  (10k: 646ms). 자세한 조사는 `docs/superpowers/specs/2026-09-17-file-list-outline-view-design.md` 2장.
- **뷰를 다시 그리게 하는 일(활성 패인 전환 등)은 `super.mouseDown`이 돌아온 뒤에.** NSTableView는
  mouseDown 안에서 추적 루프를 돌려 mouseUp까지 다 처리한다. 그 전에 `activeSide`를 바꾸면
  두 패인을 담은 상위 뷰가 다시 그려지며 이번 클릭이 사라진다(좌우 번갈아 16회: 즉시 3회).
  같은 이유로 로컬 이벤트 모니터에는 mouseUp이 오지 않는다 — 서브클래스가 직접 받는다.
- **편집이 끝나면 목록을 first responder로 되돌릴 것**(`FileListController.finishEditing`).
- **합성 드래그는 이 앱에 닿지 않는다.** CGEvent 클릭·키는 닿는다(`scripts/gui-check/`).
  드래그 관련 변경은 사용자 확인이 필요하다.
- **키·클릭을 보내기 전에 패인이 스크래치 폴더를 보는지 확인할 것.** `session.left`가
  가리키던 폴더를 지우면 홈으로 폴백한다. `verify-list.sh`는 이 확인을 먼저 한다.
```

`CLAUDE.md`:
- "반드시 지켜야 할 것"의 `패인 리사이즈 디바이더는 ZStack 오버레이로 둘 것.` 항목 아래에 HANDOFF의 첫 두 항목(목록은 NSOutlineView / super.mouseDown 이후)을 한 줄씩 요약해 추가.
- "GUI 검증" 4번을 다음으로 교체:
  ```
  4. **합성 입력의 한계.** 드래그는 이 앱에 전달되지 않는다. CGEvent 클릭·키 입력은 전달된다 —
     `scripts/gui-check/verify-list.sh`가 그 방식으로 목록 동작을 돌린다. 드래그는 사용자에게 확인을 요청한다.
  ```
- 아키텍처의 확장 지점에 한 줄: `- **목록 열**: Core \`PaneColumn\`에 case 추가 + \`FileListController.text(for:item:)\`에 표시 추가.`

- [ ] **Step 7: 최종 확인과 커밋**

Run: `swift test 2>&1 | grep Executed` → `Executed 82 tests, with 0 failures`
Run: `CLAUDE.md`의 지역화 키 동기화 스크립트 → 다섯 언어 모두 `missing [] extra []`
Run: `bash scripts/make-app.sh` → `생성 완료: build/MExplorer.app`

```bash
git add -A
git -c user.name="kyungwon_min" commit -m "$(cat <<'EOF'
GUI 검증 도구를 scripts/gui-check/에 두고, 목록 재구축을 문서에 기록

Co-Authored-By: Claude Opus 5 (1M context) <noreply@anthropic.com>
EOF
)"
```

---

## 자체 점검 결과

**스펙 커버리지** — 스펙 1장 완료 기준 9개 → 즉시 선택(4), 더블클릭(4), 인라인 이름 변경(6), 다중 드래그(8), 열 조작(4·10), 타입 셀렉트(5), 큰 폴더(4: 클릭 O(1)), 기존 동작 유지(5·7·3). 스펙 4장 컴포넌트 → 파일 구조 표와 일치. 5장 흐름 → Task 4 `apply`, 6 편집·요청. 7장 설정 → Task 3·10. 8장 검증 → Task 11.

**타입 일관성** — `FileOutlineView.onClickFinished: ((Bool, NSEvent) -> Void)?`(4)를 6이 같은 시그니처로 교체. `beginEditing(url:)`은 5에서 빈 구현, 6에서 채움. `pendingEdit`는 6에서 선언, 8에서 취소. `ActionMenuItem`은 7에서 정의, 10에서 사용. `AppModel.drop(urls:destination:)`은 3에서 정의, 8에서 사용. `SettingsStore.returnRenames`는 3에서 정의, 5에서 사용.

**알려진 조정 지점** — Swift 6 isolation 오류가 델리게이트 메서드에서 나면 Global Constraints 방식. `PaneView.icon(for:)`는 SettingsView가 쓰므로 PaneView에 남긴다.
