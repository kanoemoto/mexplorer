# MExplorer

macOS 전용 ForkLift 스타일 듀얼 패인 파일 관리자. SwiftUI + QuickLook 네이티브 앱.

## 기능

- **사이드바**: 마운트된 드라이브, 즐겨찾기(추가/제거, 영속화), 최근 방문 폴더(기본 10개 표시, 설정에서 5/10/20/50), Finder 태그(Spotlight 검색)
- **듀얼 패인**: 이름/크기/수정일/종류 컬럼 정렬(폴더 우선), 활성 패인 강조, 브레드크럼 경로 바, 뒤로/앞으로/상위 히스토리
- **파일 작업**: 패인 간 복사·이동, 드래그&드롭 복사, 새 폴더/파일, 이름 변경, 휴지통 삭제 — 이름 충돌 시 "이름 2" 자동 유일화(덮어쓰기 없음)
- **프리뷰 패널**: QuickLook 미리보기 + 메타정보(종류, 크기, 생성/수정일, 권한, 태그, 경로)
- **경로 점프**: `⇧⌘G` 로 `~` 확장 지원 경로 입력 이동
- **숨김 파일 토글**: `⇧⌘.`
- **다국어 지원**: 영어(기본) · 한국어 · 日本語 · Deutsch · Español — 메뉴 바 "Language"에서 즉시 전환, 선택은 저장됨
- **권한 설정 온보딩**: 최초 실행 시 권한 설정 시트 표시 — 폴더 접근(데스크탑·문서·다운로드) 요청으로 macOS 프롬프트 유발, 전체 디스크 접근은 상태 표시 + 시스템 설정 바로 열기. 이후 Actions → Permissions… 메뉴로 재호출 가능

## 단축키

| 기능 | 키 |
|---|---|
| 반대 패인으로 복사 / 이동 | ⌘5 / ⌘6 |
| 새 폴더 / 새 파일 | ⇧⌘N / ⌃⌘N |
| 이름 변경 | ⌘R |
| 휴지통으로 이동 | ⌘⌫ |
| 폴더로 이동 | ⇧⌘G |
| 뒤로 / 앞으로 / 상위 | ⌘[ / ⌘] / ⌘↑ |
| 패인 전환 | ⌃Tab |
| 숨김 파일 토글 | ⇧⌘. |
| 프리뷰 토글 | ⌥⌘P |

## 빌드·실행

```bash
swift run MExplorer        # 개발 실행
swift test                 # 코어 로직 단위 테스트
./scripts/make-app.sh      # build/MExplorer.app 번들 생성

./scripts/test-build.sh                    # 테스트판: 빌드·테스트·다국어·버전을 한 번에 검증
./scripts/test-build.sh --confirm "메시지"  # 전부 통과하면 커밋으로 확정
./scripts/release.sh 0.2.0                 # 정식판: 버전·CHANGELOG 확정 → 번들 → 커밋 → 태그
./scripts/set-version.sh 0.2.0             # 버전 표시 갱신 (루트 VERSION이 유일한 출처)
```

요구 사항: macOS 14+, Xcode 26 / Swift 6 툴체인.

일부 보호 폴더(데스크탑, 문서 등) 접근 시 macOS 권한 대화상자가 뜰 수 있고, 전체 탐색을 원하면 시스템 설정 → 개인정보 보호 → 전체 디스크 접근에서 허용하세요.

## 구조

```
Sources/MExplorerCore/   # UI 비의존 코어 (테스트 대상)
  DirectoryLister        # 디렉토리 나열·정렬
  FileOperations         # 복사/이동/휴지통/생성/이름변경 (+이름 유일화)
  NavigationHistory      # 뒤로/앞으로 히스토리
  DirectoryWatcher       # 디렉토리 변경 감지 (자동 새로고침)
  VolumeService          # 마운트된 볼륨 목록
  TagService             # Finder 태그 목록 + Spotlight 태그 검색
Sources/MExplorer/       # SwiftUI 앱
  AppModel / PaneModel   # 상태 (Observation)
  ContentView, PaneView, SidebarView, PathBar, PreviewPane, Sheets
docs/superpowers/specs/  # 설계 문서
```
