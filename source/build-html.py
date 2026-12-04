#!/usr/bin/env python3
"""Build GUIDE.html (one folder up) from GUIDE.md next to this script.

Run:  python3 build-html.py
The Markdown files stay the source. The HTML pages are self-contained: no network, no scripts.
"""
import datetime
import html
import re
from html.parser import HTMLParser
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent
PAGES = [
    ("GUIDE.md", "GUIDE.html", "Hyper-V node setup: the guide"),
]
# Pages of the same folder that are not built from Markdown, shown in the link bar.
EXTRA_PAGES = [("WIZARD-MOCKUP.html", "The questions, shown")]
BLOCK_START = re.compile(r"^(#{1,3} |\||- |\d+\. |```)")
LIST_ITEM = re.compile(r"^(-|\d+\.) (.*)$")
SUB_ITEM = re.compile(r"^ {2,4}(-|\d+\.) (.*)$")

CSS = """
:root{--bg:#fbfaf7;--card:#ffffff;--ink:#1d2126;--muted:#5c6670;--line:#e2ded5;
--accent:#0f6b5c;--accent-soft:#e6f2ef;--code:#f1eee7;--zebra:#f6f4ef}
@media (prefers-color-scheme:dark){:root{--bg:#14171a;--card:#1a1e22;--ink:#e6e3dc;--muted:#9aa3ab;
--line:#2d3339;--accent:#5cc2ae;--accent-soft:#1b2d2a;--code:#242a30;--zebra:#181c20}}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;background:var(--bg);color:var(--ink);
font:17px/1.6 system-ui,-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif}
.bar{display:flex;gap:.4rem;flex-wrap:wrap;padding:.6rem 16px;border-bottom:1px solid var(--line);
background:var(--card);font-size:.9rem}
.bar a{color:var(--muted);text-decoration:none;padding:.25rem .7rem;border-radius:999px}
.bar a.here{background:var(--accent-soft);color:var(--accent);font-weight:600}
main{max-width:56rem;margin:0 auto;padding:2.5rem 16px 4rem}
h1,h2,h3{font-family:"Iowan Old Style","Palatino Linotype",Palatino,Georgia,serif;line-height:1.2;
text-wrap:balance}
h1{font-size:2.3rem;margin:0 0 1rem;letter-spacing:-.01em}
h2{font-size:1.55rem;margin:3.2rem 0 .9rem;padding-top:1.1rem;border-top:1px solid var(--line)}
h3{font-size:1.12rem;margin:1.8rem 0 .35rem;color:var(--accent)}
p{margin:.7rem 0;text-wrap:pretty}
.lede{color:var(--muted);font-size:.97rem;border-left:3px solid var(--line);padding-left:1rem}
a{color:var(--accent);text-underline-offset:2px}
a.sro{color:var(--muted);text-decoration-style:dotted}
strong{font-weight:650}
code{font:.86em ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;background:var(--code);
padding:.1em .35em;border-radius:4px;overflow-wrap:anywhere}
ul,ol{padding-left:1.4rem;margin:.6rem 0}
li{margin:.35rem 0}
.toc{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:1rem 1.25rem;margin:1.6rem 0}
.toc-title{margin:0 0 .4rem;font-size:.78rem;letter-spacing:.08em;text-transform:uppercase;color:var(--muted)}
.toc ul{list-style:none;padding:0;margin:0;columns:2;column-gap:2rem;font-size:.95rem}
.toc li{margin:.2rem 0;break-inside:avoid}
.toc a{text-decoration:none}
.toc a:hover{text-decoration:underline}
.callout{background:var(--accent-soft);border-left:4px solid var(--accent);border-radius:8px;
padding:.9rem 1.25rem;margin:1.4rem 0}
.callout p{margin:.2rem 0 .4rem}
.table-wrap{overflow-x:auto;border:1px solid var(--line);border-radius:10px;background:var(--card);margin:1.1rem 0}
table{border-collapse:collapse;width:100%;font-size:.9rem;line-height:1.45}
th,td{text-align:left;vertical-align:top;padding:.6rem .75rem;border-bottom:1px solid var(--line)}
th{background:var(--accent-soft);font-size:.78rem;letter-spacing:.04em;text-transform:uppercase;white-space:nowrap}
tbody tr:nth-child(even){background:var(--zebra)}
tbody tr:last-child td{border-bottom:0}
table.cols-5{min-width:50rem}
table.cols-5 td:first-child{font-weight:650;color:var(--accent);width:2.4rem}
table.cols-3{min-width:34rem}
pre{background:var(--code);border:1px solid var(--line);border-radius:8px;padding:.8rem 1rem;
overflow-x:auto;margin:.7rem 0 1rem}
pre code{background:none;padding:0;font-size:.88rem;line-height:1.5;overflow-wrap:normal;white-space:pre}
table.cols-4{min-width:40rem}
footer{max-width:56rem;margin:0 auto;padding:1.2rem 16px 3rem;color:var(--muted);font-size:.85rem;
border-top:1px solid var(--line)}
@media (max-width:640px){body{font-size:16px}h1{font-size:1.8rem}.toc ul{columns:1}}
@media print{body{background:#fff;font-size:10.5pt}.bar{display:none}main{max-width:none;padding:0}
.table-wrap{overflow:visible;border:0}table.cols-5,table.cols-3{min-width:0}a{color:inherit}
h2{break-after:avoid}tr{break-inside:avoid}}
"""


