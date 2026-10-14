# MExplorer 인수인계 문서

macOS 전용 ForkLift 스타일 듀얼 패인 파일 관리자. Swift 6.3 / SwiftUI / macOS 14+ (개발·테스트는 macOS 26 Tahoe).
이 문서는 **새 세션에서 구현을 이어갈 때** 필요한 맥락을 담는다.

---

## 0. 현재 상태 (2026-10-15 기준)

마지막으로 확인한 지점이다. 새 세션은 여기서부터 보면 된다.

| 항목 | 값 |
|---|---|
| 마지막 코드 변경 | `7be261b` 행 양끝 라운드를 직각으로 되돌림 (뒤에 이 문서 갱신 커밋이 더 있다) |
| 작업 트리 | 깨끗함 |
| 원격(`origin/main`) 대비 | 2026-10-12에 올림 — `git log origin/main..HEAD --oneline`로 확인 |
| `VERSION` / 최신 태그 | 0.2.0 / `v0.2.0` (둘 다 원격에 있음) |
| `/Applications` 설치본 | 테스트 채널 빌드. 정확한 값은 앱의 정보 창이나 `MEGitCommit`에서 확인 |
| 테스트 | 120개 통과, 5개 언어 203키 일치 |

숫자가 낡았을 수 있다. `./scripts/test-build.sh`를 한 번 돌리면 위 여섯 줄이 전부 다시 확인된다.

### v0.2.0 이후 미출시 변경 (`CHANGELOG.md`의 `[Unreleased]`)
- 빌드 번호를 커밋 수가 아니라 **실제 빌드 횟수**로. 버전이 바뀌면 1부터 다시 센다(6장).
- Dock 아이콘 클릭마다 새 창이 뜨던 문제 해결 — 단일 창 `Window` Scene + 중복 실행 방지(4장).
- 정식판 번들을 커밋·태그 **뒤에** 만들도록 릴리스 순서 수정(6장).
- 툴바에 활성 패인의 폴더 이름 표시, 비활성 패인을 흐리게 하지 않음(기본값),
  목록 행에 좌우 8pt 여백 + 안쪽 왼쪽 18pt 여백, 이름 열 헤더 정렬(4장).
- 이름 편집에서 확장자 앞부분을 지우고 엔터 → 점 파일로 숨겨지던 문제 수정. 점 이름은 확인 후 허용(4장).
- 툴바 폴더 이름을 이동 버튼 캡슐 밖으로 분리(macOS 26 `sharedBackgroundVisibility(.hidden)`).
- 목록 안 폴더 펼치기/접기(트리) — 설계는 `docs/superpowers/specs/2026-09-29-folder-expansion-design.md`(4장).
- 이동·복사 보강: 드래그 이동(Finder 규칙), 실패해도 계속 후 보고, 대기열, copyfile 디스크 부족 멈춤 수정 —
  설계는 `docs/superpowers/specs/2026-10-11-transfer-queue-design.md`(4장). 드래그 동작은 사용자가 확인(2026-10-12).

### 다음 세션에서 먼저 할 만한 것
1. 0.3.0을 끊을지 결정. 먼저 `./scripts/release.sh minor --dry-run`으로 본다(2026-09-28 이후 변경이 많다).

### 확인 완료
- 열 폭 드래그 유지: 행 뷰(`FileRowView`)·이름 열 헤더(`NameHeaderCell`) 변경 후에도 유지됨을
  사용자가 확인(2026-09-28, name 280.5 → 248.5가 재실행 후에도 남음). 합성 드래그는 이 앱에
  전달되지 않으므로(4장) 이런 확인은 사람이 한다. AppKit은 `autosaveName = "pane.columns"`를
  `pane.columns` 키가 아니라 `"NSTableView Columns v3 pane.columns"`(NSKeyedArchiver 데이터)에 저장한다.
  폭 확인: `defaults export dev.jxpower.mexplorer - | plutil -extract "NSTableView Columns v3 pane\.columns" raw -o - - | base64 -d | plutil -p - | grep -E '^ +[0-9]+ => [0-9.]+$'`
  (name·size·modified·kind 순)

---

## 1. 빌드 · 실행 · 테스트

```bash
swift build                 # 개발 빌드
swift test                  # 코어 로직 단위 테스트 (현재 120개, 전부 통과)
swift run MExplorer         # 개발 실행
./scripts/make-app.sh       # release 빌드 → build/MExplorer.app 번들(+ad-hoc 서명, 아이콘, 버전 주입)
./scripts/make-icon.sh      # Assets/AppIcon.png(1024²) → .icns 만 따로 (규격은 Assets/README.md)
open build/MExplorer.app    # 앱 실행
```

파이프라인 3종은 6장을 볼 것. 손으로 고친 뒤에는 `./scripts/test-build.sh`가 빌드·테스트·
다국어 키·버전 일치를 한 번에 돌린다.

- 번들 ID: `dev.jxpower.mexplorer`
- 설정값 확인/초기화: `defaults read|delete dev.jxpower.mexplorer <key>`

---

## 2. 아키텍처

```
Sources/MExplorerCore/   # UI 비의존 순수 로직 (단위 테스트 대상)
Sources/MExplorer/       # SwiftUI 앱 (뷰 + @Observable 모델)
Sources/MExplorer/Resources/{en,ko,ja,de,es}.lproj/Localizable.strings  # 5개 언어
Tests/MExplorerCoreTests/  # 코어 테스트
docs/superpowers/specs/    # 설계·계획 문서
```

### Core (UI 비의존, 전부 테스트 있음)
- `DirectoryLister` 나열·정렬(폴더 우선) / `FileOperations` 복사·이동·휴지통·생성·이름변경·압축(zip)·복제·가상본(+이름 유일화)
- `FileSearchService` 재귀 파일명/정규식 검색(취소 가능·배치 스트리밍·폴더 제외) / `FolderSize` 재귀 용량 / `BatchRename` 일괄 이름변경
- `FileCopier` copyfile(3) 기반 바이트 단위 진행 복사(취소 시 반쪽 파일 정리) / `ConflictResolution` 덮어쓰기 정책
- `NavigationHistory` 뒤로/앞으로 / `DirectoryWatcher` 변경 감지 / `VolumeService` 볼륨·용량 / `TagService` Finder 태그 / `PermissionService` 권한 / `Workspace` 저장 레이아웃

