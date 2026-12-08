"""The converter: Markdown text to the page body, its contents list and its title."""
import re

from .blocks import heading_html, read_code, read_table, read_text
from .inline import esc, inline, slug
from .lists import LIST_ITEM, read_list

REF_LINE = re.compile(r"^\[([a-z0-9]+)\]: (\S+)\s*$")
HEADING = re.compile(r"^(#{1,3}) (.+)$")
FACTOR = re.compile(r"^\*\*(F\d\. [^*]+)\*\*\s*(.*)$")
CALLOUT_START = "**Three decisions for this week.**"


def split_refs(markdown):
    refs, lines = {}, []
    for line in markdown.split("\n"):
        m = REF_LINE.match(line)
        if m:
            refs[m.group(1)] = m.group(2)
        else:
            lines.append(line)
    return refs, lines


class Converter:
    def __init__(self, markdown):
        self.refs, self.lines = split_refs(markdown)
        self.parts, self.toc, self.title = [], [], ""
        self.after_h1 = self.callout_open = False
        self.i = 0

    def run(self):
        blocks = (self._heading, self._code, self._table, self._list)
        while self.i < len(self.lines):
            line = self.lines[self.i]
            if not line.strip():
                self.i += 1
            elif not any(block(line) for block in blocks):
                self._paragraph()
        if self.callout_open:
            self.parts.append("</aside>")
        return self.title, "\n".join(self.parts).replace("<!--TOC-->", self._toc_html())

    def _toc_html(self):
        items = "\n".join('<li><a href="#%s">%s</a></li>' % (sid, esc(text)) for sid, text in self.toc)
        return '<nav class="toc" aria-label="Contents"><p class="toc-title">Contents</p><ul>\n%s\n</ul></nav>' % items

    def _heading(self, line):
        m = HEADING.match(line)
        if not m:
            return False
        level, text = len(m.group(1)), m.group(2).strip()
        if level == 1:
            self.title, self.after_h1 = text, True
            self.parts.append("<h1>%s</h1>" % inline(text, self.refs))
        else:
            if level == 2:
                self.toc.append((slug(text), text))
            self.parts.append(heading_html(level, text, self.refs))
        self.i += 1
        return True

    def _code(self, line):
        if not line.startswith("```"):
            return False
        html_, self.i = read_code(self.lines, self.i)
        self.parts.append(html_)
        return True

    def _table(self, line):
        if not line.startswith("|"):
            return False
        html_, self.i = read_table(self.lines, self.i, self.refs)
        self.parts.append(html_)
        return True

    def _list(self, line):
        m = LIST_ITEM.match(line)
        if not m:
            return False
        html_, self.i = read_list(self.lines, self.i, m, self.refs)
        self.parts.append(html_)
        if self.callout_open:
            self.parts.append("</aside>")
            self.callout_open = False
        return True

    def _paragraph(self):
        text, self.i = read_text(self.lines, self.i)
        factor = FACTOR.match(text)
        if factor:
            self._factor(factor)
        elif self.after_h1:
            self.parts.append('<p class="lede">%s</p>' % inline(text, self.refs))
            self.parts.append("<!--TOC-->")
            self.after_h1 = False
        elif text.startswith(CALLOUT_START):
            self.parts.append('<aside class="callout"><p>%s</p>' % inline(text, self.refs))
            self.callout_open = True
        else:
            self.parts.append("<p>%s</p>" % inline(text, self.refs))

    def _factor(self, factor):
        head = factor.group(1)
        self.parts.append('<h3 id="%s">%s</h3>' % (slug(head)[:2], inline(head, self.refs)))
        if factor.group(2):
            self.parts.append("<p>%s</p>" % inline(factor.group(2), self.refs))


def convert(markdown):
    return Converter(markdown).run()
