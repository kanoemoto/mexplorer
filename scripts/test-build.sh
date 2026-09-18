#!/bin/bash
# 테스트판 빌드 확인 및 확정 파이프라인.
#
#   ./scripts/test-build.sh                    → 검증만 한다
#   ./scripts/test-build.sh --open             → 검증 후 앱을 띄운다
#   ./scripts/test-build.sh --confirm "메시지"  → 검증이 모두 통과하면 커밋으로 확정한다
#
# 검증 순서: 인스턴스 확인 → 빌드 → 테스트 → 다국어 키 → 버전 일치 → 테스트 번들 → 번들 버전.
# 하나라도 실패하면 즉시 멈추고 확정하지 않는다. 확정은 전부 통과했을 때만 일어난다.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
cd "$ROOT"

do_open=0; commit_msg=""
while [ $# -gt 0 ]; do
  case "$1" in
    --open) do_open=1; shift ;;
    --confirm)
      [ $# -ge 2 ] || fail "--confirm 뒤에 커밋 메시지가 필요하다"
      commit_msg="$2"; shift 2 ;;
    *) fail "모르는 옵션: $1" ;;
  esac
done

printf '%s테스트판 파이프라인%s  —  %s\n\n' "$c_bold" "$c_off" "$(date '+%Y-%m-%d %H:%M:%S')"

# 0) 실행 중인 인스턴스. 두 개가 떠 있으면 키 입력과 로그가 다른 프로세스로 갈려
#    GUI 진단이 통째로 어긋난다 (CLAUDE.md의 GUI 검증 1번).
step "실행 중인 MExplorer 확인"
instances="$(running_instances)"
if [ "$instances" = "unknown" ]; then
  # 자동화 권한이 없으면 개수를 알 수 없다. 이때 0으로 넘기면 확인하지 않은 것을
  # 확인한 것처럼 보이게 되므로 모른다고 말한다.
  warn "인스턴스 수를 읽지 못했다 (System Events 자동화 권한 확인). 손으로 확인할 것"
  [ "$do_open" -eq 0 ] || fail "--open은 인스턴스가 0개임을 확인해야 하는데 확인할 수 없다"
elif [ "$instances" -gt 0 ]; then
  [ "$do_open" -eq 0 ] || \
    fail "MExplorer가 이미 ${instances}개 떠 있다. 모두 끄고 다시 돌릴 것 (--open은 인스턴스가 0개여야 한다)"
  warn "MExplorer가 ${instances}개 떠 있다. 새로 만든 번들과 다른 프로세스이니 GUI 확인 전에 끌 것"
else
  ok "떠 있는 인스턴스 없음"
fi

step "개발 빌드"
swift build
ok "swift build 통과"

step "코어 단위 테스트"
test_log="$(mktemp -t mexplorer-test)"
if swift test > "$test_log" 2>&1; then
  summary="$(grep -E '^\s*Executed [0-9]+ tests' "$test_log" | tail -1 | sed 's/^[[:space:]]*//')"
  ok "${summary:-swift test 통과}"
  rm -f "$test_log"
else
  grep -E 'error:|failed|XCTAssert' "$test_log" | head -20 >&2 || true
  warn "전체 로그: $test_log"
  fail "swift test 실패"
fi

step "다국어 키 동기화 (5개 언어)"
python3 scripts/check-l10n.py

step "버전 일치 (번들 만들기 전)"
./scripts/check-version.sh --skip-bundle

step "테스트판 번들 생성"
./scripts/make-app.sh --test > /dev/null
plist=build/MExplorer.app/Contents/Info.plist
ok "build/MExplorer.app — $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist") \
(빌드 $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist"), \
채널 $(/usr/libexec/PlistBuddy -c 'Print :MEBuildChannel' "$plist"), \
$(/usr/libexec/PlistBuddy -c 'Print :MEGitCommit' "$plist"))"

step "번들 버전 일치"
./scripts/check-version.sh

printf '\n%s검증 통과%s\n' "$c_green" "$c_off"

# 확정. 검증이 전부 통과한 뒤에만 도달한다.
if [ -n "$commit_msg" ]; then
  step "확정 (커밋)"
  if ! tree_dirty; then
    warn "변경 사항이 없어 커밋하지 않는다"
  else
    # `git add -A`는 이 변경만이 아니라 작업 트리 전부를 담는다. 파이프라인 자신이
    # VERSION·Version.swift·스크립트를 함께 만들어 내므로 범위를 좁힐 수 없다.
    # 대신 무엇이 담기는지 먼저 보여 준다.
    git status --short
    git add -A
    git commit -q -m "$commit_msg" -m "Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
    ok "확정: $(git log --oneline -1)"
  fi
else
  tree_dirty && warn "확정하지 않았다. 커밋하려면 --confirm \"메시지\"" || ok "작업 트리 깨끗함"
fi

if [ "$do_open" -eq 1 ]; then
  step "앱 실행"
  open build/MExplorer.app
  ok "build/MExplorer.app 실행 — GUI 확인은 scripts/gui-check/README.md 참고"
fi
