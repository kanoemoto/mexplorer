# 패인 목록 재구축 — NSOutlineView 토대 설계

날짜: 2026-09-17
대상: macOS 14+ · Swift 6 · SwiftUI + AppKit
관련: `2026-09-05-mexplorer-design.md` (전체 구조), `HANDOFF.md` 4장 (함정)

## 1. 목적과 범위

패인 목록을 Finder의 목록 보기를 대체할 수 있는 토대로 다시 세운다.
지금의 SwiftUI `Table`은 셀 안에서 이름을 고칠 수 없고, 앞선 SwiftUI `List` 시도는
아래 2장의 제약에 하나씩 부딪혀 패치가 쌓였다. 이번에는 **`NSOutlineView`를
직접 감싼다.** Finder의 목록 보기가 실제로 쓰는 것이고, 앞으로 얹을 기능이 대부분
네이티브로 온다.

전체 "Finder 대체"는 다음 순서의 독립 스펙으로 쪼갠다. **이 문서는 1번이다.**

1. **목록 토대** — 행·선택·클릭·인라인 이름 변경·드래그·열·정렬·타입 셀렉트 (이 문서)
2. 폴더 펼침(트리) — `children`만 제공하면 된다
3. 그룹화(종류·날짜별 섹션)
4. 열 확장(생성일·태그 등). 열 순서 드래그·폭 저장은 1번에서 이미 온다
5. 아이콘/컬럼 뷰
6. 권한 관리 — 목록이 아니라 정보 시트의 일이므로 목록 토대와 독립

### 완료 기준 (사용자 관점)

- 파일을 누르면 **누르는 즉시** 선택된다. 반대쪽 패인으로 옮겨 눌러도 같다.
- 더블클릭으로 폴더에 들어가고 파일을 연다.
- Enter, 또는 이미 선택된 항목을 한 번 더 누르면 **목록 안에서** 이름을 고친다.
  Return 확정 · Escape 취소 · 다른 곳을 누르면 확정. 끝나면 방향키가 바로 먹는다.
- 여러 개를 골라 끌면 전부 실린다. Finder로 끌어도 같다.
- 열 헤더를 눌러 정렬하고, 헤더를 끌어 순서를 바꾸고, 경계를 끌어 폭을 바꾸며,
  우클릭으로 열을 숨긴다. 다시 열어도 그대로다.
- 이름 첫 글자를 치면 그 항목으로 간다(타입 셀렉트).
- 10,000개짜리 폴더에서 클릭이 굼뜨지 않는다.
- 지금 되는 것은 계속 된다: Space 훑어보기, Delete 휴지통, ←→ 뒤로/열기,
  ⌘C/⌘V/⌘A(편집 중엔 텍스트로), 컨텍스트 메뉴 전 항목, 태그 토글, 공유.

## 2. 실측으로 확정된 제약 (설계의 출발점)

앞선 시도에서 측정으로 확인한 사실이다. 이번 설계는 이것을 피해 가도록 짰다.
자세한 수치와 실험은 `HANDOFF.md` 4장에 있다.

| 확인된 사실 | 이번 설계에서의 처리 |
|---|---|
| SwiftUI `Table` 셀의 `TextField`는 키보드 포커스를 못 받는다 | AppKit 셀 편집으로 대체 |
| `.draggable`은 선택을 **뗄 때까지** 미루고 `primaryAction`도 먹는다 | SwiftUI 드래그 수식자를 쓰지 않는다 |
| `.onDrag`가 붙으면 행 `TapGesture`가 안 불린다 | SwiftUI 제스처를 쓰지 않는다 |
| 목록 위 `leftMouseUp`은 로컬 모니터에 오지 않는다(추적 루프) | 서브클래스가 `mouseUp`을 직접 받는다 |
| 마우스다운 시점의 `activeSide` 변경은 클릭을 통째로 잃는다 | `super.mouseDown` **완료 후**에만 전환 |
| SwiftUI `List` 클릭 비용은 항목 수에 비례(10k: 646ms) | NSOutlineView 클릭은 O(1) |
| 합성 드래그는 앱에 닿지 않는다. CGEvent 클릭·키는 닿는다 | 드래그만 사용자 확인 항목 |

## 3. 구조

