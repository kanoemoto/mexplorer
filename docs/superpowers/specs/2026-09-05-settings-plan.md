# MExplorer 설정(Preferences) 구현 계획

날짜: 2026-09-05
참고: Bloom 1.5.38 설정 창 스크린샷 11종 (General/Appearance/Control/Sidebar/Workspace/Inspector/Search/Shortcuts/Portal/Advanced/About)

## 0. 목표와 현재 상태

Bloom의 탭형 설정 창을 참고해, MExplorer에 **탭 기반 통합 설정 창**을 구축한다.
현재 MExplorer의 설정은 `SettingsView`에 "가상본 표시" 토글 하나뿐이므로, 이를
`TabView` 기반 다중 탭 구조로 확장한다.

### 현재 이미 구현된 관련 기능 (설정에 편입할 대상)
- 표시 언어 5종 전환 (`L10n`, 메뉴 바) → **General/Appearance**로 이동
- 가상본(alias) 기울임+배지 표시 토글 (`showAliasBadges`) → **Appearance**
- 권한 온보딩 시트 (`PermissionsView`) → **Advanced/General**에서 재호출
- 즐겨찾기·최근·태그·드라이브 사이드바 → **Sidebar** 탭에서 표시 토글
- 숨김 파일/프리뷰 토글, 단축키(⌘5/6 등) → **Shortcuts/General**

### 설계 원칙
- 설정 저장: 단순 값은 `@AppStorage`(UserDefaults), 복합 값(제외 폴더 목록, 워크스페이스)은
  JSON 인코딩해 UserDefaults 또는 Application Support에 저장.
- 각 설정은 `SettingsStore`(@Observable, @MainActor) 한 곳에 모아 뷰·모델이 구독.
- 문자열은 전부 `L()` 로 5개 언어 번역.
- 스코프 원칙(YAGNI): macOS 단일 앱·듀얼 패인이라는 our 구조에 맞지 않는 항목
  (Bloom 전용: Portal, 클라우드 연동, 서드파티 앱 연계 등)은 **제외 또는 축소** 표기.

---

## 1. 아키텍처

```
SettingsStore (@Observable)   ← UserDefaults 백킹, 모든 설정의 단일 소스
  ├─ general / appearance / control / sidebar / inspector / search / advanced 하위 그룹
SettingsWindow (TabView)
  ├─ GeneralSettingsView
  ├─ AppearanceSettingsView
  ├─ ControlSettingsView
  ├─ SidebarSettingsView
  ├─ WorkspaceSettingsView
  ├─ InspectorSettingsView
  ├─ SearchSettingsView
  ├─ ShortcutsSettingsView
  ├─ AdvancedSettingsView
  └─ AboutSettingsView
```

- 기존 `Settings { SettingsView() }` 를 `Settings { SettingsWindow() }` 로 교체.
- `AppModel`·`PaneModel`·뷰들이 `SettingsStore.shared` 를 읽어 동작 반영.

우선순위: **P1**(핵심·저비용), **P2**(중간), **P3**(고비용/선택), **제외**(우리 앱 부적합).

---

## 2. 탭별 설정 명세 및 구현 계획