### App 계층 핵심
- `AppModel`(@Observable, @MainActor): 두 `PaneModel`, 활성 패인, 파일 작업, 전송 진행(`TransferProgress`), 사이드바 데이터, 워크스페이스, 검색, 드롭 확인 등 전 상태의 허브.
- `PaneModel`: 패인 하나(경로·항목·선택·정렬·히스토리·가상목록). 설정 변경 시 `SettingsStore.onListingAffectingChange`로 재정렬/새로고침.
- `SettingsStore`(@Observable 싱글턴): UserDefaults 백킹 모든 설정. **`loaded` 플래그로 init 중 didSet side-effect 차단**(과거 재귀 초기화 크래시 방지 — 반드시 유지).
- `ShortcutStore`: 사용자 정의 단축키 31개(`AppCommand`, 메뉴에 즉시 반영).
  설정 > Shortcuts 탭은 `AppCommand.allCases`를 돌므로 **case만 추가하면 편집 UI에 자동 노출**된다.
  기본값은 Finder가 정의한 조합을 따르고(⌘I/⌘D/⌃⌘A/⌘Y/⌥⌘C/⌃⌘T), 기본 미지정은 `key: ""`로 둔다. `GlobalHotKeyManager`(Carbon 전역 핫키), `MenuBarController`(상태 아이콘/Dock), `LoginItemService`(SMAppService), `ThumbnailCache`(QLThumbnail), `QuickLookManager`(훑어보기).
- `L10n` + `L("key")`: 런타임 언어 전환(리소스 lproj 번들).

### UI 구조 (현재: 완전 네이티브 크롬)
- `ContentView` = `NavigationSplitView { SidebarView } detail: { detailPanes.toolbar{...} }` + `.searchable`.
- `SidebarView` = `List(selection:)` 네이티브 소스 리스트. 선택은 `SidebarTarget`(drive/favorite/recent)이고
  **활성 패인의 현재 경로에서 파생**된다(따라서 이미 선택된 행 재클릭도 안전). 태그·워크스페이스·이력 지우기는
  목적지가 아니라 동작이므로 태그를 달지 않아 선택되지 않는다.
- `detailPanes` = GeometryReader 안 ZStack: 좌/우 `PaneView` + `PreviewPane`, 센터·프리뷰 경계에 `ResizeDivider` **오버레이**(Table가 인접 디바이더 클릭을 가로채므로 반드시 오버레이로).
- `PaneView` = `Table`(컬럼 커스터마이즈 `TableColumnCustomization`) + `PathBar`(홈아이콘+브레드크럼) + 하단 상태바(선택 개수·크기·여유공간) + `PaneClickActivator`(빈 영역 클릭 활성화, 로컬 이벤트 모니터).

---

## 3. 구현된 기능 (시간순)

1. **v1 기본기** — 듀얼 패인, 사이드바(드라이브/즐겨찾기/최근/태그), QuickLook 프리뷰+메타, 복사·이동·삭제·생성·이름변경, 경로 점프, 숨김 토글, 단축키. 코어 단위 테스트.
2. **macOS 26 렌더링 수정** — NavigationSplit*/HSplitView 빈 화면 문제로 커스텀 레이아웃 채택(이후 다시 네이티브로 회귀).
3. **다국어** — 영어(기본)·한국어·일본어·독일어·스페인어, 런타임 전환.
4. **권한 온보딩** — 최초 실행 폴더/전체 디스크 접근 설정 시트.
5. **Finder식 컨텍스트 메뉴** — 열기/다음으로 열기/정보/압축/복제/가상본/훑어보기/복사·경로복사/태그/공유/터미널·에디터/Finder에서 보기 + 아이콘.
6. **사이드바 고도화** — 드라이브 용량·볼륨명·언마운트, 즐겨찾기 폴더 심볼·드래그 등록, 얼라이어스 표시(설정).
7. **탭형 설정 창(Phase 1)** — General/Appearance/Control/Sidebar/Search/Shortcuts/Advanced/About + `SettingsStore`.
8. **검색(Phase 2)** — 재귀 파일명/정규식, 결과를 가상 목록으로.
9. **워크스페이스(Phase 2)** — 저장된 좌우 레이아웃(⇧⌘S), 사이드바 표시·적용.
10. **세션 복원 / 로그인 실행 / 터미널·에디터 열기(Phase 2)**.
11. **썸네일(Phase 2)** — QuickLook 썸네일 비동기.
12. **단축키 편집기(Phase 2)** — 녹화·재설정, 메뉴 즉시 반영.
13. **Phase 3** — 폴더 용량 계산, 드롭 전 확인, 화살표 키 내비, 경로바 스타일, 작업 완료 사운드, .DS_Store 표시, 메뉴바 아이콘, Dock 숨김, 컨텍스트 메뉴 커스터마이즈, 전역 핫키(창 토글), 배치 리네임.
14. **듀얼 패인 UX** — 빈 영역 클릭 활성화, 선택 유지, 컬럼 헤더 커스터마이즈, 상태 바, **ForkLift식 복사/이동 진행 패널**(크로스 볼륨에서 바이트/항목 진행·취소).
15. **레이아웃/스타일** — 영역 경계 드래그 리사이즈(사이드바/센터/프리뷰) + **센터 마그넷**(놓을 때 중앙 근처 스냅), 부드러운 드래그(절대 변위 방식), 용량 자릿수(사이드바 2·패인 1), 사이드바 전체 높이 분리.
16. **완전 네이티브 크롬** — `NavigationSplitView` + 시스템 `.toolbar` + `.searchable`. macOS 26 Liquid Glass 자동 적용. (Liquid Glass 토글은 무의미해져 제거.)
17. **v0.1.0 이후** — 스페이스바 훑어보기, 외부 터미널·에디터 앱 지정, 사이드바 네이티브 선택,
    검색 결과 스트리밍 + 제외 폴더, 바이트 단위 복사 진행, 덮어쓰기 확인(둘 다 유지/바꾸기/건너뛰기).

---

## 4. 중요한 함정·결정 (반드시 숙지)

- **디바이더는 오버레이로**: 인라인 배치 시 인접 목록(`NSOutlineView`)이 마우스다운을 가로채 드래그가 안 된다. `ContentView.handle(at:)`처럼 ZStack 오버레이 + `.offset(x:)`로 배치.
- **리사이즈 떨림 방지**: 증분 델타를 레이아웃에 되먹이면 진동. `ResizeDivider`는 드래그 시작 `base` 스냅샷 + `.global` 좌표 절대 변위로 계산.
- **SettingsStore 재귀 크래시**: `@Observable` setter가 init 중 didSet을 실행 → 아직 생성 중인 `.shared` 재귀 접근으로 크래시. `loaded` 플래그로 side-effect 차단(현재 적용됨).
- **같은 볼륨 복사는 APFS clonefile로 즉시 완료** → 진행 패널이 안 뜬다(정상). 진행 UI는 크로스 볼륨에서 확인.
  `AppModel.transferOne`이 `VolumeService.isSameVolume`으로 갈라 같은 볼륨은 기존 빠른 경로,
  다른 볼륨만 `FileCopier`(진행 보고)를 쓴다. **이 분기를 없애면 복사가 느려진다.**
