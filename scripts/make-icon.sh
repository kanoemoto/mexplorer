#!/bin/bash
# 1024x1024 PNG 한 장 → AppIcon.icns
# 사용: ./scripts/make-icon.sh [원본.png] [출력.icns]
set -euo pipefail
cd "$(dirname "$0")/.."

SRC=${1:-Assets/AppIcon.png}
OUT=${2:-build/AppIcon.icns}

if [ ! -f "$SRC" ]; then
  echo "아이콘 원본이 없다: $SRC" >&2
  echo "1024x1024 PNG를 그 경로에 두면 된다 (규격은 Assets/README.md)" >&2
  exit 1
fi

# 합성 단계가 1024로 정규화하므로 원화는 "정사각이고 충분히 큰가"만 보면 된다
W=$(sips -g pixelWidth "$SRC" | awk '/pixelWidth:/ {print $2}')
H=$(sips -g pixelHeight "$SRC" | awk '/pixelHeight:/ {print $2}')
if [ "$W" != "$H" ]; then
  echo "경고: 원화가 정사각이 아니다 (${W}x${H}) — 가운데를 잘라 쓴다" >&2
fi
if [ "$W" -lt 1024 ]; then
  echo "경고: 원화가 1024보다 작다 (${W}px) — 확대되어 흐려진다" >&2
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"

# 원화를 macOS 규격(824 스퀘어클 + 사방 100px 여백 + 그림자)으로 합성한다.
# 원화 쪽에서 모양·여백을 맞출 필요가 없다.
COMPOSED="$WORK/composed.png"
swift scripts/compose-icon.swift "$SRC" "$COMPOSED"
SRC="$COMPOSED"

# iconutil이 요구하는 고정 파일명 10종
while IFS=' ' read -r px name; do
  [ -z "$px" ] && continue
  sips -z "$px" "$px" "$SRC" --out "$ICONSET/$name.png" >/dev/null
done <<'SIZES'
16 icon_16x16
32 icon_16x16@2x
32 icon_32x32
64 icon_32x32@2x
128 icon_128x128
256 icon_128x128@2x
256 icon_256x256
512 icon_256x256@2x
512 icon_512x512
1024 icon_512x512@2x
SIZES

mkdir -p "$(dirname "$OUT")"
iconutil -c icns "$ICONSET" -o "$OUT"
echo "생성 완료: $OUT"