```
Core (순수, 테스트)           App (SwiftUI)            AppKit (Sources/MExplorer/FileList/)
──────────────────────       ─────────────────        ──────────────────────────────────
FileItem                     PaneView (얇게)           FileListView  ── representable
DirectoryLister.sorted       ├ PathBar                FileListController ── DataSource/Delegate
PaneColumn (열 정의)          ├ 오류 배너                FileOutlineView ── NSOutlineView 서브클래스
SortBridge (정렬 변환)        └ FileListView           FileNameCell ── 이름 셀(아이콘+편집 필드)
                                                      FileListMenu ── 컨텍스트 메뉴
PaneModel (상태 허브)
```

원칙:
- **`PaneModel`이 진실이다.** `items` · `selection: Set<URL>` · `sortOrder` · `url`은
  지금 그대로. 컨트롤러는 양방향 동기화만 하고 자기 상태를 갖지 않는다.
  폴더 우선 정렬은 Core `DirectoryLister.sorted`에 남는다.
- **처음부터 `NSOutlineView`.** 지금은 루트 노드만 쓰고 펼침은 막는다.
  2번 스펙은 `children`을 주고 `isItemExpandable`을 열면 된다.
- **행은 `FileNode`(final class, `FileItem` 래퍼).** NSOutlineView는 항목 identity가
  필요하다. `URL → FileNode` 사전으로 선택을 매핑한다. `items`가 바뀌면 사전을
  다시 만들되, 같은 URL의 노드는 재사용해 펼침 상태(2번)를 잃지 않게 한다.
- **"무엇을 보여줄지"는 Core, "어떻게 그릴지"는 AppKit.** 정렬·(나중의) 그룹·펼침
  결과는 순수 함수로 계산하고 테스트한다.

## 4. 컴포넌트

### Core

`PaneColumn` (enum, `Sources/MExplorerCore/PaneColumn.swift`)
- `case name, size, modified, kind`
- `identifier: String` — `NSTableColumn` identifier이자 autosave 키
- `titleKey: String` — `L()`용
- `defaultWidth`, `minWidth`
- `alignment` — 크기 열만 오른쪽
- `sortKeyPath: PartialKeyPath<FileItem>`, `comparator(order:) -> KeyPathComparator<FileItem>`

`SortBridge` (`Sources/MExplorerCore/SortBridge.swift`)
- `descriptor(for: KeyPathComparator<FileItem>) -> (key: String, ascending: Bool)`
- `comparator(key: String, ascending: Bool) -> KeyPathComparator<FileItem>?`
- AppKit 타입을 Core에 들이지 않으려고 `NSSortDescriptor` 대신 `(key, ascending)`
  쌍으로 주고받는다. 왕복이 항등이어야 한다(테스트).

### AppKit — `Sources/MExplorer/FileList/`

`FileListView: NSViewRepresentable`
- `makeNSView`: `NSScrollView` 안에 `FileOutlineView`. 열 4개를 `PaneColumn`에서 만든다.
  `autosaveName = "pane.columns"`, `autosaveTableColumns = true` — 두 패인이 같은 이름을
  써서 열 구성이 항상 같다. `allowsColumnReordering`, `allowsTypeSelect`,
  `allowsMultipleSelection`, `usesAlternatingRowBackgrounds`, `rowHeight = 20`,
  `doubleAction`, `registerForDraggedTypes([.fileURL])`.
- `updateNSView`: 컨트롤러의 `apply(items:selection:sortOrder:)`를 부른다.
  `PaneView.body`가 이 셋을 읽으므로 바뀔 때마다 불린다.
- 컨텍스트: `AppModel`, `PaneSide`, `SettingsStore`를 컨트롤러에 넘긴다.

`FileListController: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate`
- 보유: `nodes: [FileNode]`, `nodeByURL: [URL: FileNode]`, `weak outlineView`,
  `isSyncing: Bool`(되돌림 방지), `pendingEdit: Task?`
- `apply(items:selection:sortOrder:)`:
  - items가 바뀌었으면 노드 재구성 → `reloadData()` → 선택 복원
  - selection만 바뀌었으면 `selectRowIndexes(_:byExtendingSelection: false)`
  - sortOrder가 바뀌었으면 `sortDescriptors` 표시만 맞춘다(재정렬은 모델이 이미 했다)
  - 셋 다 `isSyncing = true`로 감싸 델리게이트가 모델을 다시 쓰지 않게 한다
- DataSource: `numberOfChildrenOfItem`(루트만), `child:ofItem:`, `isItemExpandable = false`,
  `objectValueFor` 불필요(view-based)