- **copyfile 콜백은 백그라운드 스레드에서 동기로 불린다** → 메인 액터 상태를 직접 못 본다.
  취소 플래그는 `TransferControl`(NSLock)로 주고받고, 진행 보고는 `progressStep`으로 솎아
  메인 액터 홉을 전체의 0.5% 간격(최소 4MiB)으로 제한한다.
- **검색 세대 카운터**: `searchTask.cancel()`만으로는 이전 검색의 늦은 배치가 새 결과에 섞인다.
  `AppModel.searchGeneration`을 캡처해 메인 액터에서 매번 대조한다.
- **크로스 볼륨 `.replace`는 임시 이름으로 먼저 복사한다**(`FileCopier.copy(from:into:resolution:)`).
  기존 항목을 먼저 치우면 복사가 중간에 실패했을 때 원본은 휴지통에, 새 복사본은 없는 상태가 된다.
  **순서를 바꾸지 말 것.**
- **훑어보기 패널이 키 창을 가져가므로 화살표가 패인에 닿지 않는다.**
  `QuickLookManager`가 `QLPreviewPanelDelegate.previewPanel(_:handle:)`에서 위/아래 화살표만
  원래 창으로 `sendEvent`해 되돌려 보낸다. 좌/우는 앱의 뒤로가기/열기라서 넘기지 않고,
  Esc도 넘기지 않아야 패널이 스스로 닫힌다. 선택이 바뀌면 `PaneView.onChange(of:)` →
  `AppModel.quickLookSelectionChanged` → `QuickLookManager.update`로 미리보기를 갱신한다.
- **스페이스바 훑어보기는 Table의 다중 단어 타입셀렉트와 충돌한다.** 선택이 있는 상태에서 스페이스를
  가로채므로 "my file" 같은 공백 포함 타이핑 검색이 끊긴다. Finder는 첫 타건일 때만 훑어보기를 여는데,
  그 타이밍 판별이 SwiftUI에서 어려워 설정(Control > Use Space for Quick Look)으로 끄게 해 두었다.
- **드롭 확인 + 덮어쓰기 확인이 둘 다 켜져 있으면 다이얼로그가 연달아 두 번 뜬다**(서로 다른 질문이라 의도된 동작).
- **덮어쓰기 정책은 copy/move에만 적용**. `duplicate`/`newFolder`/`newFile`/`makeAlias`/`compress`는
  항상 이름을 유일화하는 것이 본래 목적이므로 `resolution`을 넘기지 않는다.
- **GUI 검증 시 인스턴스가 하나인지 먼저 확인할 것.** `swift run`과 `build/MExplorer.app`이 동시에 떠 있으면
  키 입력은 앞선 창으로, 로그는 다른 프로세스로 가서 진단이 완전히 어긋난다(실제로 `sel=0` 오진을 유발했다).
  또 `swift run`은 번들이 아니라 UserDefaults 도메인이 `dev.jxpower.mexplorer`가 아닌 `MExplorer`다.
  AX로 검증할 때는 `System Events`의 `outline`/`AXStaticText` 값을 읽는 편이 스크린샷보다 정확하고 안전하다.
- **여러 섹션이 있는 List에서 `ForEach.onMove`는 쓰지 말 것.** 드롭 위치를 리스트 전체 기준으로
  계산해 삽입선이 엉뚱한 섹션(최근 항목 등)에 그려진다. 즐겨찾기 재정렬은 행마다
  `.draggable`/`.dropDestination`으로 직접 처리한다.
- **재정렬 드래그 payload는 URL이 아니라 경로 문자열이다.** URL로 끌면 패인의 드롭 대상이
  파일 드래그로 받아 즐겨찾기를 패인에 떨어뜨렸을 때 폴더가 복사된다. 타입으로 갈라 막았다.
  외부 폴더를 사이드바로 끌어 추가하는 기존 동작은 `URL` 타입이라 그대로 동작한다.
- **삽입선을 행 경계에 그리려면 `listRowInsets`를 비우고 여백을 내용에 직접 넣어야 한다.**
  기본 상태에서 `overlay(alignment: .top)`은 행이 아니라 내용(라벨) 기준이라 경계보다
  7.75pt 아래에 그려지고, offset으로 끌어올리면 행 밖으로 나가 잘려 아예 사라진다.
  (실측으로 확인: 선을 강제로 띄워 캡처한 뒤 파란 픽셀 행을 재는 방식이 눈대중보다 빠르고 정확하다.)
- **재정렬 의미는 "항상 대상 바로 앞"으로 통일했다.** 방향에 따라 앞/뒤가 달라지면
  삽입선을 어디 그려도 절반은 결과와 어긋난다. 대신 맨 끝 자리로는 끌 수 없다.
- **Commands 안에서는 `Menu`에 건 `.disabled`가 먹지 않는다.** 하위 항목마다 걸어야 실제로 비활성된다
  (메뉴바 Tags가 선택 없이도 눌리던 문제). AX로 `enabled` 속성을 읽으면 바로 확인된다.
- **Commands 본문은 관찰 중인 상태가 바뀔 때마다 통째로 재평가된다.** 선택이 바뀔 때마다
  LaunchServices 질의(`urlsForApplications`), 태그 xattr 읽기, 페이스트보드 조회가 전부 다시 돈다.
  각각 확장자별 캐시 / `selectionTags` / `changeCount` 비교로 막아 뒀고, 캐시 필드는
  `@ObservationIgnored`여야 한다(뷰 갱신 중 관찰 대상 쓰기 → 루프).
  `selectionTags`는 선택 변화뿐 아니라 **`toggleTag` 직후에도** 갱신해야 체크 표시가 어긋나지 않는다.
- **Edit 메뉴 기본 항목은 응답자 체인용이라 패인에 아무 동작도 하지 않는다.**
  `CommandGroup(replacing: .pasteboard)`로 Cut/Copy/Paste/Delete/Select All을 통째로 갈아끼웠다.
  `.pasteboard`에 *추가*하면 Select All이 두 개가 된다.
- **합성 키 입력으로 메뉴 단축키를 검증하려 하지 말 것.** 이번에 ⌘I/⌘Y/⌘A가 osascript로는
  발동하지 않아 버그로 의심했지만 실제 앱에서는 정상이었다(기존 ⇧⌘N은 같은 방식으로 발동해
  더 헷갈렸다). 메뉴 *등록* 검증은 AX의 `AXMenuItemCmdChar`/`AXMenuItemCmdModifiers` 전수 확인으로,
  키 *발동*은 사람이 직접 눌러 확인하는 편이 빠르다.
- **Orca 자동화 한계**: 합성 드래그는 이 앱에 닿지 않는다. CGEvent 마우스 클릭·키 입력은 닿는다
  (`scripts/gui-check/click.swift`, `osascript keystroke`) — 앱이 **프론트일 때만** 전달되고,
  `open` 시마다 창 위치가 바뀌니 좌표는 매번 스크린샷/AX로 재측정해야 한다. 드래그가 걸린 변경은
  사용자 확인이 필요하다.