def esc(text):
    return html.escape(text, quote=False)


def anchor(url, label):
    extra = ""
    if "search result only" in label:
        extra = ' class="sro" title="Seen in a search summary; the page itself was not opened"'
    return '<a href="%s"%s target="_blank" rel="noopener">%s</a>' % (html.escape(url, quote=True), extra, label)


def inline(text, refs):
    out = []
    for part in re.split(r"(`[^`]+`)", text):
        if len(part) > 2 and part.startswith("`") and part.endswith("`"):
            out.append("<code>%s</code>" % esc(part[1:-1]))
            continue
        held = []

        def hold(markup):
            held.append(markup)
            return "\x00%d\x00" % (len(held) - 1)

        def ref_link(match):
            url = refs.get(match.group(2))
            if not url:
                raise SystemExit("unknown link reference: [%s]" % match.group(2))
            return hold(anchor(url, match.group(1)))

        def bare_link(match):
            url, tail = match.group(0), ""
            while url[-1] in ".,;:":
                url, tail = url[:-1], url[-1] + tail
            return hold(anchor(html.unescape(url), url)) + tail

        s = esc(part)
        s = re.sub(r"\[([^\]]+)\]\[([a-z0-9]+)\]", ref_link, s)
        s = re.sub(r"\[([^\]]+)\]\((https?://[^)\s]+)\)", lambda m: hold(anchor(html.unescape(m.group(2)), m.group(1))), s)
        s = re.sub(r"\[([^\]]+)\]\(([A-Za-z0-9_.-]+\.html)\)", lambda m: hold('<a href="%s">%s</a>' % (m.group(2), m.group(1))), s)
        s = re.sub(r"https?://[^\s<>)]+", bare_link, s)
        s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
        s = re.sub(r"\x00(\d+)\x00", lambda m: held[int(m.group(1))], s)
        out.append(s)
    return "".join(out)


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def split_row(line):
    s = line.strip()
    s = s[1:-1] if s.endswith("|") else s[1:]
    return [cell.strip() for cell in s.split("|")]