### 2.1 General 탭
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Launch at Login | 로그인 시 자동 실행 | `SMAppService.mainApp` register/unregister | P2 |
| Show Menu Bar Icon | 메뉴 바 상태 아이콘 | `NSStatusItem` 생성/제거 | P3 |
| Keep Folders on Top | 정렬 시 폴더 우선 | `DirectoryLister.sorted(foldersFirst:)` 토글화 (현재 하드코딩 true) | **P1** |
| Restore Last Session | 마지막 경로 복원 | 두 패인 URL을 UserDefaults 저장/복원, On Launch/On New Window 분리 | P2 |
| Inherit Panel View Options | 새 패인이 부모 뷰옵션 상속 | 정렬/숨김 상태 전파 | P3 |
| Open in Terminal / Text Editor | 외부 앱 지정 | 앱 선택 + 현재 폴더/파일 인자로 실행 (Terminal은 `open -a`) | P2 |
| Skip Volume Check When Dragging | 볼륨 간 드래그 시 항상 복사 | drop 로직에 반영(이미 복사만 함 → 이동 옵션 추가 시 필요) | P3 |
| Show Warning Before Removing | 영구 삭제 전 확인 | 휴지통 외 영구삭제 기능 추가 시 확인 다이얼로그 | P2 |
| Show Folder Sizes in Inspector | 폴더 총 용량 계산 | 백그라운드 재귀 용량 계산 → 프리뷰/정보에 표시 | P2 |
| Window Title / Tab Title | 창·탭 제목 형식 | 창 제목 바인딩(현재 폴더명 등) | P3 |
| Use Thumbnails | 파일 썸네일 표시 | 리스트 아이콘을 QuickLook 썸네일로 (`QLThumbnailGenerator`) | P2 |
| Sound Effects | 작업 완료 사운드 | 파일 작업 완료 시 `NSSound` | P3 |
| Auto Resize Name/Column + Min/Max/Infinity | 컬럼 자동 크기 | Table 컬럼 width 바인딩 + 슬라이더 | P3 |
| Date Format (System/Date/Time style) | 날짜 표기 형식 | `FileItem.dateText`를 설정 기반 `DateFormatter`로 | **P1** |

### 2.2 Appearance 탭
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Appearance (Follow System/Light/Dark) | 앱 외관 | `NSApp.appearance` 설정 | **P1** |
| Theme Color / Sidebar Background Color | 강조·배경색 | accent/커스텀 색 → `.tint()` 및 사이드바 배경 | P2 |
| Font / Text Color | 목록 폰트·색 | Table 폰트 환경값 주입 | P3 |
| Toolbar Style | 툴바 스타일 | 제한적(SwiftUI 툴바) | P3 |
| Path Bar Style (Full Path 등) | 경로 바 표기 | 브레드크럼 vs 전체경로 문자열 전환 | P2 |
| Path Bar Icon | 경로 바 폴더 아이콘 | PathBar에 아이콘 추가 | P2 |
| Show Folders in Bold | 폴더명 굵게 | Table 셀 `.bold()` 조건부 | **P1** |
| Dim Inactive Panels | 비활성 패인 흐리게 | 비활성 패인 `.opacity()` | **P1** |
| Alternating Row Background (List/Column) | 줄무늬 배경 | Table `.alternatingRowBackgrounds`(AppKit) 또는 커스텀 | P2 |
| Label Color as Background | 태그색을 행 배경으로 | 태그 있는 행 배경색 | P3 |
| **가상본 표시**(기존) | alias 기울임/배지 | 이미 구현 → 이 탭으로 이동 | **P1** |

### 2.3 Control 탭
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Enable Side Button Navigation | 마우스 4/5 버튼 뒤/앞 | `NSEvent` otherMouse 처리 | P3 |
| Enable Arrow Key Navigation | ←뒤로 →열기 | keyDown 처리 | P2 |
| Double-Tap to Go Upward | 빈 공간 더블탭 상위 | 빈영역 제스처 | P3 |
| Click Icon to Open Item | 아이콘 클릭으로 열기 | 클릭 핸들러 | P3 |
| Middle Mouse Action (새 탭 등) | 가운데 클릭 동작 | 탭 도입 후 유효 | P3 |
| Vim Mode | vim식 이동(hjkl) | keyDown 매핑 | P3 |
| Use Return to Open Files | Return=열기, ⇧Return=상위 | keyDown | **P1** |
| Use Backspace/Delete to Trash | ⌫로 휴지통 | keyDown → trashSelection | **P1** |
| Exclude Function Words When Capitalizing | 이름 변경 대문자화 규칙 | 배치 리네임 도입 시 | P3 |
| Disable Opening Folders from Column View | 컬럼뷰 더블클릭 무시 | 컬럼뷰 도입 시 | 제외(현재 컬럼뷰 없음) |
| Context Menu Customize | 컨텍스트 메뉴 편집 | 항목 표시 토글 목록 | P2 |
| Show Sharing Services in Context Menu | 공유 하위메뉴 | 이미 ShareLink 존재, 서브메뉴화 | P2 |
| Reveal File Strategy / New Tab Behavior / New Panel Default Location | 열기 전략·기본 위치 | 기본 시작 폴더 설정 | P2 |