- **NSTableView autosave는 열을 다 만든 *뒤에* 켜야 한다.** `autosaveName`/`autosaveTableColumns`를
  `addTableColumn` 전에 설정하면 AppKit이 빈 열 구성을 붙잡아, 사용자가 폭·순서를 바꿔도
  **조용히 저장되지 않는다.** 증상이 특이하다 — 키(`NSTableView Columns v3 <name>`)는 멀쩡히
  생기는데 안에 든 값이 항상 코드가 준 초기 폭 그대로다. `FileListView.makeNSView`는
  `attach(to:)`(열 생성) 다음에 autosave를 켠다. 검증은 눈대중 말고
  `defaults export dev.jxpower.mexplorer -` → `plistlib`로 폭을 직접 읽는다.
- **autosave가 복원한 정렬 설명자를 모델에 쓰지 말 것.** 정렬의 진실은 `PaneModel.sortOrder`이고
  autosave는 열 폭·순서·표시만 담당한다. 복원 콜백을 그대로 받으면 같은 autosave 이름
  (`pane.columns`)을 쓰는 두 패인 중 **한쪽(좌패인)만** 그 정렬로 바뀌어 좌우가 어긋난다(실측).
  `FileListController`는 `hasApplied` 플래그로 **첫 `apply` 전의**
  `sortDescriptorsDidChange`를 통째로 무시하고, 첫 `apply`가 모델의 정렬을 헤더에 다시 세운다.
  정렬을 세션 간에 기억하고 싶어지면 autosave가 아니라 `SettingsStore`에 패인별로 저장한다.
- **macOS 권한**: Downloads 등 보호 폴더는 셸 접근 불가 → Finder(osascript)로 우회. Orca Computer Use는 손쉬운 사용+화면 기록 권한 필요.
- **열려 있는 NSMenu(컨텍스트 메뉴)는 트래킹 루프가 메인 스레드를 잡고 있어 AppleEvent가 막힌다.**
  메뉴가 뜬 동안 `System Events`로 상태를 물으면(activate·UI 조회 등) 타임아웃(수십 초~120초)
  나거나 조용히 실패한다. 검증은 CGEvent로 우클릭 직후 곧바로 `screencapture`로 찍어서 확인하고,
  AX 조회는 메뉴를 Escape로 닫은 뒤에 한다.
- **패인 목록은 `NSOutlineView`다. SwiftUI `Table`/`List`로 되돌리지 말 것.** 실측:
  `Table` 셀의 TextField는 키보드 포커스를 못 받는다. `List`는 `.draggable`이 선택을 뗄 때까지
  미루고 더블클릭을 먹으며, `.onDrag`는 행 TapGesture를 죽이고, 클릭 비용이 항목 수에 비례한다
  (10k: 646ms). 자세한 조사는 `docs/superpowers/specs/2026-09-17-file-list-outline-view-design.md` 2장.
- **뷰를 다시 그리게 하는 일(활성 패인 전환 등)은 `super.mouseDown`이 돌아온 뒤에.** NSTableView는
  mouseDown 안에서 추적 루프를 돌려 mouseUp까지 다 처리한다. 그 전에 `activeSide`를 바꾸면
  두 패인을 담은 상위 뷰가 다시 그려지며 이번 클릭이 사라진다(좌우 번갈아 16회: 즉시 3회).
  같은 이유로 로컬 이벤트 모니터에는 mouseUp이 오지 않는다 — 서브클래스가 직접 받는다.
- **편집이 끝나면 목록을 first responder로 되돌릴 것**(`FileListController.finishEditing`).
- **키·클릭을 보내기 전에 패인이 스크래치 폴더를 보는지 확인할 것.** `session.left`가
  가리키던 폴더를 지우면 홈으로 폴백한다. `verify-list.sh`는 이 확인을 먼저 한다.
- **드래그 소스를 구현한 NSTableView는 선택 변경을 mouseUp까지 미룬다 — 눌린 행을 직접 먼저
  선택할 것.** 데이터소스가 `outlineView(_:pasteboardWriterForItem:)`를 구현하고 있으면
  NSTableView는 이 누름이 드래그의 시작인지 지켜보려고 **선택 자체를 mouseUp까지 미룬다.**
  하이라이트도 뗄 때서야 그려져 스펙의 "누르는 즉시 선택"이 깨진다. 최소 재현 앱으로 원인을
  좁혔다: 같은 구성에서 드래그 소스 메서드만 떼면 6/6 즉시, 두면 0/6 — `nil`을 돌려주거나
  `registerForDraggedTypes`/소스 마스크를 빼도 그대로다(AppKit은 `respondsToSelector` 여부만 본다).
  화면 플러시 문제가 **아니라** 선택 자체가 늦는 것이라 `displayIfNeeded`·`CATransaction.flush()`로는
  전혀 고쳐지지 않는다(실측 0/6). 해결: `FileOutlineView.mouseDown`이 `super` 호출 **전에**
  수식키 없는 단순 누름이면 눌린 행을 `selectRowIndexes`로 먼저 선택한다(0/6 → 6/6).
  이미 선택된 행은 건드리지 않는다 — 다중 선택을 끌기 시작하는 누름이 선택을 무너뜨린다.
  뷰 자기 선택만 바꾸는 것이라 위 "상위 뷰 재렌더는 `super.mouseDown` 뒤에" 규칙과 충돌하지 않는다.
- **`holdshot.sh`(hold-capture)의 판정은 믿어도 된다.** 앞선 세션이 "도구 한계"로 적어 둔
  `뗄 때만`은 **실제 제품 결함이었다**(바로 위 항목). hold 중 `status.swift`의 AX 상태를 물어
  "이미 선택이 바뀌었다"고 본 것이 오독이었다 — 상태 문자열이 직전 클릭의 값으로 남아 있어서다.
  실제로는 mouseDown 안에서 `outlineViewSelectionDidChange`가 **한 번도 불리지 않고** mouseUp
  시점에 불렸다(로그 타임스탬프로 확인: 1.5초 홀드 → +1.562초에 콜백). 판정의 기준은 화면 캡처이고,
  AX는 보조로만 쓴다. 구조·타이밍을 확인할 때는 파일에 타임스탬프를 찍는 임시 로그가 가장 확실하다.
