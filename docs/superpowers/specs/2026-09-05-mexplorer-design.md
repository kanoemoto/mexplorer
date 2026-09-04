# MExplorer — ForkLift 스타일 듀얼 패인 파일 관리자 설계

날짜: 2026-09-05
대상 플랫폼: macOS 14+ (Apple Silicon / Intel)
기술 스택: Swift 6.3, SwiftUI + AppKit interop, QuickLookUI, SPM executable

## 1. 목적

macOS 전용, ForkLift와 유사한 기본기가 충실한 듀얼 패인 파일 관리자.
- 좌측 사이드바: 드라이브(마운트된 볼륨), 즐겨찾기, 최근 이력, 태그
- 중앙: 2개의 파일 패인(좌/우), 패인 간 복사·이동
- 파일/폴더 생성, 이름 변경, 휴지통 삭제, 폴더 바로가기·경로 점프
- 파일 프리뷰(QuickLook) + 메타정보(크기, 날짜, 종류, 권한 등) 표시

## 2. 아키텍처

SPM executable 타깃 하나(`MExplorer`)로 구성. 레이어:

```
Views (SwiftUI)  →  ViewModels (@Observable, MainActor)  →  Services (파일시스템 접근)
```

### Services (UI 비의존, 단위 테스트 대상)
- `DirectoryLister`: 디렉토리 나열 → `[FileItem]`. 숨김파일 토글, 정렬(이름/크기/날짜/종류, 폴더 우선).
- `FileOperations`: copy / move / trash / newFolder / newFile / rename. 이름 충돌 시 "항목 2" 식 자동 유일화 유틸 포함. async, 백그라운드 실행.
- `DirectoryWatcher`: `DispatchSource` 기반 디렉토리 변경 감지 → 자동 리프레시.
- `VolumeService`: `FileManager.mountedVolumeURLs`로 드라이브 목록.
- `TagSearchService`: `NSMetadataQuery`(`kMDItemUserTags`)로 태그별 파일 검색. 사이드바 태그는 표준 Finder 색상 태그 7종.

### ViewModels
- `PaneModel` (×2): 현재 경로, 항목 목록, 선택, 정렬 상태, 뒤로/앞으로 히스토리, 숨김파일 표시 여부. 태그 검색 결과의 가상 목록 모드 지원.
- `AppModel`: 두 `PaneModel`, 활성 패인 추적, 사이드바 데이터(볼륨/즐겨찾기/최근/태그), 파일 작업 실행과 에러 표시. 즐겨찾기·최근 이력은 `UserDefaults` 영속화(최근은 최대 20개).

### Views
- `ContentView`: `NavigationSplitView`(사이드바) + HSplit 듀얼 패인 + 우측 프리뷰 패널(토글 가능).
- `SidebarView`: 드라이브 / 즐겨찾기 / 최근 / 태그 섹션. 클릭 시 활성 패인 이동.
- `PaneView`: `Table` 기반 목록(이름·크기·수정일·종류 컬럼), 더블클릭 진입, 드래그&드롭 수신(복사, ⌥ 없이 이동은 버튼/단축키로), 경로 브레드크럼, 컨텍스트 메뉴.
- `PreviewPane`: `QLPreviewView`(NSViewRepresentable) + 메타정보(이름, 종류, 크기, 생성/수정일, 권한, 태그).
- 시트: 새 폴더/새 파일/이름 변경/경로 점프(Cmd+G, `~` 확장 지원).

## 3. 키보드/조작

| 기능 | 조작 |
|---|---|
| 반대 패인으로 복사 | F5 또는 ⌘C 스타일 버튼 |
| 반대 패인으로 이동 | F6 |
| 새 폴더 | ⇧⌘N |
| 새 파일 | ⌃⌘N |
| 이름 변경 | ⏎(Enter) 메뉴/컨텍스트 |
| 휴지통으로 삭제 | ⌘⌫ |
| 경로 점프 | ⇧⌘G |
| 상위 폴더 | ⌘↑ |
| 뒤로/앞으로 | ⌘[ / ⌘] |
| 숨김파일 토글 | ⇧⌘. |
| 패인 전환 | Tab(클릭으로도 활성화) |
| 프리뷰 토글 | ⌥⌘P |

## 4. 에러 처리
- 파일 작업 실패 시 alert로 로컬라이즈된 에러 메시지 표시, 작업은 항목 단위로 계속 여부 중단(단순 중단).
- 이름 충돌: 대상에 같은 이름 존재 시 자동으로 " 2", " 3" 접미사 유일화(덮어쓰기 없음 — 안전 우선).
- 접근 불가 디렉토리: 빈 목록 + 배너 메시지.

## 5. 테스트
- `swift test`: `DirectoryLister`(정렬·숨김필터), `FileOperations`(임시 디렉토리에서 copy/move/rename/new/unique-name), `PaneModel` 히스토리 로직.
- UI는 수동 실행(`swift run` / `make app`).

## 6. 빌드·실행
- `swift run MExplorer` 개발 실행 (activation policy 코드로 GUI 포그라운드 보장)
- `scripts/make-app.sh`: release 빌드 → `build/MExplorer.app` 번들 생성(Info.plist 포함)
- 샌드박스 미적용(전체 디스크 탐색 목적). 필요 시 사용자에게 macOS 개인정보 보호 권한(전체 디스크 접근) 안내.

## 7. 범위 제외 (YAGNI)
- 원격 연결(SFTP/S3), 아카이브 브라우징, 앱 삭제기, 동기화, 멀티탭, 배치 리네임 — v1 제외.
