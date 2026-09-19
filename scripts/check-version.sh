#!/bin/bash
# 버전이 여러 곳에서 어긋나지 않았는지 확인한다.
#   VERSION 파일 == 생성된 Swift 상수 == 앱 번들 Info.plist == 최신 v* 태그
# CHANGELOG에 [Unreleased] 절이 있는지도 함께 본다.
#
#   --skip-bundle     앱 번들 검사를 건너뛴다 (아직 빌드하지 않은 시점)
#   --skip-tag        태그 검사를 건너뛴다 (릴리스 도중 태그를 붙이기 전)
#   --skip-changelog  CHANGELOG 검사를 건너뛴다 (릴리스 도중 절을 확정하기 전)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

skip_bundle=0; skip_tag=0; skip_changelog=0
for arg in "$@"; do
  case "$arg" in
    --skip-bundle)    skip_bundle=1 ;;
    --skip-tag)       skip_tag=1 ;;
    --skip-changelog) skip_changelog=1 ;;
    *) fail "모르는 옵션: $arg" ;;
  esac
done

version="$(read_version)"
validate_semver "$version"
step "버전 일치 확인 (기준: VERSION = $version)"

# 1. 생성된 Swift 상수
[ -f "$GENERATED_SWIFT" ] || fail "생성 파일이 없다. ./scripts/set-version.sh 를 먼저 돌릴 것"
swift_version="$(sed -n 's/.*static let marketing = "\([^"]*\)".*/\1/p' "$GENERATED_SWIFT")"
[ "$swift_version" = "$version" ] || \
  fail "Version.swift($swift_version)가 VERSION($version)과 다르다. ./scripts/set-version.sh 를 돌릴 것"
ok "Version.swift = $swift_version"

# 2. 앱 번들 Info.plist
plist="$ROOT/build/MExplorer.app/Contents/Info.plist"
if [ "$skip_bundle" -eq 1 ]; then
  warn "앱 번들 검사 건너뜀"
elif [ ! -f "$plist" ]; then
  warn "앱 번들이 없어 건너뜀 (./scripts/make-app.sh 로 만든다)"
else
  bundle_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
  [ "$bundle_version" = "$version" ] || \
    fail "번들 Info.plist($bundle_version)가 VERSION($version)과 다르다. 다시 빌드할 것"
  channel="$(/usr/libexec/PlistBuddy -c 'Print :MEBuildChannel' "$plist" 2>/dev/null || echo '?')"
  ok "Info.plist = $bundle_version (채널 $channel)"
fi

# 3. CHANGELOG
changelog="$ROOT/CHANGELOG.md"
if [ "$skip_changelog" -eq 1 ]; then
  warn "CHANGELOG 검사 건너뜀"
else
grep -q '^## \[Unreleased\]' "$changelog" || fail "CHANGELOG.md에 '## [Unreleased]' 절이 없다"
released="$(grep -m1 -E '^## \[[0-9]+\.[0-9]+\.[0-9]+\]' "$changelog" | sed -E 's/^## \[([^]]*)\].*/\1/')"
[ "$released" = "$version" ] || \
  fail "CHANGELOG 최신 릴리스 절([$released])이 VERSION($version)과 다르다"
ok "CHANGELOG 최신 릴리스 = $released, [Unreleased] 있음"
fi

# 4. git 태그
if [ "$skip_tag" -eq 1 ]; then
  warn "태그 검사 건너뜀"
else
  tag="$(latest_tag)"
  if [ -z "$tag" ]; then
    warn "v* 태그가 없어 건너뜀"
  elif [ "$tag" = "v$version" ]; then
    ok "최신 태그 = $tag"
  else
    fail "최신 태그($tag)가 VERSION(v$version)과 다르다. 릴리스가 끝나지 않았거나 VERSION이 앞서 있다"
  fi
fi

printf '%s버전 일치%s: %s (빌드 %s, %s)\n' "$c_green" "$c_off" "$version" "$(current_build)" "$(commit_short)"