- **`becomeFirstResponder`에서 활성 패인을 바꾸지 말 것 — AppKit이 `mouseDown`보다 먼저 부른다.**
  위의 "상위 뷰 재렌더는 `super.mouseDown` 뒤에" 규칙을 지켰다고 생각해도, 클릭으로 키보드
  포커스가 넘어오는 경로는 `becomeFirstResponder` → `onActivate` → `activeSide` 변경이
  **우리 `mouseDown`보다 앞서** 일어난다. 그러면 상위 SwiftUI 갱신이 걸려 있는 상태로 추적 루프에
  들어가고, 사전 선택으로 하이라이트를 그려 놔도 커밋이 mouseUp까지 밀린다 —
  비활성 패인 첫 클릭이 좌우 번갈아 **0/6**이었다. 여기서 헷갈리기 쉬운 것:
  `outlineViewSelectionDidChange`에서만 억제해도(0/6), `becomeFirstResponder`에서만 억제해도(0/4)
  낫지 않는다 — **둘 다** 막아야 6/6이 된다(남은 한쪽이 여전히 `activeSide`를 뒤집는다).
  화면 플러시로는 안 된다(사전 선택 직후 `displayIfNeeded`+`window.displayIfNeeded` 0/6,
  `CATransaction.flush()`까지 더해도 0/6). 지금 코드는 `FileOutlineView.isHandlingClick`
  플래그로 `mouseDown` 처리 중의 선택 변경을 표시하고, `activeSide` 전환과
  `model.selectionChanged`를 `clickFinished`(= `super.mouseDown` 복귀 후)로 미룬다.
  `pane.selection` 대입은 미루지 않는다 — `clickFinished`가 재클릭 이름 변경을 판정할 때 바로 읽는다.
  단, `becomeFirstResponder` 억제는 **이 뷰 안을 누른 왼쪽 버튼 누름일 때만** 한다
  (`isBecomingFirstResponderByClick`) — 헤더·스크롤러 클릭이나 Tab은 `mouseDown`이 오지 않아
  `clickFinished`가 없으므로, 거기서 미루면 패인이 영영 활성화되지 않는다.
- **10,000개 폴더의 클릭은 "즉시"가 아니다 — 그리고 원인은 목록 코드가 아니다(실측 2026-09-18).**
  클릭 → 선택이 화면·AX에 반영될 때까지 **중앙값 443 ms**(200개 폴더는 59 ms, 5회 측정,
  `scripts/gui-check/latency.swift`). hold-capture는 10k에서 `뗄 때만`이 나온다(5개 폴더는 `즉시`).
  **웨이브 이전 커밋(858b49b)도 443.8 ms로 똑같다 — 이번 재구축이 만든 퇴행이 아니다.**
  임시 타임스탬프 로그로 쪼갠 내역: `apply` 본체 **0.1 ms**(즉, 목록 동기화는 공짜),
  `clickFinished`의 `model.selectionChanged` **66 ms**, `PaneView.body` 평가 → `updateNSView`
  도달까지 **170 ms**가 두 번. 즉 비용은 SwiftUI 갱신 주기와 `AppModel.selectionChanged`
  (`selectedURLs`가 항목 수만큼 도는 O(N) 프로퍼티, Commands 본문 재평가)에 있다.
  **`items != lastItems` 값 비교를 리비전 카운터로 바꾸는 시도는 하지 말 것 — 이미 해 봤고 효과가 없다**
  (443 → 439 ms, 오차 범위). 배열 비교 자체가 0.001 ms다(같은 버퍼면 포인터 비교로 끝나고,
  최악인 다른 버퍼·같은 내용이어도 1.1 ms). 게다가 카운터로 바꾸면 DirectoryWatcher가 틱할 때마다
  내용이 같아도 `reloadData()`가 돌아 손해다. 손을 대려면 `selectedURLs`와 Commands 재평가부터.
- **패인은 열 헤더를 눌러도 활성화되지 않는다**(스크롤 여부와 무관, 실측). 헤더 클릭은 정렬만 바꾸고
  `becomeFirstResponder`를 거치지 않아 `onActivate`가 아예 불리지 않는다. 그래서
  `isBecomingFirstResponderByClick`이 `bounds`든 `visibleRect`든 헤더 경로의 겉보기 동작은 같다
  (`visibleRect`가 의도에 맞아 그대로 두었다). 헤더 클릭으로도 패인을 활성화하고 싶으면
  `NSTableHeaderView` 클릭을 따로 받아야 한다 — 지금은 그런 장치가 없다.
- **화면이 잠겨 있으면 GUI 검증을 아예 할 수 없고, 증상이 앱 크래시처럼 보인다.**
  프로세스는 살아 있는데 `System Events`의 `count of windows`가 **0**이고,
  `screencapture -R`은 `could not create image from rect`로 실패하며, stderr는 비어 있다.
  크래시 리포트를 뒤지기 전에 **먼저 잠금 상태를 확인할 것**:
  `ioreg -n Root -d1 -a | grep -A1 CGSSessionScreenIsLocked` → `<true/>`면 잠긴 것이다.
  (합성 클릭·키는 잠금 화면으로 가고 AX 트리도 안 보인다. 사람이 풀어 주는 수밖에 없다.)
- **클릭 지연을 잴 때는 `latency.swift`를 쓸 것**(`scripts/gui-check/`). 행 좌표를 `AXChildren`
  전체 열거가 아니라 범위 조회로 앞 12개만 읽고, 첫 행 이름이 기대 접두사가 아니면 클릭하지
  않고 멈춘다. 10,000행에서 children을 통째로 열거하면 측정 전에 수십 초를 버린다.
- **`verify-list.sh`를 앱 빌드·실행 직후 연달아 돌리지 말 것.** 고정 `sleep`으로 짜여 있어
  머신이 바쁘면 3)~5)가 한 단계씩 늦게 찍힌다(이름 변경 결과가 다음 단계의 `ls`에 나타난다).
  사이에 몇 초 쉬고 돌리면 재현되지 않는다(4회 중 1회 어긋남).
- **`open build/MExplorer.app`은 이미 떠 있는 인스턴스를 활성화할 뿐 새 번들을 띄우지 않는다.**
  방금 빌드한 것을 보고 있다고 믿게 되는데 실제로는 옛 프로세스다. 실측: 번들을 다시 만들고
  `open` 해도 프로세스 수가 1로 그대로였고 정보 창은 옛 빌드 번호를 보여 줬다.
  **띄우기 전에 반드시 인스턴스를 0개로 만들 것** — `osascript -e 'tell application "MExplorer" to quit'`
  뒤에 0이 될 때까지 폴링하고, 안 죽으면 `pkill -x MExplorer`. `test-build.sh --open`이 이걸
  막아 준다(인스턴스가 1개 이상이면 중단). 다만 System Events 자동화 권한이 없으면 개수를
  읽지 못하므로 `unknown`으로 보고하고 `--open`을 거부한다 — 권한이 없는 환경에서는 손으로 확인할 것.
