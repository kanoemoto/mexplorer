# MExplorer 인수인계 문서

macOS 전용 ForkLift 스타일 듀얼 패인 파일 관리자. Swift 6.3 / SwiftUI / macOS 14+ (개발·테스트는 macOS 26 Tahoe).
이 문서는 **새 세션에서 구현을 이어갈 때** 필요한 맥락을 담는다.

---

## 1. 빌드 · 실행 · 테스트

```bash
swift build                 # 개발 빌드
swift test                  # 코어 로직 단위 테스트 (현재 47개, 전부 통과)
swift run MExplorer         # 개발 실행
./scripts/make-app.sh       # release 빌드 → build/MExplorer.app 번들 생성(+ad-hoc 서명)
open build/MExplorer.app    # 앱 실행
```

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
- `FileSearchService` 재귀 파일명/정규식 검색(취소 가능) / `FolderSize` 재귀 용량 / `BatchRename` 일괄 이름변경
- `NavigationHistory` 뒤로/앞으로 / `DirectoryWatcher` 변경 감지 / `VolumeService` 볼륨·용량 / `TagService` Finder 태그 / `PermissionService` 권한 / `Workspace` 저장 레이아웃

### App 계층 핵심
- `AppModel`(@Observable, @MainActor): 두 `PaneModel`, 활성 패인, 파일 작업, 전송 진행(`TransferProgress`), 사이드바 데이터, 워크스페이스, 검색, 드롭 확인 등 전 상태의 허브.
- `PaneModel`: 패인 하나(경로·항목·선택·정렬·히스토리·가상목록). 설정 변경 시 `SettingsStore.onListingAffectingChange`로 재정렬/새로고침.
- `SettingsStore`(@Observable 싱글턴): UserDefaults 백킹 모든 설정. **`loaded` 플래그로 init 중 didSet side-effect 차단**(과거 재귀 초기화 크래시 방지 — 반드시 유지).
- `ShortcutStore`: 사용자 정의 단축키(메뉴에 즉시 반영). `GlobalHotKeyManager`(Carbon 전역 핫키), `MenuBarController`(상태 아이콘/Dock), `LoginItemService`(SMAppService), `ThumbnailCache`(QLThumbnail), `QuickLookManager`(훑어보기).
- `L10n` + `L("key")`: 런타임 언어 전환(리소스 lproj 번들).

### UI 구조 (현재: 완전 네이티브 크롬)
- `ContentView` = `NavigationSplitView { SidebarView } detail: { detailPanes.toolbar{...} }` + `.searchable`.
- `SidebarView` = `List(.sidebar)` 네이티브 소스 리스트(드라이브/즐겨찾기/최근/워크스페이스/태그).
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

---

## 4. 중요한 함정·결정 (반드시 숙지)

- **디바이더는 오버레이로**: 인라인 배치 시 인접 `Table`(NSTableView)가 마우스다운을 가로채 드래그가 안 된다. `ContentView.handle(at:)`처럼 ZStack 오버레이 + `.offset(x:)`로 배치.
- **리사이즈 떨림 방지**: 증분 델타를 레이아웃에 되먹이면 진동. `ResizeDivider`는 드래그 시작 `base` 스냅샷 + `.global` 좌표 절대 변위로 계산.
- **SettingsStore 재귀 크래시**: `@Observable` setter가 init 중 didSet을 실행 → 아직 생성 중인 `.shared` 재귀 접근으로 크래시. `loaded` 플래그로 side-effect 차단(현재 적용됨).
- **같은 볼륨 복사는 APFS clonefile로 즉시 완료** → 진행 패널이 안 뜬다(정상). 진행 UI는 크로스 볼륨에서 확인.
- **Orca 자동화 한계**: 합성 드래그/키/버튼 클릭이 SwiftUI/AppKit에 잘 안 먹음. 실검증은 CGEvent 실제 드래그/`osascript keystroke`로. 앱이 **프론트일 때만** CGEvent가 전달됨. `open` 시마다 창 위치가 바뀌니 좌표는 매번 스크린샷에서 재측정.
- **macOS 권한**: Downloads 등 보호 폴더는 셸 접근 불가 → Finder(osascript)로 우회. Orca Computer Use는 손쉬운 사용+화면 기록 권한 필요.

---

## 5. 다음 작업 후보 (미구현/개선)
- 네이티브 전환 후 사이드바 선택 하이라이트가 비네이티브(버튼 탭 방식). `List(selection:)` 기반으로 다듬기 여지.
- 검색 결과 스트리밍(현재 전체 스캔 후 표시), `node_modules`/`.git` 등 대형 폴더 제외.
- 복사 진행 바이트 단위(현재 항목 단위, copyfile 콜백으로 세분화 가능).
- 외부 터미널/에디터 앱 사용자 지정, 덮어쓰기 확인 다이얼로그.
- Inspector(프리뷰) 섹션 재정렬·표시 토글, Vim 모드, Finder 즐겨찾기 동기화(FDA).

---

## 6. 버전 관리
- `v0.1.0` 태그 = 커밋 `ded4229`(네이티브 크롬 + 토글 정리 시점). 이후 기능/수정은 `CHANGELOG.md`에 기록.
- 커밋 메시지는 한국어 요약 + `Co-Authored-By: Claude` 유지.
