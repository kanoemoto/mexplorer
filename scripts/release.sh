#!/bin/bash
# 정식판 릴리스 파이프라인.
#
#   ./scripts/release.sh 0.2.0            → 0.2.0으로 릴리스
#   ./scripts/release.sh minor            → major/minor/patch 자동 증가
#   ./scripts/release.sh minor --dry-run  → 바꾸지 않고 통과 여부만 본다
#
# 순서: 사전 점검 → 전체 검증 → 버전/CHANGELOG 확정 → 정식 번들 → 커밋 → 태그.
# 무거운 검증을 파일을 고치기 전에 먼저 돌려, 실패해도 작업 트리가 그대로 남게 한다.
#
# 원격에 올리지 않고 GitHub 릴리스도 만들지 않는다. 마지막에 push 명령만 출력한다.
# 서명은 make-app.sh의 ad-hoc 서명 그대로다 — 공증(notarization)은 하지 않는다.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
cd "$ROOT"

[ $# -ge 1 ] || fail "버전을 지정할 것: ./scripts/release.sh <x.y.z|major|minor|patch> [--dry-run]"

spec="$1"; shift
dry=0
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry=1 ;;
    *) fail "모르는 옵션: $arg" ;;
  esac
done

current="$(read_version)"
case "$spec" in
  major|minor|patch)
    IFS=. read -r ma mi pa <<< "$current"
    case "$spec" in
      major) new="$((ma + 1)).0.0" ;;
      minor) new="$ma.$((mi + 1)).0" ;;
      patch) new="$ma.$mi.$((pa + 1))" ;;
    esac
    ;;
  *) new="$spec" ;;
esac
validate_semver "$new"

printf '%s정식판 파이프라인%s  —  %s → %s%s%s\n\n' "$c_bold" "$c_off" "$current" "$c_bold" "$new" "$c_off"

# ── 사전 점검 ───────────────────────────────────────────────────────────
step "사전 점검"
[ "$new" != "$current" ] || fail "새 버전이 현재 버전과 같다: $new"
if tree_dirty; then
  git status --short | head -10 >&2
  fail "작업 트리에 커밋하지 않은 변경이 있다. 먼저 ./scripts/test-build.sh --confirm 으로 확정할 것"
fi
ok "작업 트리 깨끗함"

branch="$(git rev-parse --abbrev-ref HEAD)"
[ "$branch" = "main" ] && ok "브랜치 main" || warn "브랜치가 $branch 다 (보통 main에서 릴리스한다)"

git rev-parse -q --verify "refs/tags/v$new" >/dev/null && fail "태그 v$new 가 이미 있다" || ok "태그 v$new 사용 가능"
python3 scripts/bump-changelog.py "$new" --check

# ── 전체 검증 (파일을 고치기 전에) ──────────────────────────────────────
step "전체 검증"
swift build && ok "swift build 통과"
test_log="$(mktemp -t mexplorer-release-test)"
if swift test > "$test_log" 2>&1; then
  ok "$(grep -E '^\s*Executed [0-9]+ tests' "$test_log" | tail -1 | sed 's/^[[:space:]]*//')"
  rm -f "$test_log"
else
  grep -E 'error:|failed|XCTAssert' "$test_log" | head -20 >&2 || true
  fail "swift test 실패 (로그: $test_log)"
fi
python3 scripts/check-l10n.py

if [ "$dry" -eq 1 ]; then
  printf '\n%s--dry-run: 여기까지 통과.%s 실제로 하면 다음이 일어난다.\n' "$c_yellow" "$c_off"
  printf '  VERSION %s → %s, Version.swift 재생성\n' "$current" "$new"
  printf '  CHANGELOG [Unreleased] → [%s] - %s\n' "$new" "$(date +%F)"
  # 버전이 바뀌므로 카운터는 1부터 다시 시작한다. 여기서 올리지는 않는다.
  printf '  build/MExplorer.app 정식 빌드(채널 release, 빌드 번호 1 — 새 버전이라 1부터)\n'
  printf '  커밋 "릴리스 %s" + 태그 v%s\n' "$new" "$new"
  exit 0
fi

# ── 확정 ────────────────────────────────────────────────────────────────
# 여기부터는 파일을 고친다. 도중에 실패하면 되돌리는 법을 알려 준다.
trap '[ $? -eq 0 ] || printf "\n%s되돌리기%s: git checkout -- VERSION CHANGELOG.md Sources/MExplorer/Generated/Version.swift\n" "$c_yellow" "$c_off"' EXIT

step "버전·CHANGELOG 확정"
./scripts/set-version.sh "$new" --no-crosscheck > /dev/null
ok "VERSION = $new, Version.swift 재생성"
python3 scripts/bump-changelog.py "$new"

step "버전 일치 (태그 붙이기 전)"
./scripts/check-version.sh --skip-tag --skip-bundle

# 커밋 전까지의 실패는 작업 파일만 되돌리면 된다. 커밋·태그 뒤의 실패는 되돌리는 방법이
# 아예 다르므로(커밋과 태그를 지워야 한다) 여기서 트랩을 갈아 끼운다.
trap - EXIT
trap '[ $? -eq 0 ] || printf "\n%s되돌리기%s: git tag -d v'"$new"' 2>/dev/null; git reset --hard HEAD~1\n" "$c_yellow" "$c_off"' EXIT

step "커밋·태그"
git status --short
git add -A
git commit -q -m "릴리스 $new" -m "Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
git tag -a "v$new" -m "MExplorer $new"
ok "$(git log --oneline -1)"
ok "태그 v$new"

# 번들은 커밋·태그가 끝난 뒤에 만든다. 그래야 번들에 박히는 커밋 해시와 빌드 번호가
# 태그가 가리키는 커밋과 같아져, 태그에서 다시 빌드한 것과 일치한다. 먼저 빌드하면
# 직전 커밋 해시에 -dirty가 붙은 채로 찍힌다 (0.2.0 릴리스에서 실제로 그랬다:
# 번들은 f2dce57-dirty·빌드 84, 태그는 3e90c9f·빌드 85).
step "정식 번들 생성"
./scripts/make-app.sh --release > /dev/null
plist=build/MExplorer.app/Contents/Info.plist
ok "build/MExplorer.app — $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist") \
(빌드 $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist"), 채널 release, \
$(/usr/libexec/PlistBuddy -c 'Print :MEGitCommit' "$plist"))"

step "최종 확인"
./scripts/check-version.sh

trap - EXIT
printf '\n%s정식판 %s 준비 완료%s\n' "$c_green" "$new" "$c_off"
printf '원격에 올리려면:  %sgit push --follow-tags origin %s%s\n' "$c_bold" "$branch" "$c_off"
printf '되돌리려면:      %sgit tag -d v%s && git reset --hard HEAD~1%s\n' "$c_bold" "$new" "$c_off"
