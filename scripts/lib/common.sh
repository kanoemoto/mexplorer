# 파이프라인 공용 헬퍼. 각 스크립트가 `source`한다.
# 자체 실행용이 아니라 라이브러리이므로 shebang·set 옵션은 호출 측에 맡긴다.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERSION_FILE="$ROOT/VERSION"
GENERATED_SWIFT="$ROOT/Sources/MExplorer/Generated/Version.swift"

c_red=$'\033[31m'; c_green=$'\033[32m'; c_yellow=$'\033[33m'; c_bold=$'\033[1m'; c_off=$'\033[0m'

step()  { printf '%s▸ %s%s\n' "$c_bold" "$*" "$c_off"; }
ok()    { printf '%s  ✓ %s%s\n' "$c_green" "$*" "$c_off"; }
warn()  { printf '%s  ! %s%s\n' "$c_yellow" "$*" "$c_off"; }
fail()  { printf '%s  ✗ %s%s\n' "$c_red" "$*" "$c_off" >&2; exit 1; }

# VERSION 파일의 마케팅 버전. 이 저장소에서 버전의 유일한 출처다.
read_version() {
  [ -f "$VERSION_FILE" ] || fail "VERSION 파일이 없다: $VERSION_FILE"
  tr -d '[:space:]' < "$VERSION_FILE"
}

# x.y.z 형식만 허용한다. 접미사(-beta 등)는 Info.plist 규격과 어긋나므로 받지 않는다.
validate_semver() {
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "버전 형식이 x.y.z가 아니다: $1"
}

# 빌드 번호는 커밋 수. 단조 증가하고 따로 관리할 필요가 없다.
build_number() { git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 0; }
commit_short() { git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown; }
tree_dirty()   { [ -n "$(git -C "$ROOT" status --porcelain 2>/dev/null)" ]; }

# 가장 최근 v* 태그. 없으면 빈 문자열.
latest_tag() { git -C "$ROOT" describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true; }

# 앱이 여러 개 떠 있으면 GUI 확인이 어긋난다 (CLAUDE.md의 GUI 검증 1번).
# 못 읽으면 `unknown`을 준다. 자동화 권한이 없을 때 0을 돌려주면 "확인했고 없다"와
# "확인하지 못했다"가 구분되지 않아 가짜 안심을 준다.
running_instances() {
  local n
  if n="$(osascript -e 'tell application "System Events" to return (count of (every process whose name is "MExplorer"))' 2>/dev/null)" \
     && [ -n "$n" ]; then
    printf '%s' "$n"
  else
    printf 'unknown'
  fi
}
