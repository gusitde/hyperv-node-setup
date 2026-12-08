"""Inline text: code spans, bold, links and link references."""
import html
import re


def esc(text):
    return html.escape(text, quote=False)


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def anchor(url, label):
    extra = ""
    if "search result only" in label:
        extra = ' class="sro" title="Seen in a search summary; the page itself was not opened"'
    return '<a href="%s"%s target="_blank" rel="noopener">%s</a>' % (
        html.escape(url, quote=True), extra, label)


class Held:
    """Finished markup kept out of the text while later patterns run over it."""

    def __init__(self):
        self.items = []

    def hold(self, markup):
        self.items.append(markup)
        return "\x00%d\x00" % (len(self.items) - 1)

    def restore(self, text):
        return re.sub(r"\x00(\d+)\x00", lambda m: self.items[int(m.group(1))], text)


def _ref_link(held, refs):
    def sub(match):
        url = refs.get(match.group(2))
        if not url:
            raise SystemExit("unknown link reference: [%s]" % match.group(2))
        return held.hold(anchor(url, match.group(1)))
    return sub


def _bare_link(held):
    def sub(match):
        url, tail = match.group(0), ""
        while url[-1] in ".,;:":
            url, tail = url[:-1], url[-1] + tail
        return held.hold(anchor(html.unescape(url), url)) + tail
    return sub


def _web_link(held):
    return lambda m: held.hold(anchor(html.unescape(m.group(2)), m.group(1)))


def _page_link(held):
    return lambda m: held.hold('<a href="%s">%s</a>' % (m.group(2), m.group(1)))


def _prose(part, refs):
    held = Held()
    s = esc(part)
    s = re.sub(r"\[([^\]]+)\]\[([a-z0-9]+)\]", _ref_link(held, refs), s)
    s = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)", _web_link(held), s)
    s = re.sub(r"\[([^\]]+)\]\(([A-Za-z0-9_.-]+\.html)\)", _page_link(held), s)
    s = re.sub(r"https?://[^\s<>)]+", _bare_link(held), s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    return held.restore(s)


def _segment(part, refs):
    if len(part) > 2 and part.startswith("`") and part.endswith("`"):
        return "<code>%s</code>" % esc(part[1:-1])
    return _prose(part, refs)


def inline(text, refs):
    return "".join(_segment(p, refs) for p in re.split(r"(`[^`]+`)", text))
