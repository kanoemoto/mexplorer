# 파이프라인 공용 헬퍼. 각 스크립트가 `source`한다.
# 자체 실행용이 아니라 라이브러리이므로 shebang·set 옵션은 호출 측에 맡긴다.

# `${BASH_SOURCE[0]}`는 bash에서만 채워진다. zsh에서 손으로 `source` 하면 비어 있어
# ROOT가 저장소 두 단계 위를 가리키고, 그 상태로 파일을 쓰면 엉뚱한 곳을 건드린다
# (실제로 겪었다: ROOT가 ~/Development 로 잡혔다). 그래서 확인하고 아니면 멈춘다.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../.." && pwd)"
if [ ! -f "$ROOT/Package.swift" ]; then
  printf '\033[31m공용 헬퍼가 저장소 루트를 못 찾았다: %s\033[0m\n' "$ROOT" >&2
  printf '  bash로 실행할 것 (zsh에서 source 하면 BASH_SOURCE가 비어 이렇게 된다).\n' >&2
  return 1 2>/dev/null || exit 1
fi
VERSION_FILE="$ROOT/VERSION"
GENERATED_SWIFT="$ROOT/Sources/MExplorer/Generated/Version.swift"
BUILD_FILE="$ROOT/BUILD_NUMBER"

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

# 빌드 카운터. 루트 `BUILD_NUMBER`에 `<버전> <번호>` 한 줄로 둔다.
# 파일 이름이 `BUILD`가 아닌 이유: macOS 파일 시스템은 기본이 대소문자 구분 없음이라
# 루트의 `build/` 디렉토리와 같은 이름이 되어 파일을 만들 수 없다.
#
# 커밋 수가 아니라 진짜 빌드 횟수다 — 같은 커밋에서 두 번 빌드하면 번호가 두 번 오른다.
# 버전이 바뀌면 1부터 다시 센다(0.2.0 (3) → 버전 올림 → 0.3.0 (1)).
# 저장된 버전과 지금 VERSION을 비교해 판정하므로 VERSION을 손으로 고쳐도 알아서 맞는다.
#
# **커밋하지 않는다**(.gitignore). 빌드할 때마다 작업 트리가 더러워지면 release.sh의
# 깨끗한 트리 검사와 test-build.sh의 확정이 매번 걸린다. 대신 번호는 이 기계에만 있고
# 태그에서 다시 빌드하면 달라진다 — 어느 커밋인지는 `MEGitCommit`이 계속 알려 준다.
_read_build() {
  if [ -f "$BUILD_FILE" ]; then
    awk 'NR==1 { printf "%s %d", ($1 == "" ? "-" : $1), ($2 + 0) }' "$BUILD_FILE"
  else
    printf -- '- 0'
  fi
}

# 이 버전에서 지금까지 몇 번 빌드했는지. 아무것도 바꾸지 않는다.
current_build() {
  local stored n
  read -r stored n <<< "$(_read_build)"
  if [ "$stored" = "$(read_version)" ]; then printf '%s' "$n"; else printf '0'; fi
}

# 빌드 번호를 하나 올려 돌려준다. **make-app.sh만 부른다** — 표시용으로 부르면
# 아무것도 빌드하지 않고 번호만 뛴다.
next_build() {
  local n
  n=$(( $(current_build) + 1 ))
  printf '%s %s\n' "$(read_version)" "$n" > "$BUILD_FILE"
  printf '%s' "$n"
}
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