### 2.4 Sidebar 탭
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Sections 표시 토글 (Locations/Favorites/Workspaces/Cloud/Network/Recents/Tags) | 각 섹션 on/off | `SettingsStore`의 섹션 bool → SidebarView 조건부 렌더 | **P1** |
| Favorites 개별 항목 표시 토글 | 기본 폴더별 표시 | 기본 즐겨찾기 목록에 enabled 플래그 | P2 |
| Row Size / Font Size (Follow System/Small/…) | 사이드바 행·폰트 크기 | 행 높이·폰트 상수화 | P2 |
| Sync Favorites with Finder | Finder 즐겨찾기 동기화 | `LSSharedFileList`(deprecated)/FDA 필요 → **P3/제외** | P3 |
| Dual Sidebars | 양쪽 사이드바 | 레이아웃 확장 | P3 |
| Available Disk Space | 사이드바에 용량 표시 | **이미 구현**(드라이브 용량) → 토글화 | **P1** |
| Exclude Items from Sidebar (Manage) | 특정 항목 숨김 | 제외 경로 목록 | P3 |

### 2.5 Workspace 탭
- 워크스페이스 = 저장된 듀얼 패인 레이아웃 세트(이름/좌우 경로/레이아웃/동기 브라우징).
- 구현: `Workspace` 모델(name, leftPath, rightPath, layout) 배열을 저장, 목록 편집 UI(+/−/복제),
  더블 클릭 시 두 패인에 적용. Sync Browsing(동기 이동)은 P3.
- 우선: **P2** (핵심 차별 기능이나 저장/복원 인프라 필요). Restore Last Session과 인프라 공유.

### 2.6 Inspector 탭 (= 우리의 프리뷰 패널)
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Sections 표시(Preview/Title/Rating/Information/Extended/Actions/Tags) + Reorder | 프리뷰 패널 구성 | MetadataView 섹션화 + 표시 토글/순서 | P2 |
| Selection Preview (Simple/…) | 다중 선택 프리뷰 방식 | 프리뷰 로직 분기 | P3 |
| Disable Preview for File Extensions (Manage) | 확장자별 프리뷰 끔 | 제외 확장자 목록 | P2 |
| Show ZIP / Webloc Preview | 특수 파일 프리뷰 | QuickLook 위임(대부분 자동) | P3 |
| Enhanced Text Preview | 텍스트 강화 프리뷰 | 코드 하이라이트 등 | P3 |
| Extended Information (Exif 등) / Extended Actions | 커스텀 섹션·액션 | 고급 확장 | P3 |
| Rating | 별점 부여 | xattr 기반 별점 저장 | P3 |

### 2.7 Search 탭
- 현재 태그 검색만 존재. 범용 파일 검색(이름/정규식) 도입 계획.
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Global/In-App Shortcut | 검색 단축키 | KeyboardShortcuts 도입 | P2 |
| Use Regular Expression / Ignore Case | 검색 옵션 | 검색 엔진 옵션 | P2 |
| Show Top Results (Top 500) | 결과 개수 제한 | 쿼리 limit | P2 |
| Keep Search History / Start from Current Location / Always Show Search Field | 검색 UX | 검색 UI 상태 | P2 |
| Search Locations / Excluded Locations / Follow Volumes | 검색 범위 | NSMetadataQuery scope + 제외 | P2 |
| Default Excluded (Library/Cache) / Respect .gitignore | 성능·필터 | 필터 규칙 | P3 |
- 우선: **P2** (검색 기능 자체가 신규 서브시스템 → 별도 spec 권장).

### 2.8 Shortcuts 탭
- 모든 명령의 단축키를 재정의(record shortcut). 현재는 코드 하드코딩(⌘5/6 등).
- 구현: 명령 목록 + 각 항목 단축키 레코더. `KeyboardShortcuts` 패키지(외부) 또는
  자체 `NSEvent` 모니터 기반. 검색 필드로 필터.
- 우선: **P2** (인프라 필요). 우선은 현재 고정 단축키를 이 화면에 **읽기 전용 목록**으로
  먼저 보여주고(P1), 편집은 P2로 단계화.

