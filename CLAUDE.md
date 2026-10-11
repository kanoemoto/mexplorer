# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

macOS 전용 ForkLift 스타일 듀얼 패인 파일 관리자. Swift 6 / SwiftUI / macOS 14+ (개발·테스트는 macOS 26).

## 명령어

```bash
swift build                                   # 개발 빌드
swift test                                    # 코어 단위 테스트 (현재 120개)
swift test --filter FileCopierTests           # 클래스 하나만
swift test --filter FileCopierTests/testCopiesFileContents   # 테스트 하나만
swift run MExplorer                           # 개발 실행
./scripts/make-app.sh                         # release → build/MExplorer.app (+ad-hoc 서명, 아이콘)
./scripts/make-icon.sh                        # Assets/AppIcon.png(1024²) → .icns 만 따로
open build/MExplorer.app
```

파이프라인 3종 (자세한 내용은 `HANDOFF.md` 6장):

```bash
./scripts/test-build.sh                       # 테스트판 검증 (인스턴스·빌드·테스트·다국어·버전·번들)
./scripts/test-build.sh --confirm "메시지"     # 전부 통과하면 커밋으로 확정
./scripts/release.sh <x.y.z|major|minor|patch> [--dry-run]   # 정식판 (push는 하지 않는다)
./scripts/set-version.sh [x.y.z|major|minor|patch]           # 버전 표시 갱신
./scripts/check-version.sh                    # VERSION·Version.swift·Info.plist·CHANGELOG·태그 일치
./scripts/check-l10n.py                       # 5개 언어 키 동기화
```

**버전은 루트 `VERSION` 한 곳에서만 온다.** `Info.plist`와 `Sources/MExplorer/Generated/Version.swift`는
파생물이니 손으로 고치지 말고 `set-version.sh`를 돌릴 것. `Version.swift`는 생성물이지만 커밋한다.

설정값 확인·초기화: `defaults read|delete dev.jxpower.mexplorer <key>` (번들 ID `dev.jxpower.mexplorer`).
**`swift run`은 번들이 아니라 UserDefaults 도메인이 `MExplorer`다** — `dev.jxpower.mexplorer`가 아니다.

5개 언어 키 동기화 점검(새 `L()` 키를 추가했으면 반드시): `./scripts/check-l10n.py`
— `test-build.sh`와 `release.sh`가 이 검사를 자동으로 돌린다.

## 아키텍처

**2개 타깃으로 나뉜 이유가 곧 작업 규칙이다.**

- `Sources/MExplorerCore/` — UI 비의존 순수 로직. **테스트 타깃이 여기밖에 없다.**
- `Sources/MExplorer/` — SwiftUI 앱. 테스트가 없다.

그래서 **검증하고 싶은 로직은 Core에 순수 함수로 넣어야 한다.** 앱 계층에 두면 확인할 방법이 없다.
인덱스 계산·충돌 판정·경로 처리 같은 것이 Core로 가고, 앱 계층은 그 호출과 표시만 맡는다.

### 상태 허브

- `AppModel` (`@Observable @MainActor`) — 두 개의 `PaneModel`, 활성 패인, 파일 작업, 전송 진행,
  사이드바 데이터, 워크스페이스, 검색, 시트/알림 등 전 상태의 단일 허브. 뷰는 여기만 본다.
- `PaneModel` — 패인 하나(경로·항목·선택·정렬·히스토리). **`virtualTitle != nil`이면 실제 디렉토리가
  아니라 검색/태그 결과다.** 복사·이동 대상, 새로고침, 즐겨찾기 추가 등은 이 상태를 먼저 걸러야 한다.
- `SettingsStore` / `ShortcutStore` — `@Observable` 싱글턴. UserDefaults 백킹.

### 확장 지점

- **단축키**: `AppCommand`에 case + `titleKey` + `defaultBinding`만 추가하면
  설정 > Shortcuts 편집기(`allCases` 순회)에 자동으로 나타난다. 기본값 없음은 `key: ""`.
- **컨텍스트 메뉴 항목 표시 토글**: `ContextMenuItem` enum.
- **언어**: `L("key")` + `Sources/MExplorer/Resources/{en,ko,ja,de,es}.lproj/Localizable.strings`.
  키가 없으면 조용히 키 문자열로 폴백하므로 누락이 드러나지 않는다.
- **목록 열**: Core `PaneColumn`에 case 추가 + `FileListController.text(for:item:)`에 표시 추가.