- Delegate:
  - `viewFor:item:` — 이름 열은 `FileNameCell`, 나머지는 `NSTableCellView`+텍스트
  - `selectionDidChange` — `isSyncing`이면 무시. 아니면 `model.selection = 선택 URL`,
    `model.activate(side)`, `model.selectionChanged(in:)`
  - `sortDescriptorsDidChange` — `SortBridge`로 `model.sortOrder` 갱신
  - `shouldEdit` — 이름 열만, 그리고 `pendingEdit`/Enter로 시작된 경우만
  - `pasteboardWriterForItem` — `item.url as NSURL`. 선택 전체가 네이티브로 실린다
  - `validateDrop` — 폴더 행 위(`.on`)면 그 폴더, 아니면 현재 디렉토리(`.above` 루트).
    `retargetDrop`으로 행 사이 드롭을 루트로 돌린다. 같은 디렉토리로의 드롭은 거부
  - `acceptDrop` — `model.drop(urls:to:)` 재사용. 폴더 행 위 드롭은 대상 URL을 달리 넘긴다
    (`AppModel.drop`에 `destination:` 오버로드 추가)
- 편집: `FileNameCell`의 텍스트 필드 델리게이트로 `controlTextDidEndEditing`을 받아
  비었거나 같은 이름이면 무시, 아니면 `model.rename`. 끝나면 `window.makeFirstResponder(outlineView)`.
  `NSText.didEndEditing`의 `movement`가 `.cancel`(Escape)이면 원복.
  이름 변경 뒤 새 URL을 `model.selection`에 넣어 선택을 잇는다.
- 썸네일: `FileNameCell`에 노드 URL을 찍어 두고 비동기 결과가 도착했을 때
  같은 URL일 때만 적용한다(셀 재사용 경합 방지). `ThumbnailCache` 재사용.

`FileOutlineView: NSOutlineView`
- `mouseDown`: 누른 행이 **이미 단독 선택**인지 기록 → `super.mouseDown` (추적 루프
  완료) → 이제 안전하므로 `onClickFinished()` 호출: 활성 패인 전환, 그리고 기록이
  참이고 수식키 없고 드래그가 시작되지 않았으면 `pendingEdit` 예약(450ms, 더블클릭이
  취소). `super.mouseDown`이 돌아온 시점에 드래그 세션 여부는
  `draggingSession`이 시작됐는지 플래그로 안다(`draggingSession(_:willBeginAt:)`).
- `keyDown`: Return → 설정에 따라 편집 시작(`editColumn`) 또는 열기 · Space → 훑어보기 ·
  Delete/Backspace → 휴지통(설정) · ← → 뒤로 · → → 열기(설정) · 그 외 `super`
  (타입 셀렉트·↑↓·Home/End는 네이티브)
- `menu(for:)`: 우클릭한 행이 선택에 없으면 그 행만 선택한 뒤 `FileListMenu` 반환.
  빈 곳이면 빈 메뉴(새 폴더·붙여넣기 등)
- `becomeFirstResponder`: `model.activate(side)`(Tab으로 넘어온 경우)
- `acceptsFirstResponder = true`

`FileNameCell: NSTableCellView`
- `imageView`(16pt) + `textField`(편집 가능, 한 줄, 중간 생략). 얼라이어스 배지는
  `imageView` 위에 작은 서브뷰. 폴더 굵게·숨김 흐리게는 설정에 따라 속성 문자열로.

`FileListMenu`
- 지금 `PaneView.contextMenu(for:)`의 항목을 `NSMenu`로 1:1 옮긴다. 표시 토글
  (`ContextMenuItem`)은 그대로 존중. 공유는 `NSSharingServicePicker`를 메뉴 항목에서
  띄운다. 태그 서브메뉴는 `state = .on/.off`. Open With는 앱 아이콘 포함.

### SwiftUI

`PaneView` — `PathBar` + 오류 배너 + `FileListView`. `Table`·`PaneClickActivator`·
`TableRowClickDetector`·인라인 편집 상태는 전부 삭제. `.onKeyPress`도 삭제(AppKit이
받는다). 훑어보기 선택 추적은 `selectionChanged` 경로가 그대로 한다.

`AppModel` — `activate(_:)`(값이 같으면 건너뜀) 추가, `drop(urls:destination:)` 오버로드
추가, `beginRename()`은 `inlineRenameRequest: URL?`로 요청하고 컨트롤러가 처리.

## 5. 데이터 흐름

