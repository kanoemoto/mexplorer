#!/usr/bin/env python3
"""5개 언어의 Localizable.strings 키가 서로 맞는지 확인한다.

en을 기준으로 삼아 나머지 언어에서 빠진 키(missing)와 남은 키(extra)를 찾는다.
키가 없으면 `L()`이 조용히 키 문자열로 폴백하므로 누락이 화면에 드러나지 않는다.
그래서 사람이 눈으로 볼 수 없고 이 검사가 유일한 그물이다.

어긋나면 종료 코드 1.
"""
import re
import sys
from pathlib import Path

BASE = "en"
LANGS = ["ko", "ja", "de", "es"]
RES = Path(__file__).resolve().parent.parent / "Sources/MExplorer/Resources"
KEY = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=', re.M)


def keys(lang):
    path = RES / f"{lang}.lproj/Localizable.strings"
    if not path.exists():
        print(f"  \033[31m✗ 파일 없음: {path}\033[0m", file=sys.stderr)
        sys.exit(1)
    return set(KEY.findall(path.read_text(encoding="utf-8")))


def main():
    base = keys(BASE)
    bad = False
    for lang in LANGS:
        other = keys(lang)
        missing = sorted(base - other)
        extra = sorted(other - base)
        if missing or extra:
            bad = True
            print(f"  \033[31m✗ {lang}\033[0m", file=sys.stderr)
            for k in missing:
                print(f"      빠짐: {k}", file=sys.stderr)
            for k in extra:
                print(f"      남음: {k}", file=sys.stderr)
        else:
            print(f"  \033[32m✓ {lang} ({len(other)}개)\033[0m")
    if bad:
        print("\n\033[31m다국어 키가 어긋난다. en 기준으로 맞출 것.\033[0m", file=sys.stderr)
        return 1
    print(f"  \033[32m✓ 5개 언어 {len(base)}개 키 일치\033[0m")
    return 0


if __name__ == "__main__":
    sys.exit(main())
