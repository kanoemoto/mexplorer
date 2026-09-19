#!/bin/bash
# release 빌드 후 build/MExplorer.app 번들 생성.
# 버전은 루트 `VERSION`에서 읽어 Info.plist에 주입한다 — 여기에 숫자를 적지 말 것.
#
#   ./scripts/make-app.sh              → 채널 release
#   ./scripts/make-app.sh --test       → 채널 test (정보 창에 커밋 해시까지 표시)
#
# 번들 ID는 채널과 무관하게 dev.jxpower.mexplorer 하나로 둔다. 채널마다 바꾸면
# UserDefaults 도메인이 갈라져 `defaults read dev.jxpower.mexplorer` 진단이 어긋난다.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
cd "$ROOT"

CHANNEL=release
for arg in "$@"; do
  case "$arg" in
    --test)    CHANNEL=test ;;
    --release) CHANNEL=release ;;
    *) fail "모르는 옵션: $arg" ;;
  esac
done

VERSION="$(read_version)"
validate_semver "$VERSION"
# 빌드할 때마다 하나 오른다. 버전이 바뀌면 1부터 다시.
BUILD="$(next_build)"
COMMIT="$(commit_short)"
tree_dirty && COMMIT="$COMMIT-dirty"

swift build -c release

APP=build/MExplorer.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp .build/release/MExplorer "$APP/Contents/MacOS/MExplorer"
# SPM 리소스 번들(로컬라이제이션 문자열) 포함
if [ -d .build/release/MExplorer_MExplorer.bundle ]; then
  cp -R .build/release/MExplorer_MExplorer.bundle "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>MExplorer</string>
	<key>CFBundleIdentifier</key>
	<string>dev.jxpower.mexplorer</string>
	<key>CFBundleName</key>
	<string>MExplorer</string>
	<key>CFBundleDisplayName</key>
	<string>MExplorer</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>0.0.0</string>
	<key>CFBundleVersion</key>
	<string>0</string>
	<key>MEBuildChannel</key>
	<string>release</string>
	<key>MEGitCommit</key>
	<string>unknown</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string></string>
</dict>
</plist>
PLIST

# 위 heredoc의 값은 자리표시자다. 실제 값은 VERSION과 git에서 와서 여기서 덮어쓴다.
plist="$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$plist"
/usr/libexec/PlistBuddy -c "Set :MEBuildChannel $CHANNEL" "$plist"
/usr/libexec/PlistBuddy -c "Set :MEGitCommit $COMMIT" "$plist"

# 아이콘 원본이 있으면 .icns로 변환해 넣는다 (없으면 아이콘 없이 그대로 진행)
ICON_SRC=Assets/AppIcon.png
if [ -f "$ICON_SRC" ]; then
  ./scripts/make-icon.sh "$ICON_SRC" "$APP/Contents/Resources/AppIcon.icns" >/dev/null
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$plist" >/dev/null
  echo "아이콘 포함: AppIcon.icns"
fi

codesign --force --sign - "$APP" 2>/dev/null || true
echo "생성 완료: $APP  —  $VERSION (빌드 $BUILD, 채널 $CHANNEL, $COMMIT)"