def convert(markdown):
    refs, lines = {}, []
    for line in markdown.split("\n"):
        m = re.match(r"^\[([a-z0-9]+)\]: (\S+)\s*$", line)
        if m:
            refs[m.group(1)] = m.group(2)
        else:
            lines.append(line)

    parts, toc, title = [], [], ""
    after_h1 = callout_open = False
    i, n = 0, len(lines)
    while i < n:
        line = lines[i]
        if not line.strip():
            i += 1
            continue

        m = re.match(r"^(#{1,3}) (.+)$", line)
        if m:
            level, text = len(m.group(1)), m.group(2).strip()
            if level == 1:
                title = text
                parts.append("<h1>%s</h1>" % inline(text, refs))
                after_h1 = True
            else:
                if level == 2:
                    toc.append((slug(text), text))
                parts.append('<h%d id="%s">%s</h%d>' % (level, slug(text), inline(text, refs), level))
            i += 1
            continue

        if line.startswith("```"):
            code = []
            i += 1
            while i < n and not lines[i].startswith("```"):
                code.append(lines[i])
                i += 1
            i += 1
            parts.append("<pre><code>%s</code></pre>" % esc("\n".join(code)))
            continue

        if line.startswith("|"):
            rows = []
            while i < n and lines[i].startswith("|"):
                rows.append(split_row(lines[i]))
                i += 1
            if len(rows) < 2 or not all(re.match(r"^:?-+:?$", c) for c in rows[1]):
                raise SystemExit("table without a separator row near: " + line[:60])
            head, body = rows[0], rows[2:]
            t = ['<div class="table-wrap"><table class="cols-%d">' % len(head),
                 "<thead><tr>%s</tr></thead>" % "".join("<th>%s</th>" % inline(c, refs) for c in head),
                 "<tbody>"]
            for row in body:
                if len(row) != len(head):
                    raise SystemExit("table row with %d cells, expected %d: %s" % (len(row), len(head), row[0][:40]))
                t.append("<tr>%s</tr>" % "".join("<td>%s</td>" % inline(c, refs) for c in row))
            t.append("</tbody></table></div>")
            parts.append("\n".join(t))
            continue

        m = LIST_ITEM.match(line)
        if m:
            # One level of nesting: an item may hold a sub-list (2 to 4 spaces in) and, after a
            # blank line, indented paragraphs. A blank line followed by anything else ends the list.
            ordered, items = m.group(1) != "-", []
            start = int(m.group(1).rstrip(".")) if ordered else 1
            last = None
            while i < n:
                cur = lines[i]
                m2 = LIST_ITEM.match(cur)
                if m2 and (m2.group(1) != "-") == ordered:
                    items.append({"text": m2.group(2), "subs": [], "sub_ordered": False, "after": []})
                    last = "text"
                elif items and SUB_ITEM.match(cur):
                    ms = SUB_ITEM.match(cur)
                    items[-1]["sub_ordered"] = ms.group(1) != "-"
                    items[-1]["subs"].append(ms.group(2))
                    last = "sub"
                elif items and cur.startswith("  ") and cur.strip() and not cur.lstrip().startswith("```"):
                    it = items[-1]
                    if last == "after":
                        it["after"][-1] += " " + cur.strip()
                    elif last == "sub":
                        it["subs"][-1] += " " + cur.strip()
                    else:
                        it["text"] += " " + cur.strip()
                elif items and not cur.strip():
                    j = i
                    while j < n and not lines[j].strip():
                        j += 1
                    nxt = lines[j] if j < n else ""
                    if nxt.startswith("  ") and not nxt.lstrip().startswith("```"):
                        if not SUB_ITEM.match(nxt):
                            items[-1]["after"].append("")
                            last = "after"
                        i = j
                        continue
                    break
                else:
                    break
                i += 1
            tag = "ol" if ordered else "ul"
            open_tag = '<ol start="%d">' % start if ordered and start != 1 else "<%s>" % tag
            out = []
            for it in items:
                body = inline(it["text"], refs)
                if it["subs"]:
                    st = "ol" if it["sub_ordered"] else "ul"
                    body += "<%s>%s</%s>" % (st, "".join("<li>%s</li>" % inline(x, refs) for x in it["subs"]), st)
                body += "".join("<p>%s</p>" % inline(x.strip(), refs) for x in it["after"] if x.strip())
                out.append("<li>%s</li>" % body)
            parts.append("%s\n%s\n</%s>" % (open_tag, "\n".join(out), tag))
            if callout_open:
                parts.append("</aside>")
                callout_open = False
            continue

        buf = []
        while i < n and lines[i].strip() and not BLOCK_START.match(lines[i]):
            buf.append(lines[i].strip())
            i += 1
        text = " ".join(buf)
        factor = re.match(r"^\*\*(F\d\. [^*]+)\*\*\s*(.*)$", text)
        if factor:
            parts.append('<h3 id="%s">%s</h3>' % (slug(factor.group(1))[:2], inline(factor.group(1), refs)))
            if factor.group(2):
                parts.append("<p>%s</p>" % inline(factor.group(2), refs))
        elif after_h1:
            parts.append('<p class="lede">%s</p>' % inline(text, refs))
            parts.append("<!--TOC-->")
            after_h1 = False
        elif text.startswith("**Three decisions for this week.**"):
            parts.append('<aside class="callout"><p>%s</p>' % inline(text, refs))
            callout_open = True
        else:
            parts.append("<p>%s</p>" % inline(text, refs))

    if callout_open:
        parts.append("</aside>")
    toc_html = '<nav class="toc" aria-label="Contents"><p class="toc-title">Contents</p><ul>\n%s\n</ul></nav>' % "\n".join(
        '<li><a href="#%s">%s</a></li>' % (sid, esc(text)) for sid, text in toc)
    return title, "\n".join(parts).replace("<!--TOC-->", toc_html)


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


def build():
    today = datetime.date.today().strftime("%d %B %Y").lstrip("0")
    for src, dst, _ in PAGES:
        title, body = convert((HERE / src).read_text(encoding="utf-8"))
        bar = "".join('<a href="%s"%s>%s</a>' % (d, ' class="here" aria-current="page"' if d == dst else "", label)
                      for _, d, label in PAGES) + "".join('<a href="%s">%s</a>' % (d, label) for d, label in EXTRA_PAGES)
        page = ("<!doctype html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
                "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
                "<title>%s</title>\n<style>%s</style>\n</head>\n<body>\n<header class=\"bar\">%s</header>\n"
                "<main>\n%s\n</main>\n<footer>Built from %s on %s. A local file: nothing in it is loaded from the internet.</footer>\n"
                "</body>\n</html>\n") % (esc(title), CSS, bar, body, src, today)

        plain = re.sub(r"<[^>]+>", "", re.sub(r"<pre>.*?</pre>", "", body, flags=re.S))
        leftovers = [mark for mark in ("**", "][", "`", "|--") if mark in plain]
        checker = Balance()
        checker.feed(page)
        if leftovers or checker.problems or checker.stack:
            raise SystemExit("%s: leftover Markdown %s, tag problems %s, unclosed %s"
                             % (dst, leftovers, checker.problems[:5], checker.stack[:5]))
        (OUT / dst).write_text(page, encoding="utf-8")
        print("%s: %d bytes, %d links, %d tables, %d sections" % (
            dst, len(page.encode("utf-8")), page.count("<a href=\"http"), page.count("<table"), page.count("<h2 ")))


if __name__ == "__main__":
    build()
