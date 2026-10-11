# 목록 안 폴더 펼치기/접기 (트리) 설계

2026-09-29. `2026-09-17-file-list-outline-view-design.md`의 "2. 폴더 펼침(트리)"을 구현한다.

## 결정 (사용자 확인)

- **키보드는 Finder와 같이.** →는 펼치고 ←는 접는다. 이미 접혀 있거나 파일이면 ←로 부모 폴더 행을 선택한다.
  ⌥→/⌥←는 하위까지 한꺼번에 처리한다.
- **펼친 상태는 패인별로 세션 동안 기억한다.** 다른 폴더에 갔다가 뒤로가기로 돌아오면 펼친 채로 보이고,
  앱을 끄면 잊는다.

## 구조 — 모델이 트리를 갖는다

컨트롤러(`FileListController`)는 지금처럼 자기 상태 없이 모델을 그리기만 한다.

| 계층 | 맡는 것 |
|---|---|
| Core `FileTree` | 순수 규칙: 조상 판정(`isDescendant`, 경로 구성요소 단위), 선택에서 하위 빼기(`removingDescendants`), 접을 때 하위 기록 지우기(`removingSubtree`), 접은 뒤 선택(`selection(_:afterCollapsing:)`), 보이는 순서(`visibleItems`), 복원 순서(`restorationOrder`) |
| Core `FileItem.isPackage` | `.app` 등 패키지는 펼치지 않는다 |
| `PaneModel` | `expanded`, `children`(정렬·필터 적용), 펼친 폴더마다 `DirectoryWatcher`, 폴더별 펼침 기억(`expansionMemory`), `expand(_:recursively:)`·`collapse(_:)` |
| `FileListController` | 트리 데이터 소스, 모델 → 뷰 펼침 동기화(`syncExpansion`), ←/→ 키 |
| `FileOutlineView` | 들여쓰기·삼각형 배치(`frameOfCell`/`frameOfOutlineCell`), 삼각형 클릭은 선택·이름 변경이 아님 |

### 펼치기는 모델에 보내는 요청이다

삼각형 클릭이나 AppKit 기본 키로 `shouldExpandItem`/`shouldCollapseItem`이 오면 **false를 돌려주고**
다음 턴에 `pane.expand`/`collapse`를 부른다. 모델이 자식을 읽고 `expanded`를 바꾸면, SwiftUI가
`apply`를 부르고 `syncExpansion`이 뷰를 맞춘다(얕은 것부터). 동기화 중(`isSyncing`)에 오는 델리게이트
호출은 그대로 true를 돌려준다.

### 작업 대상

`PaneModel.selectedURLs`와 컨텍스트 메뉴, 드래그는 조상이 함께 선택된 항목을 뺀다. 빼지 않으면
폴더를 옮긴 뒤 안쪽 항목에서 "없음" 오류가 나거나, 같은 것이 두 번 복사된다.
`selectedItems`(미리보기·선택 개수)는 고른 그대로 둔다.

### 갱신

- 새로고침, 숨김 파일 토글, 정렬 변경: 펼친 폴더도 다시 읽거나 다시 정렬한다.
- 펼친 폴더 안이 바뀌면: 그 폴더의 감시자가 그 폴더만 다시 읽는다.
- 이름이 바뀌었거나 사라진 폴더: 펼침 기록을 버린다.
- ⌥ 재귀 펼치기: 폴더 200개에서 멈춘다. 폴더마다 감시자가 파일 디스크립터를 하나씩 쥐고, 내용을 동기로 읽기 때문이다.
- 펼치지 못한 폴더(권한 없음 등): 패인 배너(`errorText`)에 이유를 띄운다. 다음에 펼치기가 성공하면 지운다.

## 그대로 두는 것

- 새 폴더, 새 파일, 붙여넣기, 빈 곳 드롭은 패인의 현재 폴더에 들어간다.
- 폴더 행 위에 드롭하면 그 폴더로 들어가는 기존 규칙이 하위 폴더 행에도 그대로 적용된다.
- 상태줄 "N items"는 최상위 개수다. "M of N selected"의 N은 보이는 항목 전체다.

## 검증

- Core 단위 테스트 `FileTreeTests`(8개).
- GUI(CGEvent)
  - 배치: 0단계 아이콘과 헤더가 정렬되는지, 삼각형 위치, 1단계 16pt 들여쓰기
  - 삼각형 클릭
  - ←/→/⌥→
  - 감시(펼친 폴더 안에 파일을 만들면 반영되는지)
  - 뒤로가기 복원
  - 부모와 자식을 함께 선택해 휴지통으로 보내기
  - 패키지에 삼각형이 없는지
  - 숨김 파일 토글과 정렬
  - 회귀: 누르는 즉시 선택, 더블클릭 진입, Return 이름 변경
- 드래그는 합성 입력이 전달되지 않아 사용자가 확인한다.