모델 → 뷰
```
PaneModel 변경 → PaneView.body 재평가 → updateNSView → controller.apply(...)
                                                          ├ items 비교 → reload + 선택 복원
                                                          ├ selection 비교 → selectRowIndexes
                                                          └ sortOrder 비교 → 헤더 표시
```
비교는 값으로 한다(`items == lastItems` 등). `reloadData`는 O(N)이지만 items가 실제로
바뀔 때만 일어난다. 클릭·선택 이동은 O(1)이다 — 이것이 큰 폴더 문제의 해답이다.

뷰 → 모델
```
사용자 클릭 → NSOutlineView 선택 갱신 → selectionDidChange
            → (isSyncing 아님) model.selection = URLs → model.activate(side)
            → model.selectionChanged(in: side)   [훑어보기·태그 갱신]
```
`model.selection` 대입은 다시 `updateNSView`를 부르지만 selection이 같으므로 아무 일도
하지 않는다.

이름 변경
```
Enter / 재클릭 예약 → editColumn(nameColumn, row) → 필드 에디터
  Return → controlTextDidEndEditing → model.rename → runOperation → refresh → items 변경
  Escape → 원복 · 다른 곳 클릭 → 확정
  어느 쪽이든 → makeFirstResponder(outlineView)
```

메뉴의 "이름 변경…"(⌘의 단축키)은 `model.inlineRenameRequest = url`로 요청한다.
`PaneView.body`가 이 값을 읽어 `FileListView`에 넘기므로 `updateNSView`가 불리고,
**활성 패인의** 컨트롤러만 해당 행에서 `editColumn`을 시작한 뒤 요청을 `nil`로 되돌린다.

## 6. 오류 처리

- 이름 변경 실패(권한·충돌): `runOperation`이 `alertMessage`를 띄운다. 셀은 `reload`로
  원래 이름을 되찾는다. 선택은 원래 URL에 남는다.
- 드롭 실패: 기존 전송 경로(`PendingDrop`·덮어쓰기 확인)를 그대로 탄다.
- 읽을 수 없는 디렉토리: 지금처럼 `errorText` 배너, 목록은 빔.
- `updateNSView`가 `reloadData` 중 재진입되는 경우: `isSyncing`으로 막는다.

## 7. 설정 저장

- 열 폭·순서·표시: NSOutlineView autosave(`pane.columns`). `SettingsStore`의 예전
  `columnCustomization`(SwiftUI Table 타입)은 더 읽지 않고 지운다.
- 나머지 설정(`returnRenames`, `deleteToTrash`, `arrowKeyNavigation`, `spaceQuickLook`,
  `useThumbnails`, `showFoldersInBold`, `showAliasBadges`, `dimInactivePanels`,
  컨텍스트 메뉴 표시 토글)은 그대로 읽는다.

## 8. 테스트와 검증

Core (`swift test`)
- `SortBridge`: 네 열 × 오름/내림 왕복 항등. 모르는 키는 nil.
- `PaneColumn`: identifier 유일성, `comparator(order:)`가 `DirectoryLister.sorted`와
  같은 결과.

GUI — `scripts/gui-check/` 에 남긴다 (지난번엔 `/tmp`에 버렸다)
- `click.swift`: CGEvent 마우스 down/up (clickCount 지정)
- `keys.sh`: osascript 키 입력 래퍼
- `status.swift`: AX로 각 패인의 "N of M selected" 읽기
- `holdshot.sh`: 누르는 동안 캡처해 "즉시/뗄 때/무반응" 판정
- `verify-list.sh`: 스크래치 폴더를 만들고 **패인이 그 폴더를 보고 있는지 먼저 확인한 뒤**
  1) 즉시 선택 2) 좌우 번갈아 16회 3) 더블클릭 4) 재클릭 편집 5) 다른 행 클릭은 편집 안 뜸
  6) Enter/Escape 7) ⌘클릭 다중 선택 8) 정렬 헤더 를 돌린다.

사용자 확인 항목(합성 불가): 다중 선택 드래그(패인 간·Finder로), 열 헤더 드래그 순서 변경,
헤더 우클릭 열 숨김이 재실행 후 유지되는지.

## 9. 범위 제외 (YAGNI)

- 폴더 펼침, 그룹화, 새 열, 아이콘/컬럼 뷰 — 다음 스펙들
- 셀 안 태그 색 점 표시
- 행 높이 설정, 아이콘 크기 설정
- 열 정렬 다중 키(보조 정렬)
- `SwiftUI ShareLink` 유지 — `NSSharingServicePicker`로 대체한다
