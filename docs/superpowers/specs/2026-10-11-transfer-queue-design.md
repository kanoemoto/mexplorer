# 이동·복사 보강: 드래그 이동, 실패해도 계속, 대기열

2026-10-11.

## 결정 (사용자 확인)

- **드래그 규칙은 Finder와 같이**
  - 같은 볼륨이면 이동, 다른 볼륨이면 복사.
  - ⌥는 항상 복사, ⌘는 항상 이동. 둘 다 누르면 복사(실수로 옮기는 것보다 안전).
- **실패해도 계속하고 끝에 보고**
  - 항목 하나가 실패하면 건너뛰고 끝까지 진행한 뒤 항목별 이유를 보여 준다.
  - 디스크 부족처럼 나머지도 모두 실패할 오류에서만 멈춘다.
- **작업은 대기열로**
  - 한 번에 하나씩 순서대로 처리한다.
  - 진행 패널에 대기 중인 작업을 보여 주고 ×로 뺄 수 있다.

## 구조

| 계층 | 맡는 것 |
|---|---|
| Core `DropOperation.resolve` | 볼륨이 같은지와 ⌥·⌘에서 복사/이동을 정한다. 원본이 여러 볼륨에 섞여 있으면 **전부** 같은 볼륨일 때만 이동 |
| Core `TransferQueue<Job>` | 대기열 상태 기계: 넣기(비어 있으면 바로 시작), 끝내고 다음, 대기 중인 작업만 빼기 |
| Core `TransferFailure.isFatal` | 디스크 부족(ENOSPC·EDQUOT·`fileWriteOutOfSpace`), 읽기 전용 볼륨, 대상 폴더 사라짐. 감싼 오류(`NSUnderlyingErrorKey`)까지 풀어서 본다 |
| Core `FileCopier` | copyfile 오류 단계(`COPYFILE_ERR`)에서 원인 errno를 남기고 그만둔다(아래 함정) |
| `AppModel` | `TransferJob`(id·원본·대상·이동 여부·충돌 정책·취소 핸들), `transferQueue`, `start(job)`가 항목별로 실패를 모아 보고, 다음 작업을 시작 |
| `FileListController` | `validateDrop`과 `acceptDrop`이 같은 `dragOperation`으로 `.copy`/`.move`를 정한다(커서 `+` 표시도 이 값) |
| `TransferProgressView` | 현재 작업 + "Waiting (n)" 목록. 줄마다 ×(대기열에서 빼기) |

### 실행 흐름

1. 요청: 툴바·메뉴·단축키·드롭이 `performTransfer`로 들어온다.
2. 자기 안으로 넣기 차단: 원본이 대상 자신이거나 대상의 조상이면 거부한다. 지금까지는 드롭만 막았고, 이제 모든 경로에서 막는다.
3. 이름 충돌: 요청할 때 한 번 묻는다. 실제로 겹치는지는 실행할 때 `resolveDestination`이 다시 판정한다.
4. 대기열 등록: `TransferQueue.enqueue`. 비어 있었으면 바로 `start`.
5. 실행 전 점검: 대상 폴더에 쓸 수 없으면 항목을 하나도 처리하지 않고 "“X”에 쓸 수 없습니다"를 알린다. 항목 실패 보고로 보내면 대상 폴더가 항목처럼 보인다.
6. 항목 처리: 항목별 `do/catch`. 치명적 오류면 거기서 멈추고 "나머지 항목은 처리하지 않았습니다"를 덧붙인다.
   다른 볼륨으로 이동할 때 복사는 됐는데 원본을 못 지우면 `SourceRemovalFailed`로 따로 보고한다.
7. 끝나면 실패가 있을 때 "N개 중 M개를 복사하지 못했습니다"와 이유(최대 10개)를 보여 준다. 알림이 이미 떠 있으면 뒤에 잇는다. 그다음 `finishCurrent()`로 다음 작업을 시작한다.
- 취소: 현재 작업만 끝낸다. 대기 중인 작업은 이어서 실행된다.

## 함정

- **copyfile 콜백은 오류 단계에서 CONTINUE를 돌려주면 실패한 쓰기를 재시도한다.** 가득 찬 볼륨에서
  `write` 실패 → syslog → 재시도를 끝없이 돌며 멈췄다. 대기열 도입으로 뒤의 작업까지 모두 멈추게 되어
  드러났다. `COPYFILE_QUIT`로 그만두면 errno가 `ECANCELED`로 바뀌므로 원인 errno는 콜백에서 잡아 둔다.
  회귀 테스트: `FileCopierTests.testOutOfSpaceFailsPromptlyAndLeavesNoPartialFile`(4MB 디스크 이미지).
- **드래그 소스 마스크에 `.generic`이 있어야 ⌘ 드래그가 된다.** ⌘를 누르면 AppKit이 마스크를
  `.generic`으로 좁히므로, 없으면 교집합이 비어 드롭이 거부된다.
- **`validateDrop`은 끌고 지나가는 동안 매 프레임 불린다.** 드래그의 URL은 pasteboard `changeCount`로
  캐시한다.
- 펼친 폴더 안의 항목을 같은 패인 빈 곳에 놓는 것은 현재 폴더로의 이동이라 받는다.
  이미 이 폴더에 있는 것만 끌어 놓으면 `DropTarget` 규칙이 거부한다.

## 검증

- Core: `DropOperationTests`(4), `TransferQueueTests`(3), `TransferFailureTests`(4), 위 FileCopier 회귀 테스트.
- GUI (2026-10-11, 디스크 이미지로)
  - 64MB 볼륨에 40MB×3 복사: 첫 파일 완료, 둘째에서 "No space left on device", 셋째는 시도하지 않음, 반쪽 파일 없음.
  - 읽기 권한 없는 파일이 섞인 3개 복사: 나머지 2개 완료, 보고 "1 of 3 … b.txt — Permission denied".
  - 4만 개 파일 폴더 복사를 연달아 3번 요청: 패널에 "Waiting (n)"이 보였고, 셋 다 순서대로
    `many2`, `many2 2`, `many2 3`으로 완료. ×로 하나를 빼면 그 작업은 실행되지 않음.
  - 폴더를 자기 하위 폴더로 복사·이동: 둘 다 거부되고 아무것도 만들지 않음.
- 드래그(합성 입력 불가)는 사용자가 확인했다(2026-10-12)
  - 같은 볼륨에서 그냥 끌면 이동(커서에 `+` 없음), ⌥이면 복사(`+`), ⌘면 다른 볼륨으로도 이동
  - Finder ↔ 앱 양방향
  - 확인 창이 이동일 때 "Move"