- **System Events의 `entire contents`는 이 앱의 SwiftUI 창에서 빈 결과를 준다.** 설정 창의
  `AXStaticText`를 읽으려 했더니 `entire contents`도, `every static text of group 1`도 아무것도
  못 찾았다(창 이름만 나온다). AppleScript 핸들러로 재귀하려 해도 `class of`가 구문 오류가 된다.
  **AX API를 직접 쓰는 Swift 도구로 재귀할 것** — `scripts/gui-check/status.swift`가 그 방식이고,
  `AXUIElementCopyAttributeValue`로 `AXChildren`을 따라 내려가면 정상적으로 읽힌다.
- **이름 검사는 Core `FileOperations.rename`에 있다 — 앱 계층의 빈 이름 가드만으로는 부족했다.**
  편집을 시작하면 Finder처럼 확장자 앞부분만 선택되므로, Delete → Return이면 새 이름이 빈 문자열이 아니라
  `.txt`다. 점 파일은 `DirectoryLister`의 `.skipsHiddenFiles`에 걸려 목록에서 사라지고 휴지통에도 없어
  "완전 삭제"로 보고됐다(사용자 보고, 실측 재현). `renameProblem`이 빈 이름·`.`·`..`·`/`(다른 폴더로의
  이동이 된다)를 거부하고, 보이던 항목의 점 이름은 `rename(allowHidden: true)`일 때만 통과한다.
  앱은 `AppModel.confirmHiddenRename`에서 확인을 받은 뒤에만 `allowHidden`을 준다(`.env` 만들기).
  일괄 변경은 `renameAll`이 먼저 전부 검사하고 점 이름도 거부한다. 메시지는 `runOperation`이 메인 액터에서 번역한다.
- **확인 창의 Return이 "진행"이면 위 보호가 무력해진다.** Delete → Return 뒤 반사적으로 Return을 한 번 더
  치면 SwiftUI `confirmationDialog`의 기본 버튼("이 이름 사용")이 눌려 그대로 숨겨졌다(실측). 기본 버튼을
  고를 수 없어 NSAlert로 바꿨다. 그런데 NSAlert는 "Cancel" 제목 버튼에 Return 대신 **Escape**를 줘서
  Return이 아무 일도 안 했다. 그래서 취소 버튼 `keyEquivalent = "\r"`로 Return을 걸고, Escape는 창이 떠 있는
  동안만 로컬 이벤트 모니터로 가로채 취소로 보낸다(버튼 하나에 키 하나).
- **폴더 펼치기는 모델에 보내는 요청이다.** `shouldExpandItem`/`shouldCollapseItem`은 false를 돌려주고
  다음 턴에 `PaneModel.expand/collapse`를 부른다. 뷰는 `apply` → `syncExpansion`에서 모델을 따라간다.
  뷰가 스스로 펼치게 두면 자식을 아직 안 읽은 상태로 0개를 펼치고, 펼침의 진실이 둘로 갈린다.
  동기화 중(`isSyncing`)에는 true — 거기서 막으면 `expandItem`이 먹지 않는다.
- **`FileOutlineView.frameOfCell`/`frameOfOutlineCell` 재정의를 지우지 말 것.** AppKit 기본은 펼칠 수 있는
  행만 삼각형 폭만큼 셀을 더 밀어 폴더·파일 아이콘이 어긋나고 이름 열 헤더 정렬(`NameHeaderCell`)도 깨진다.
  재정의는 단계만큼만 밀고(16pt), 삼각형은 안쪽 여백(18pt) 안 아이콘 왼쪽에 둔다.
- **`URL.deletingLastPathComponent()`는 끝에 `/`를 붙인다.** `/r/a`의 부모가 `file:///r/`가 되어
  `URL(fileURLWithPath: "/r")`와 `==`가 거짓이다. 폴더 비교는 `pathComponents`로 한다(`FileTree`).
- **⌥ 재귀 펼치기는 폴더 200개에서 멈춘다**(`PaneModel.recursiveExpansionLimit`). 펼친 폴더마다
  `DirectoryWatcher`가 파일 디스크립터를 하나 쥐고 내용을 동기로 읽는다 — 홈 폴더에서 끝까지 펼치면 멈춘다.
- **작업 대상은 조상이 함께 선택된 항목을 뺀다**(`FileTree.removingDescendants`). `PaneModel.selectedURLs`,
  컨텍스트 메뉴(`contextMenuProvider`), 드래그(`pasteboardWriterForItem`) 세 곳이다. 메뉴의 압축·복제·복사는
  `selectedURLs`를 거치지 않고 메뉴가 받은 목록을 그대로 쓰므로 따로 걸러야 한다.
- **copyfile 콜백은 오류 단계(`COPYFILE_ERR`)에서 `COPYFILE_CONTINUE`를 돌려주면 실패한 쓰기를 재시도한다.**
  가득 찬 볼륨에서 write 실패 → syslog → 재시도를 끝없이 돌며 멈췄다(실측, `sample`로 확인). `FileCopier`는
  그 단계에서 errno를 적어 두고 `COPYFILE_QUIT` — 그만두면 copyfile이 errno를 `ECANCELED`로 바꾸므로 원인은
  콜백에서 잡아야 한다. 회귀 테스트는 4MB 디스크 이미지로 재현한다(`hdiutil`이 없으면 건너뜀).
- **드래그 소스 마스크에 `.generic`을 빼지 말 것.** ⌘를 누르면 AppKit이 드래그 마스크를 `.generic`으로
  좁힌다 — 소스 마스크가 `[.copy, .move]`뿐이면 교집합이 비어 ⌘ 드래그가 통째로 거부된다.
- **복사/이동 판정은 `dragOperation` 한 곳에서.** `validateDrop`(커서 표시)과 `acceptDrop`(실행)이 같은 함수를
  쓴다 — 둘이 다르면 `+` 없는 커서로 놓았는데 복사되는 식으로 어긋난다. `validateDrop`은 매 프레임 불리므로
  URL은 pasteboard `changeCount`로 캐시한다.
- **이동·복사 대기열: 취소는 현재 작업만, 대기 중인 것은 ×로 뺀다.** 대상 폴더 쓰기 가능 여부는 작업 시작 전에
  한 번 본다(항목마다 같은 오류를 쌓지 않게). 실패 보고 알림은 덮어쓰지 않고 잇는다(`appendAlert`).
- **합성 클릭이 mouseUp을 잃으면 메인 스레드가 NSTableView 추적 루프에 갇힌다.** 그 사이 백그라운드 작업의
  `MainActor.run`도 기다리고, 키 입력(⌘A 등)도 처리되지 않아 "선택이 하나뿐인 채로 실행"처럼 엉뚱한 결과가
  난다. 앱을 띄운 직후 첫 클릭에서 잘 생긴다. 클릭마다 `status`로 선택을 확인하고, 갇혔으면
  `click <x> <y> 1 up`으로 mouseUp만 보내 풀 수 있다(`sample <pid>`에 `FileOutlineView.mouseDown`이 보이면 갇힌 것).