## 반드시 지켜야 할 것

`HANDOFF.md` 4장에 함정 목록이 정리되어 있다. **새 세션에서 먼저 읽을 것.** 그중 즉시 발을 잡는 것들:

- **`SettingsStore.loaded` 플래그를 제거하지 말 것.** `@Observable` setter가 init 중 didSet을 실행해
  아직 생성 중인 `.shared`에 재귀 접근 → 크래시. 새 설정의 didSet이 다른 싱글턴을 건드리면 `if loaded`로 감싼다.
- **같은 볼륨 복사/이동의 빠른 경로를 없애지 말 것.** `AppModel.transferOne`이 `VolumeService.isSameVolume`으로
  갈라 같은 볼륨은 APFS clonefile/rename(즉시 완료), 다른 볼륨만 `FileCopier`(바이트 진행)를 쓴다.
  진행 패널이 같은 볼륨에서 안 뜨는 건 정상이다.
- **크로스 볼륨 `.replace`는 임시 이름으로 먼저 복사한 뒤 기존 항목을 치운다.** 순서를 바꾸면
  복사 실패 시 원본은 휴지통에, 새 복사본은 없는 상태가 된다.
- **패인 리사이즈 디바이더는 ZStack 오버레이로 둘 것.** 인라인 배치하면 인접 목록(`NSOutlineView`)이
  마우스다운을 가로채 드래그가 안 된다.
- **패인 목록을 `Table`/`List`로 되돌리지 말 것.** 지금은 `NSOutlineView`를 직접 감싼
  `FileListController`다 — `Table` 셀은 TextField가 키보드 포커스를 못 받고, `List`는 드래그·더블클릭·
  클릭 비용에서 각각 문제가 있었다(근거: `HANDOFF.md` 4장).
- **뷰를 다시 그리게 하는 일(활성 패인 전환 등)은 `super.mouseDown`이 돌아온 뒤에 할 것.** NSTableView는
  mouseDown 안에서 추적 루프를 돌려 mouseUp까지 처리하므로, 그 전에 상위 뷰를 다시 그리면 클릭이 사라진다.
- **섹션이 여러 개인 `List`에서 `ForEach.onMove` 금지.** 드롭 위치를 리스트 전체 기준으로 계산해
  삽입선이 엉뚱한 섹션에 그려진다.
- **덮어쓰기 정책(`ConflictResolution`)은 copy/move에만.** `duplicate`/`newFolder`/`newFile`/
  `makeAlias`/`compress`는 항상 이름을 유일화하는 것이 본래 목적이다.

## GUI 검증

`swift test`는 앱 계층을 전혀 덮지 않는다. UI 변경은 다음 순서로 확인한다.

1. **인스턴스가 하나인지 먼저 확인.** `swift run`과 `build/MExplorer.app`이 동시에 떠 있으면
   키 입력은 앞선 창으로, 로그는 다른 프로세스로 가서 진단이 완전히 어긋난다.
   `osascript -e 'tell application "System Events" to return (count of (every process whose name is "MExplorer"))'`
2. **구조·상태 확인은 접근성 API로.** System Events로 `outline`의 행, `AXStaticText` 값,
   메뉴의 `AXMenuItemCmdChar`/`AXMenuItemCmdModifiers`를 읽는 편이 스크린샷 판독보다 정확하다.
3. **픽셀 위치는 실측한다.** 요소를 강제로 띄워 좁은 영역만 `screencapture -R`로 찍고
   해당 색 픽셀의 행을 세면 눈대중보다 빠르고 정확하다.
4. **합성 입력의 한계.** 드래그는 이 앱에 전달되지 않는다. CGEvent 클릭·키 입력은 전달된다 —
   `scripts/gui-check/verify-list.sh`가 그 방식으로 목록 동작을 돌린다. 드래그는 사용자에게 확인을 요청한다.

## 관례

- 주석·문서·커밋 메시지는 한국어. 커밋은 `Co-Authored-By: Claude ...` 유지.
- 변경은 `CHANGELOG.md`의 `[Unreleased]`에 기록한다. 미출시 항목을 다시 손볼 때는
  "옮겼다 → 다시 다듬었다"로 줄을 늘리지 말고 **최종 모습 한 줄**로 고쳐 쓴다.
- 새로 알게 된 함정은 `HANDOFF.md` 4장에 추가한다.
- `v0.1.0` 태그 = 네이티브 크롬 전환 시점.
