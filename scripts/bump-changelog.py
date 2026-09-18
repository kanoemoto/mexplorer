#!/usr/bin/env python3
"""CHANGELOG.md의 [Unreleased] 절을 릴리스 절로 확정한다.

    ./scripts/bump-changelog.py 0.2.0            # 오늘 날짜로 확정
    ./scripts/bump-changelog.py 0.2.0 --check    # 바꾸지 않고 확정 가능한지만 본다

하는 일
  1. `## [Unreleased]` 아래 내용을 `## [x.y.z] - YYYY-MM-DD` 절로 옮긴다.
  2. 빈 `## [Unreleased]`를 맨 위에 다시 만든다.
  3. 문서 끝 링크 각주에 새 버전 줄을 넣는다 (URL은 git 원격에서 끌어온다).

내용이 없는 [Unreleased]는 릴리스할 것이 없다는 뜻이라 오류로 막는다.
"""
import argparse
import datetime
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHANGELOG = ROOT / "CHANGELOG.md"


def repo_url():
    """git 원격을 https 형태로 바꾼다. 원격이 없으면 None."""
    try:
        remote = subprocess.run(
            ["git", "-C", str(ROOT), "remote", "get-url", "origin"],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
    except subprocess.CalledProcessError:
        return None
    m = re.match(r"(?:git@([^:]+):|https://([^/]+)/)(.+?)(?:\.git)?$", remote)
    if not m:
        return None
    host = m.group(1) or m.group(2)
    return f"https://{host}/{m.group(3)}"


def split_unreleased(text):
    """([Unreleased] 앞부분, [Unreleased] 안의 내용, 그 뒤 나머지)로 가른다."""
    start = re.search(r"^## \[Unreleased\][^\n]*\n", text, re.M)
    if not start:
        sys.exit("CHANGELOG.md에 '## [Unreleased]' 절이 없다.")
    after = text[start.end():]
    nxt = re.search(r"^## ", after, re.M)
    body = after[: nxt.start()] if nxt else after
    rest = after[nxt.start():] if nxt else ""
    return text[: start.end()], body, rest


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("version")
    ap.add_argument("--date", default=datetime.date.today().isoformat())
    ap.add_argument("--check", action="store_true", help="파일을 바꾸지 않고 확인만 한다")
    args = ap.parse_args()

    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        sys.exit(f"버전 형식이 x.y.z가 아니다: {args.version}")

    text = CHANGELOG.read_text(encoding="utf-8")
    header, body, rest = split_unreleased(text)

    if not body.strip():
        sys.exit("[Unreleased]가 비어 있다. 릴리스할 변경 기록이 없다.")
    if re.search(rf"^## \[{re.escape(args.version)}\]", text, re.M):
        sys.exit(f"[{args.version}] 절이 이미 있다.")

    if args.check:
        lines = len([l for l in body.strip().splitlines() if l.strip()])
        print(f"  확정 가능: [Unreleased] {lines}줄 → [{args.version}] - {args.date}")
        return 0

    new = (
        header
        + "\n"
        + f"## [{args.version}] - {args.date}\n"
        + body.rstrip("\n")
        + "\n\n"
        + rest
    )

    # 링크 각주. 기존 각주 블록이 있으면 그 맨 위에, 없으면 문서 끝에 붙인다.
    url = repo_url()
    if url:
        link = f"[{args.version}]: {url}/releases/tag/v{args.version}"
        existing = re.search(r"^\[\d+\.\d+\.\d+\]: .*$", new, re.M)
        if existing:
            new = new[: existing.start()] + link + "\n" + new[existing.start():]
        else:
            new = new.rstrip("\n") + "\n\n" + link + "\n"

    CHANGELOG.write_text(new, encoding="utf-8")
    print(f"  CHANGELOG 확정: [Unreleased] → [{args.version}] - {args.date}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