### 2.9 Portal 탭
- Bloom 전용: 항상 위에 떠 있는 파일 드롭용 플로팅 미니 창.
- 우리 앱 범위 밖 → **제외**(원하면 P3로 "플로팅 미니 패널" 별도 검토).

### 2.10 Advanced 탭
| 설정 | 동작 | 구현 | 우선 |
|---|---|---|---|
| Show .DS_Store files | .DS_Store 표시 | 숨김 표시 하위 필터 | P3 |
| Use Serial Execution | 작업 순차 실행 | FileOperations 큐 직렬화 | P3 |
| Confirm before Dropping Files | 드롭 확인 다이얼로그 | drop 시 확인 | P2 |
| Toggle Main Window (global shortcut) | 전역 단축키로 창 토글 | 전역 핫키 | P3 |
| Hide Dock Icon | Dock 아이콘 숨김 | activationPolicy .accessory | P3 |
| Paste Images from Web | 웹 이미지 붙여넣기 | 클립보드 이미지 → 파일 저장 | P3 |
| Path Style for Copying (File Path/…) + Joined by | 경로 복사 형식 | "경로 복사" 명령 + 형식 | **P1** |
| Enable Date Last Opened / XMP Rating / Dimensions … | 확장 메타데이터 | 고급 메타 | P3 |
| 권한 재설정 진입점 | PermissionsView 열기 | **이미 있음** → 여기로도 노출 | **P1** |

### 2.11 About 탭
- 앱 아이콘, 이름(MExplorer), 버전, 저작권, Website/Privacy/Feedback/Share 버튼.
- 구현: 정적 뷰. 버전은 `Bundle` 또는 상수. **P1**(저비용).

---

## 3. 단계별 로드맵

### Phase 1 (핵심·저비용, 즉시 착수 가능)
- 탭형 설정 창 골격(`SettingsStore` + `SettingsWindow` TabView) + About 탭
- General: Keep Folders on Top, Date Format
- Appearance: Appearance(라이트/다크/시스템), Show Folders in Bold, Dim Inactive Panels, 가상본 표시(이관), 언어(이관)
- Control: Use Return to Open, Backspace/Delete to Trash
- Sidebar: 섹션 표시 토글, Available Disk Space 토글
- Advanced: Path Style for Copying, 권한 재설정 진입점
- Shortcuts: 현재 단축키 읽기 전용 목록

### Phase 2 (중간)
- General: Launch at Login, Restore Last Session, Open in Terminal/Editor, Use Thumbnails, Folder Sizes
- Appearance: Theme Color, Path Bar Style/Icon, Alternating Rows
- Control: Arrow Key Nav, Context Menu Customize, Reveal/New Panel Location
- Workspace: 저장/복원 + 목록 편집
- Inspector: 섹션 표시/순서, 확장자별 프리뷰 제외
- Search: 범용 검색 서브시스템(별도 spec) + 옵션
- Shortcuts: 단축키 편집(레코더)

### Phase 3 (고비용/선택)
- 메뉴 바 아이콘, Vim 모드, Sync with Finder, Dual Sidebars, XMP/Exif/Rating,
  전역 핫키, Dock 숨김, 웹 이미지 붙여넣기, Portal(플로팅 창)

### 제외 (현 구조 부적합)
- Portal(플로팅 드롭 창), 컬럼뷰 전용 항목, 서드파티 앱 연계(Click2Minimize/Supercharge/Default Folder X)

---

## 4. 리스크·의존성
- **단축키 편집·전역 핫키**: 자체 구현 복잡 → `sindresorhus/KeyboardShortcuts`(SPM) 도입 검토.
- **Launch at Login / Sync with Finder / 전역 핫키 / .app 번들 서명**: 정식 `.app` 번들 + 서명 필요
  (현재 make-app.sh는 ad-hoc 서명). 배포 시 개발자 서명 고려.
- **검색·워크스페이스**: 각각 독립 서브시스템 → 별도 설계 문서 권장.
- **Full Disk Access 의존 항목**(Finder 동기화 등): 권한 온보딩과 연계.

## 5. 다음 단계
Phase 1을 별도 구현 계획(writing-plans)으로 상세화 후 착수 권장.
