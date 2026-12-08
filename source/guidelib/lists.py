"""Lists: one level of nesting, an item may hold a sub-list and indented paragraphs."""
import re

from .inline import inline

LIST_ITEM = re.compile(r"^(-|\d+\.) (.*)$")
SUB_ITEM = re.compile(r"^ {2,4}(-|\d+\.) (.*)$")


def _is_plain_indent(line):
    return line.startswith("  ") and not line.lstrip().startswith("```")


class ListReader:
    """Reads the lines of one list; a blank line followed by anything else ends it."""

    def __init__(self, lines, i, ordered):
        self.lines, self.i, self.ordered = lines, i, ordered
        self.items, self.last = [], None

    def read(self):
        while self.i < len(self.lines):
            if not self._step():
                break
        return self.items

    def _step(self):
        cur = self.lines[self.i]
        for handler in (self._new_item, self._sub_item, self._continuation, self._blank):
            verdict = handler(cur)
            if verdict is not None:
                return verdict
        return False

    def _new_item(self, cur):
        m = LIST_ITEM.match(cur)
        if not (m and (m.group(1) != "-") == self.ordered):
            return None
        self.items.append({"text": m.group(2), "subs": [], "sub_ordered": False, "after": []})
        self.last = "text"
        self.i += 1
        return True

    def _sub_item(self, cur):
        m = SUB_ITEM.match(cur)
        if not (self.items and m):
            return None
        self.items[-1]["sub_ordered"] = m.group(1) != "-"
        self.items[-1]["subs"].append(m.group(2))
        self.last = "sub"
        self.i += 1
        return True

    def _continuation(self, cur):
        if not (self.items and cur.startswith("  ") and cur.strip() and not cur.lstrip().startswith("```")):
            return None
        it, more = self.items[-1], " " + cur.strip()
        if self.last == "after":
            it["after"][-1] += more
        elif self.last == "sub":
            it["subs"][-1] += more
        else:
            it["text"] += more
        self.i += 1
        return True

    def _blank(self, cur):
        if not (self.items and not cur.strip()):
            return None
        j = self.i
        while j < len(self.lines) and not self.lines[j].strip():
            j += 1
        nxt = self.lines[j] if j < len(self.lines) else ""
        if not _is_plain_indent(nxt):
            return False
        if not SUB_ITEM.match(nxt):
            self.items[-1]["after"].append("")
            self.last = "after"
        self.i = j
        return True


def _render_item(it, refs):
    body = inline(it["text"], refs)
    if it["subs"]:
        tag = "ol" if it["sub_ordered"] else "ul"
        subs = "".join("<li>%s</li>" % inline(x, refs) for x in it["subs"])
        body += "<%s>%s</%s>" % (tag, subs, tag)
    body += "".join("<p>%s</p>" % inline(x.strip(), refs) for x in it["after"] if x.strip())
    return "<li>%s</li>" % body


def read_list(lines, i, first_match, refs):
    """The HTML of the list that starts at lines[i], and the index after it."""
    ordered = first_match.group(1) != "-"
    start = int(first_match.group(1).rstrip(".")) if ordered else 1
    reader = ListReader(lines, i, ordered)
    items = reader.read()
    tag = "ol" if ordered else "ul"
    open_tag = '<ol start="%d">' % start if ordered and start != 1 else "<%s>" % tag
    out = "\n".join(_render_item(it, refs) for it in items)
    return "%s\n%s\n</%s>" % (open_tag, out, tag), reader.i