- **편집을 끝낸 클릭이 "재클릭 → 편집"으로 다시 열지 않게 한다.** 글자 밖을 누르면 AppKit이 목록의 `mouseDown`에
  오기 **전에** 편집을 끝내 버려(실측), mouseDown 시점에 "편집 중인가"를 보면 이미 거짓이라 0.45초 뒤 편집이 다시
  열렸다. 컨트롤러가 편집을 끝낸 마우스 이벤트를 기억하고(`editEndedByEvent`), `FileOutlineView`는 같은 이벤트인지로
  판정한다(`clickEndsNameEditing`). 아직 편집 중이면 `makeFirstResponder(self)`로 끝낸다.
- **이름 입력 칸은 이름 열 끝까지 걸쳐 있다.** 이름 뒤 빈 곳도 칸 안이라 커서만 옮겨지고 편집이 끝나지 않았다.
  `FileNameCell.hitTest`가 편집 중 글자 끝(+8pt)보다 오른쪽 클릭을 셀(→ 목록)로 돌린다. 글자 안 클릭은 그대로 필드.
- **드래그 소스 마스크는 앱 안/밖이 다르다.** 안(`forLocal: true`)은 `[.copy, .move, .generic]`, 밖은 `.copy`만.
  밖으로 이동을 허락하면 Finder가 같은 볼륨에서 원본을 옮겨 버린다(사용자 결정: 밖으로는 복사).
- **System Events의 `every UI element of sheet 1`로 확인 창을 읽을 수 있다.** 이름 편집 확인 창은 창의 `AXSheet`로
  잡히고, 버튼은 `click button "…" of sheet 1 of front window`로 누를 수 있다. 확인 창을 닫은 직후 곧바로
  다음 클릭·키를 보내면 먹히지 않을 때가 있으니 1~2초 쉬고 보낼 것.

---

## 5. 다음 작업 후보 (미구현/개선)
- **설정 탭 제목이 번역되지 않는다.** `General/Appearance/Control/Sidebar/Search/Shortcuts/Advanced/About`,
  `Keep Folders on Top`, `Shortcut` 키가 `.lproj`에 없어 4개 언어에서 영어로 뜬다(키 텍스트 폴백). 10줄이면 해결.
- 큰 폴더를 옮길 때 `performTransfer`가 시작 전에 `FolderSize.calculate`로 전체를 먼저 훑어 0%에서 멈춘 듯 보인다.
  총량을 점진적으로 갱신하거나 먼저 항목 수만으로 시작하는 방식 검토.
- 덮어쓰기 확인이 "전체에 같은 정책" 방식이다. 항목별로 묻고 싶으면 백그라운드 작업에 continuation 배관이 필요.
- Inspector(프리뷰) 섹션 재정렬·표시 토글, Vim 모드, Finder 즐겨찾기 동기화(FDA).

---

## 6. 버전 관리 · 파이프라인

### 버전의 유일한 출처는 루트 `VERSION`
한 줄짜리 `x.y.z` 파일이다. 여기서 두 곳이 파생된다. **둘 다 손으로 고치지 말 것.**

| 파생물 | 만드는 것 | 쓰이는 때 |
|---|---|---|
| `Sources/MExplorer/Generated/Version.swift` | `set-version.sh` | 번들이 없는 `swift run` 실행 |
| `build/MExplorer.app/Contents/Info.plist` | `make-app.sh` | 앱 번들 실행 |

`Version.swift`는 **생성물이지만 커밋한다.** `Sources/` 아래라 gitignore 대상이 아니고,
새로 클론한 사람이 `set-version.sh`를 먼저 돌리지 않아도 빌드되어야 하기 때문이다.
`VERSION`과 어긋나면 `check-version.sh`가 잡는다.

`VERSION`은 **마지막으로 태그한 버전**을 담는다. 미출시 작업은 그 위에 `CHANGELOG.md`의
`[Unreleased]`로 쌓인다. 그래서 개발 중 테스트판은 `0.2.0 (3) · test a1b2c3d`처럼
빌드 번호와 커밋 해시로 구분된다. 정식판은 `0.2.0 (1)`이다.

### 빌드 번호는 커밋 수가 아니라 빌드 횟수다
루트 `BUILD_NUMBER`에 `<버전> <번호>` 한 줄로 있고 `make-app.sh`가 빌드할 때마다 하나 올린다.
같은 커밋에서 두 번 빌드하면 번호도 두 번 오른다. **버전이 바뀌면 1부터 다시 센다**
(`0.2.0 (3)` → 버전 올림 → `0.3.0 (1)`). 저장된 버전과 현재 `VERSION`을 비교해 판정하므로
`VERSION`을 손으로 고쳐도 알아서 맞는다.

- 읽기만 할 때는 `current_build`, 올릴 때는 `next_build`다. **표시용으로 `next_build`를
  부르지 말 것** — 아무것도 빌드하지 않고 번호만 뛴다. `check-version.sh`와 `release.sh --dry-run`은
  `current_build`를 쓴다.
- `BUILD_NUMBER`는 **커밋하지 않는다**(.gitignore). 빌드할 때마다 트리가 더러워지면
  `release.sh`의 깨끗한 트리 검사와 `test-build.sh --confirm`이 매번 걸린다.
  대신 번호는 이 기계에만 있고 **태그에서 다시 빌드하면 달라진다.** 어느 커밋에서 나온
  배포물인지는 `MEGitCommit`이 계속 알려 주므로 추적성은 그대로다.
- `check-version.sh`는 빌드 번호를 **표시만 하고 검사하지 않는다.** 기계마다 다른 값이라
  견줄 기준이 없다.

번들 ID는 채널과 무관하게 `dev.jxpower.mexplorer` 하나다. 채널마다 바꾸면 UserDefaults
도메인이 갈라져 `defaults read dev.jxpower.mexplorer <key>` 진단이 어긋난다.

### 파이프라인 3종

```bash
./scripts/test-build.sh                      # 테스트판: 검증만
./scripts/test-build.sh --open               # 검증 후 앱 실행 (인스턴스 0개일 때만)
./scripts/test-build.sh --confirm "메시지"    # 전부 통과하면 커밋으로 확정
./scripts/release.sh minor --dry-run         # 정식판: 통과 여부만
./scripts/release.sh 0.2.0                   # 정식판: 버전·CHANGELOG 확정 → 번들 → 커밋 → 태그
./scripts/set-version.sh 0.2.0               # 버전 표시 갱신 (인자 없으면 파생물만 재생성)
./scripts/check-version.sh                   # VERSION·Version.swift·Info.plist·CHANGELOG·태그 일치
./scripts/check-l10n.py                      # 5개 언어 키 동기화
```

