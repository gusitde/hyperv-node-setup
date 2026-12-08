"""Blocks other than lists: headings, code, tables, paragraphs."""
import re

from .inline import esc, inline, slug

BLOCK_START = re.compile(r"^(#{1,3} |\||- |\d+\. |```)")


def split_row(line):
    s = line.strip()
    s = s[1:-1] if s.endswith("|") else s[1:]
    return [cell.strip() for cell in s.split("|")]


def read_code(lines, i):
    """The HTML of the fenced block that starts at lines[i], and the index after it."""
    code = []
    i += 1
    while i < len(lines) and not lines[i].startswith("```"):
        code.append(lines[i])
        i += 1
    return "<pre><code>%s</code></pre>" % esc("\n".join(code)), i + 1


def _table_rows(lines, i):
    rows = []
    while i < len(lines) and lines[i].startswith("|"):
        rows.append(split_row(lines[i]))
        i += 1
    return rows, i


def _table_html(head, body, refs):
    cells = lambda tag, row: "".join("<%s>%s</%s>" % (tag, inline(c, refs), tag) for c in row)
    t = ['<div class="table-wrap"><table class="cols-%d">' % len(head),
         "<thead><tr>%s</tr></thead>" % cells("th", head),
         "<tbody>"]
    for row in body:
        if len(row) != len(head):
            raise SystemExit("table row with %d cells, expected %d: %s" % (len(row), len(head), row[0][:40]))
        t.append("<tr>%s</tr>" % cells("td", row))
    t.append("</tbody></table></div>")
    return "\n".join(t)


def read_table(lines, i, refs):
    """The HTML of the table that starts at lines[i], and the index after it."""
    first = lines[i]
    rows, i = _table_rows(lines, i)
    if len(rows) < 2 or not all(re.match(r"^:?-+:?$", c) for c in rows[1]):
        raise SystemExit("table without a separator row near: " + first[:60])
    return _table_html(rows[0], rows[2:], refs), i


def read_text(lines, i):
    """The joined text of the paragraph that starts at lines[i], and the index after it."""
    buf = []
    while i < len(lines) and lines[i].strip() and not BLOCK_START.match(lines[i]):
        buf.append(lines[i].strip())
        i += 1
    return " ".join(buf), i


def heading_html(level, text, refs):
    return '<h%d id="%s">%s</h%d>' % (level, slug(text), inline(text, refs), level)
