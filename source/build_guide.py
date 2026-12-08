#!/usr/bin/env python3
"""Build GUIDE.html (one folder up) from the chapters in guide/, read in name order.

Run:    python3 build_guide.py
Check:  python3 build_guide.py --check   writes nothing; exit 1 when GUIDE.html differs from the sources.
The page is self-contained: no network, no scripts. The date in its footer is today's, or the
date given in the environment variable GUIDE_BUILD_DATE (for example "7 December 2026").
"""
import datetime
import os
import sys
from pathlib import Path

from guidelib.check import check_page
from guidelib.convert import convert
from guidelib.page import PAGES, frame

HERE = Path(__file__).resolve().parent
OUT = HERE.parent


def read_chapters():
    names = sorted(p for p in (HERE / "guide").glob("*.md"))
    return "".join(p.read_text(encoding="utf-8") for p in names)


def build_page(date=None):
    """The finished page and its summary line."""
    src, dst, _ = PAGES[0]
    date = date or os.environ.get("GUIDE_BUILD_DATE") or datetime.date.today().strftime("%d %B %Y").lstrip("0")
    title, body = convert(read_chapters())
    page = frame(title, body, src, dst, date)
    check_page(dst, body, page)
    summary = "%s: %d bytes, %d links, %d tables, %d sections" % (
        dst, len(page.encode("utf-8")), page.count("<a href=\"http"), page.count("<table"), page.count("<h2 "))
    return page, summary


def main(args):
    page, summary = build_page()
    target = OUT / PAGES[0][1]
    if "--check" in args:
        same = target.exists() and target.read_text(encoding="utf-8") == page
        print("GUIDE.html is up to date" if same else "GUIDE.html differs from the sources")
        return 0 if same else 1
    target.write_text(page, encoding="utf-8")
    print(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