- **테스트판**은 실행 중인 인스턴스 확인 → 빌드 → 테스트 → 다국어 키 → 버전 → 테스트 번들 →
  번들 버전 순서로 돌고, **전부 통과해야만** `--confirm`의 커밋에 닿는다.
- **정식판**은 무거운 검증을 파일을 고치기 **전에** 돌린다. 실패해도 작업 트리가 그대로 남는다.
  도중 실패 시 되돌리는 명령을 출력한다(커밋 전후로 안내가 다르다).
- **정식 번들은 커밋·태그가 끝난 뒤에 만든다.** 먼저 만들면 번들에 직전 커밋 해시가 `-dirty`로
  박혀 태그가 가리키는 커밋과 달라진다. 0.2.0에서 실제로 그렇게 나갔다 —
  번들은 `f2dce57-dirty`, 태그 `v0.2.0`은 `3e90c9f`. 배포물이 어느 커밋에도 대응하지 않게 된다.
  순서를 되돌리지 말 것.
- **행의 좌우 여백은 `FileRowView`가 직접 그린다. `NSTableView.Style.inset`으로 되지 않는다.**
  `style = .inset`을 넣으면 `effectiveStyle`까지 `.inset`(2)으로 바뀌는데 화면은 그대로였다 —
  교차 줄무늬도 선택 강조도 전폭으로 그려졌다(픽셀 실측). 그래서 `style`은 `.plain`으로 두고
  `usesAlternatingRowBackgroundColors`를 **끈 뒤** `FileRowView.drawBackground`/`drawSelection`에서
  좌우 8pt 여백을 두고 그린다.
  - **`cornerRadius`는 0(직각)이고 그게 의도한 값이다.** 한때 5pt로 둥글게 했다가 되돌렸다.
    여백은 그대로 두고 모서리만 되돌린 것이니 이 상수만 바꾸면 다시 둥글어진다.
    직각 실측: 선택 행이 모든 y에서 좌 436·우 1593으로 동일.
  - 줄무늬 여부는 **저장하지 말 것.** 행 번호는 정렬·스크롤로 계속 바뀌고 행 뷰는 재사용된다.
    그릴 때마다 `table.row(for: self)`로 묻는다.
  - 창이 좁아 열이 넘치면 행 뷰가 클립 뷰보다 넓어져 **오른쪽 라운드가 화면 밖으로 나간다.**
    좁은 창에서 "왼쪽만 여백이 있다"로 보이는 것은 이 때문이지 그리기 버그가 아니다.
  - 행 **안쪽** 왼쪽 여백은 `FileRowView.contentLeadingInset`(18pt)이고 `FileNameCell`의 아이콘
    선행 제약이 그 값을 쓴다. 테이블 좌표 기준이라 `horizontalInset`(8pt)을 포함한 값이다 —
    이보다 작게 두면 아이콘이 둥근 줄무늬 밖으로 삐져나온다(예전 2pt가 그랬다).
    Finder 실측도 줄무늬 시작에서 아이콘까지 18pt였다.
  - 내용을 들여쓰면 **이름 열 헤더만 왼쪽에 남아 어긋난다.** `NameHeaderCell`이 같은 만큼
    제목을 밀어 맞춘다(헤더가 이미 갖고 있는 기본 여백 4pt는 빼고 민다). 이름 열에만 붙인다.
- **Scene은 `Window`다. `WindowGroup`으로 되돌리지 말 것.** 창이 둘 생기면 하나의 `AppModel`을
  두 창이 함께 밀어 상태가 엉킨다. `Window`면 두 번째 창을 만들 방법이 없다(File 메뉴에
  New Window가 아예 없다).
- **`Window` Scene은 마지막 창을 닫으면 앱을 종료시킨다.** `WindowGroup`은 창 0개로 살아 있었다.
  종료되면 Dock 아이콘을 누를 때마다 앱이 새로 떠서 매번 새 창이 되고 하던 상태가 사라진다 —
  고치려던 증상 그대로다. `AppDelegate.applicationShouldTerminateAfterLastWindowClosed`가
  `false`를 돌려주어 막고 있다. 지우지 말 것. 실측: 지웠을 때 ⌘W 뒤 PID가 80226→80497로 바뀌었다.
- **창을 닫으면 NSWindow가 사라지므로 `NSApp.windows`로 되살릴 수 없다.** 전역 핫키와 메뉴바의
  "Show MExplorer"가 조용히 아무 일도 안 하게 된다. `MainWindowPresenter`가 창이 있으면 앞으로
  가져오고 없으면 SwiftUI `openWindow(id:)`로 다시 연다. 그 클로저는 `ContentView`가 살아 있는
  동안 심어 둔다 — 뷰가 사라진 뒤에도 유효하다(3회 닫기·열기로 확인).
- **같은 번들 ID라도 경로가 다르면 macOS는 두 사본을 동시에 띄운다.** `/Applications/MExplorer.app`과
  저장소의 `build/MExplorer.app`이 함께 돌던 것이 실제 사례다. 쓰는 사람에게는 아이콘을 눌렀는데
  창이 또 뜬 것으로 보인다. `SingleInstanceGuard`가 앱 `init()` 맨 앞에서 막는다.
  `swift run`은 번들 ID가 없어 그냥 통과한다(개발 실행까지 막으면 고칠 수가 없다).
- **`open -a`로는 Dock 타일 클릭을 재현할 수 없다.** 경로를 매번 새로 해석하므로 낡은 타일
  기록으로 뜨는 경우를 못 만든다. 이 버그를 쫓을 때 가설 두 개를 여기에 버렸다.
  인스턴스가 몇 개인지는 `ps -Ao pid,lstart,command | grep MExplorer`로 **프로세스 표를 직접 볼 것.**
- **빌드 카운터 파일을 `BUILD`로 두지 말 것.** macOS 파일 시스템은 기본이 대소문자 구분
  없음이라 루트의 `build/` 디렉토리와 같은 이름이 된다. `echo x > BUILD`가
  `is a directory`로 실패하고 `ls BUILD/`는 `build/`를 보여 준다. 그래서 `BUILD_NUMBER`다.
- **정식판은 push하지 않는다.** GitHub 릴리스도 만들지 않고 공증(notarization)도 하지 않는다
  (ad-hoc 서명 그대로). 마지막에 `git push --follow-tags` 명령만 출력한다.
- CHANGELOG의 `[Unreleased]` → `[x.y.z]` 변환은 `bump-changelog.py`가 한다. 릴리스 링크 각주의
  URL은 git 원격에서 끌어온다. `[Unreleased]`가 비어 있으면 릴리스를 막는다.

### 관례
- `v0.1.0` 태그 = 커밋 `ded4229`(네이티브 크롬 + 토글 정리 시점). 이후 기능/수정은 `CHANGELOG.md`에 기록.
- 커밋 메시지는 한국어 요약 + `Co-Authored-By: Claude` 유지.
