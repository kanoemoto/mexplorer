#!/bin/bash
# 목록 동작 검증. 사용: verify-list.sh  (앱은 이 스크립트가 띄운다)
# 합성 드래그는 앱에 닿지 않으므로 드래그는 여기 없다 — README의 사용자 확인 항목 참고.
# 이름 변경 명령은 Actions ▸ Rename…에 있다(File 메뉴 아님) — Return/재클릭으로도 들어간다.
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"; ROOT="$DIR/../.."
D=dev.jxpower.mexplorer
SP=""

# set -e라 안전 확인의 exit 1을 포함해 어디서 실패하든 여기로 온다. trap 없이 끝에서만
# 정리하면 실패 시 실제 dev.jxpower.mexplorer 도메인에 session.left/right 등이 남고 앱도 뜬 채
# 남아, 다음 실행이 지금 지우려는 스크래치 폴더를 계속 가리키게 된다. EXIT마다 돌게 해 둔다.
cleanup() {
    local status=$?
    for k in session.left session.right restoreLastSession arrowKeyNavigation; do
        defaults delete $D $k 2>/dev/null || true
    done
    pkill -x MExplorer 2>/dev/null || true
    [ -n "$SP" ] && rm -rf "$(dirname "$SP")"
    exit $status
}
trap cleanup EXIT

mkdir -p "$DIR/bin"
swiftc -O -o "$DIR/bin/click" "$DIR/click.swift"
swiftc -O -o "$DIR/bin/status" "$DIR/status.swift"
K() { osascript -e "tell application \"System Events\" to tell process \"MExplorer\" to $1"; }

SP=$(mktemp -d)/list; mkdir -p "$SP/SUB"
for n in aaa bbb ccc ddd; do echo $n > "$SP/$n.txt"; done
for i in 1 2 3 4 5 6 7; do echo x > "$SP/SUB/s$i.txt"; done
defaults write $D restoreLastSession -bool true
defaults write $D session.left "$SP"; defaults write $D session.right "$SP"
defaults write $D arrowKeyNavigation -bool true   # 기본 false라 ← 뒤로가기(key code 123)가 안 먹는다
pkill -x MExplorer 2>/dev/null || true; sleep 1
(cd "$ROOT" && bash scripts/make-app.sh >/dev/null)
open "$ROOT/build/MExplorer.app"; sleep 4
osascript -e 'tell application "System Events" to set frontmost of process "MExplorer" to true'; sleep 1

echo "== 안전 확인: 패인이 스크래치를 보는가 =="
"$DIR/bin/status" rows | grep -q "row1 aaa.txt" || { echo "!! 패인이 테스트 폴더가 아님. 중단."; exit 1; }
ROW1=$("$DIR/bin/status" rows | awk '/^row1 /{print $3}' | sed 's/center=//'); X=${ROW1%,*}; Y1=${ROW1#*,}
Y0=$((Y1-20)); Y2=$((Y1+20)); Y3=$((Y1+40))
REGION="$((X-150)),$((Y0-10)),300,90"

echo "== 1) 누르는 즉시 선택 =="
for y in $Y1 $Y3 $Y2; do "$DIR/holdshot.sh" $X $y "$REGION"; sleep 0.6; done

echo "== 2) 더블클릭 → SUB 진입 (7 items) =="
"$DIR/bin/click" $X $Y0 1; sleep 0.08; "$DIR/bin/click" $X $Y0 2; sleep 1.5
"$DIR/bin/status" | head -1
K 'key code 123'; sleep 1   # ← 뒤로 (arrowKeyNavigation 켜둠) — 꺼져 있으면 툴바 뒤로 버튼

echo "== 3) Enter 이름 변경 / Escape 취소 =="
"$DIR/bin/click" $X $Y1 1; sleep 0.6
K 'key code 36'; sleep 0.8; K 'keystroke "renamed"'; sleep 0.3; K 'key code 36'; sleep 1.2
K 'key code 36'; sleep 0.8; K 'keystroke "GHOST"'; sleep 0.3; K 'key code 53'; sleep 0.8
ls "$SP" | tr '\n' ' '; echo "   (renamed.txt 있고 GHOST 없어야)"

echo "== 4) 재클릭 → 편집 / 다른 행 클릭은 편집 안 뜸 =="
"$DIR/bin/click" $X $Y2 1; sleep 0.9; "$DIR/bin/click" $X $Y2 1; sleep 1.1
K 'keystroke "twice"'; sleep 0.3; K 'key code 36'; sleep 1.2
"$DIR/bin/click" $X $Y1 1; sleep 0.7; "$DIR/bin/click" $X $Y3 1; sleep 1.1
K 'keystroke "NOPE"'; sleep 0.3; K 'key code 53'; sleep 0.6
ls "$SP" | tr '\n' ' '; echo "   (twice.txt 있고 NOPE 없어야)"

echo "== 5) ⌘클릭 다중 선택 =="
"$DIR/bin/click" $X $Y1 1; sleep 0.5
osascript -e 'tell application "System Events" to key down command'
"$DIR/bin/click" $X $Y3 1
osascript -e 'tell application "System Events" to key up command'; sleep 0.6
"$DIR/bin/status" | head -1; echo "   (2 of 5 selected 이어야)"

echo "== 끝. 드래그·열 순서·열 숨김 유지는 README의 사용자 확인 항목 =="
# 정리는 위 cleanup() trap이 EXIT 시 한다(성공/실패 공통 경로).
