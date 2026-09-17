#!/bin/bash
# 사용: holdshot.sh <x> <y> <캡처영역 x,y,w,h>
# 마우스를 누른 채 캡처해 "즉시 / 뗄 때만 / 무반응"을 판정한다. 영역은 선택이 옮겨갈 행들을 모두 덮어야 한다.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"; X=$1; Y=$2; R=$3; OUT=$(mktemp -d)
screencapture -o -x -R "$R" "$OUT/0.png"
"$DIR/bin/click" "$X" "$Y" 1 down
screencapture -o -x -R "$R" "$OUT/1.png"
"$DIR/bin/click" "$X" "$Y" 1 up
sleep 0.5
screencapture -o -x -R "$R" "$OUT/2.png"
python3 - "$OUT" <<'PY'
import sys, hashlib
d = sys.argv[1]; h = lambda n: hashlib.md5(open(f"{d}/{n}.png", "rb").read()).hexdigest()
b, m, u = h(0), h(1), h(2)
print("즉시" if m != b else ("뗄 때만" if u != b else "무반응"))
PY
