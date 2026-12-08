"""The checks of a built page: no Markdown left over, every tag balanced."""
import re
from html.parser import HTMLParser


class Balance(HTMLParser):
    VOID = {"meta", "br", "hr", "img", "link", "input"}

    def __init__(self):
        super().__init__()
        self.stack, self.problems = [], []

    def handle_starttag(self, tag, attrs):
        if tag not in self.VOID:
            self.stack.append(tag)

    def handle_endtag(self, tag):
        if not self.stack or self.stack[-1] != tag:
            self.problems.append("unexpected </%s>" % tag)
        else:
            self.stack.pop()


def check_page(name, body, page):
    """Stops the build with a message when the page has leftover Markdown or broken tags."""
    plain = re.sub(r"<[^>]+>", "", re.sub(r"<pre>.*?</pre>", "", body, flags=re.S))
    leftovers = [mark for mark in ("**", "][", "`", "|--") if mark in plain]
    checker = Balance()
    checker.feed(page)
    if leftovers or checker.problems or checker.stack:
        message = "%s: leftover Markdown %s, tag problems %s, unclosed %s"
        raise SystemExit(message % (name, leftovers, checker.problems[:5], checker.stack[:5]))
