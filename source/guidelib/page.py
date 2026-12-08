"""The page frame: head, style, link bar, footer."""
from pathlib import Path

from .inline import esc

PAGES = [("the chapters in source/guide", "GUIDE.html", "Hyper-V node setup: the guide")]
# Pages of the same folder that are not built from Markdown, shown in the link bar.
EXTRA_PAGES = [("WIZARD-MOCKUP.html", "The questions, shown")]
CSS_FILE = Path(__file__).resolve().parent / "page.css"
HEAD = ("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
        "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
        "<title>%s</title>\n<style>%s</style>\n</head>\n<body>\n<header class=\"bar\">%s</header>\n"
        "<main>\n%s\n</main>\n"
        "<footer>Built from %s on %s. A local file: nothing in it is loaded from the internet.</footer>\n"
        "</body>\n</html>\n")


def link_bar(dst):
    here = ' class="here" aria-current="page"'
    mine = "".join('<a href="%s"%s>%s</a>' % (d, here if d == dst else "", label) for _, d, label in PAGES)
    return mine + "".join('<a href="%s">%s</a>' % (d, label) for d, label in EXTRA_PAGES)


def frame(title, body, src, dst, today):
    css = CSS_FILE.read_text(encoding="utf-8")
    return HEAD % (esc(title), css, link_bar(dst), body, src, today)
