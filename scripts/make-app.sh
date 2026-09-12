#!/bin/bash
# release 빌드 후 build/MExplorer.app 번들 생성
set -euo pipefail
cd "$(dirname "$0")/.."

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
	<string>1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>LSMinimumSystemVersion</key>
	<string>14.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSHumanReadableCopyright</key>
	<string></string>
</dict>
</plist>
PLIST

# 아이콘 원본이 있으면 .icns로 변환해 넣는다 (없으면 아이콘 없이 그대로 진행)
ICON_SRC=Assets/AppIcon.png
if [ -f "$ICON_SRC" ]; then
  ./scripts/make-icon.sh "$ICON_SRC" "$APP/Contents/Resources/AppIcon.icns" >/dev/null
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" >/dev/null
  echo "아이콘 포함: AppIcon.icns"
fi

codesign --force --sign - "$APP" 2>/dev/null || true
echo "생성 완료: $APP"
