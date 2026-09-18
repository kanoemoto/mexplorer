#!/bin/bash
# 버전 표시 갱신 파이프라인.
#   ./scripts/set-version.sh          → VERSION을 그대로 두고 파생물만 다시 만든다(동기화)
#   ./scripts/set-version.sh 0.2.0    → VERSION을 바꾸고 파생물을 다시 만든다
#   ./scripts/set-version.sh minor    → major/minor/patch 자동 증가
#
# 버전의 유일한 출처는 루트의 `VERSION` 파일이다. 여기서 아래 두 곳이 파생된다.
#   - Sources/MExplorer/Generated/Version.swift  (swift run 처럼 번들이 없을 때의 표시값)
#   - build/MExplorer.app/Contents/Info.plist    (make-app.sh가 빌드 시점에 주입)
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

current="$(read_version)"
target="$current"

if [ $# -gt 0 ]; then
  case "$1" in
    major|minor|patch)
      IFS=. read -r ma mi pa <<< "$current"
      case "$1" in
        major) target="$((ma + 1)).0.0" ;;
        minor) target="$ma.$((mi + 1)).0" ;;
        patch) target="$ma.$mi.$((pa + 1))" ;;
      esac
      ;;
    *) target="$1" ;;
  esac
fi

validate_semver "$target"

if [ "$target" != "$current" ]; then
  printf '%s\n' "$target" > "$VERSION_FILE"
  step "VERSION $current → $target"
else
  step "VERSION $target (변경 없음, 파생물만 다시 만든다)"
fi

mkdir -p "$(dirname "$GENERATED_SWIFT")"
cat > "$GENERATED_SWIFT" <<SWIFT
// 자동 생성 파일 — 직접 고치지 말 것.
// 루트의 \`VERSION\`에서 \`./scripts/set-version.sh\`가 만든다.
// 번들 Info.plist가 없는 \`swift run\` 실행에서 정보 창이 보여 줄 값이다.

enum AppVersion {
    /// 마케팅 버전 (x.y.z). \`VERSION\` 파일과 항상 같아야 한다.
    static let marketing = "$target"
}
SWIFT
ok "생성: ${GENERATED_SWIFT#$ROOT/}"

# 갱신 직후 스스로 어긋나지 않았는지 확인한다.
"$ROOT/scripts/check-version.sh" --skip-bundle
