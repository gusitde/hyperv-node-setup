"""Cuts the stored console text of one run into cards: one card per task of the wizard (the console says TASK n/m; this
code still calls it a step), and cards for what is not a task
(the start, the first page, the questions, the dry run, the results table, the closing lines).

A card is a dict: kind (start, block, section, question, after, step, table, closing), title, lines, and for a
step also id, name, flags and result. Every line of a card comes from the stored run; nothing is added to it."""
import re

STEP_HEAD = re.compile(r'^  TASK (\d+)/(\d+)  (\S+)  (.+?)((?:  \[[^\]]+\])*)$')
TABLE_MARK = re.compile(r'^  ={72}$')
TABLE_ROW = re.compile(r'^  ([\dMCTIOR]\.\d+[a-c]?) +(.+?) +(OK|DONE|FAIL|SKIP|STOP|LEFT) +(\S+)$')
SECTION = re.compile(r'^==== (.+?) =+$')
BLOCK = re.compile(r'^-- ([^\s-].*?) -{6,}$')
ASK = re.compile(r'^  ASK ')
TYPED = re.compile(r'^  TYPED ')


def new_card(kind, title, lines=None, **more):
    """A card with its lines; a step also has id, name, flags and result."""
    card = {'kind': kind, 'title': title, 'lines': list(lines or [])}
    card.update(more)
    return card


def starts_unit(line, kind):
    """The kind of unit that this line opens, or an empty text (the line goes on in the unit before)."""
    if STEP_HEAD.match(line):
        return 'step'
    if TABLE_MARK.match(line):
        return 'table'
    if BLOCK.match(line):
        return 'block'
    if SECTION.match(line) and kind not in ('step', 'start'):
        return 'section'
    return ''


def unit_of(kind, line):
    """The first card of a unit that a marker line opens."""
    if kind == 'step':
        m = STEP_HEAD.match(line)
        flags = re.findall(r'\[([^\]]+)\]', m.group(5))
        return new_card('step', m.group(4), id=m.group(3), name=m.group(4), flags=flags, result='')
    if kind == 'table':
        return new_card('table', 'Results table', [line])
    if kind == 'block':
        return new_card('block', BLOCK.match(line).group(1), [line])
    return new_card('section', SECTION.match(line).group(1), [line])


def units(lines):
    """The coarse units: the start, then one unit per marker line (block, section, step, results table, closing lines)."""
    found = [new_card('start', 'The start: the banner and the server')]
    for line in lines:
        cur = found[-1]
        kind = starts_unit(line, cur['kind'])
        if kind:
            found.append(unit_of(kind, line))
        elif cur['kind'] == 'table' and cur['lines'][-1].startswith('  totals:'):
            found.append(new_card('closing', 'How it ended', [line]))
        else:
            cur['lines'].append(line)
    return found


def marked_row(line):
    """True for a line of a marked list ("  [ ] 1  Disk1 ..." or "  [x] 1 ...")."""
    return line.startswith('  [ ] ') or line.startswith('  [x] ')


def cut_points(lines):
    """The indexes after which a card ends: an answer, or a marked list. A marked list is shown again after every mark: the
    card ends after the last showing (the one that is not followed by a showing of the list again)."""
    cuts = []
    for at, line in enumerate(lines):
        after = lines[at + 1] if at + 1 < len(lines) else ''
        last_press = line.startswith("  Press a line's key") and not marked_row(after) and at > 0
        if TYPED.match(line) or last_press:
            cuts.append(at + 1)
    return cuts


def trim(lines):
    """The lines without blank lines at the start and the end."""
    first, last = 0, len(lines)
    while first < last and not lines[first].strip():
        first += 1
    while last > first and not lines[last - 1].strip():
        last -= 1
    return lines[first:last]


def short(text):
    """The start of a sentence, for a title: up to a semicolon, a colon, an opening bracket or a question mark."""
    return re.split(r'[;:]| \(|(?<=\?) ', re.sub(r'^ASK +', '', text.strip()))[0].strip()[:80]


def segments(lines):
    """The lines of a unit cut after every answer and after every marked list; the rest is the last segment."""
    out, start = [], 0
    for cut in cut_points(lines) + [len(lines)]:
        part = trim(lines[start:cut])
        if part:
            out.append(part)
        start = cut
    return out


def split_question(part):
    """A segment that ends with an answer: (the text before the question, the question). The question starts after the
    last blank line. A question that starts with its own ASK line, or a note that is an ASK line, is not cut."""
    blanks = [at for at, line in enumerate(part) if not line.strip()]
    if not blanks or ASK.match(part[blanks[-1] + 1]):
        return [], part
    before, region = trim(part[:blanks[-1]]), part[blanks[-1] + 1:]
    if not before:
        return [], region
    return ([], part) if ASK.match(before[0]) else (before, region)


def question_title(part, unit_title):
    """The title of a card that holds a question: its first line after the last blank line, else the question that the card
    starts with ("Which node of the cluster?"), else the unit's title."""
    blanks = [at for at, line in enumerate(part) if not line.strip()]
    region = part[blanks[-1] + 1:] if blanks else part
    if not ASK.match(region[0]):
        return short(region[0])
    body = [x for x in trim(part) if x.strip() and not BLOCK.match(x) and not SECTION.match(x)]
    first = body[0].strip() if body else ''
    return short(first) if first.endswith('?') else unit_title


def list_title(part):
    """The title of a card that holds a marked list: the first sentence of the line above the list, when that line is a
    sentence, else the start of the card."""
    rows = [at for at, line in enumerate(part) if marked_row(line)]
    above = part[rows[0] - 1].strip() if rows and rows[0] > 0 else ''
    return above.split('. ')[0].rstrip('.')[:80] if above.endswith('.') else short(part[0])


def question_cards(unit, part):
    """The cards of a segment that ends with an answer: the text before the question (if any), and the question."""
    before, region = split_question(part)
    out = [new_card(unit['kind'], unit['title'], before)] if before else []
    title = question_title(region, unit['title'])
    return out + [new_card('question' if title != unit['title'] else unit['kind'], title, region)]


def asked_cards(unit, part, asked):
    """The cards of a segment that ends with an answer. A question that follows an earlier answer in the same unit and starts
    with its own ASK line (the choice to go back to the first page) is titled by that line, not by the unit."""
    cards = question_cards(unit, part)
    if asked and ASK.match(part[0]):
        cards[-1].update(kind='question', title=short(part[0]))
    return cards


def cards_of_unit(unit):
    """The cards of one non-step unit."""
    out, asked = [], False
    for part in segments(unit['lines']):
        if TYPED.match(part[-1]):
            out += asked_cards(unit, part, asked)
            asked = True
        elif any(x.startswith('  [x]') for x in part):
            out.append(new_card('question', list_title(part), part))
            asked = True
        else:
            out.append(new_card('after' if asked else unit['kind'], 'After the answer' if asked else unit['title'], part))
    return out


def row_of(line):
    """The results table row of a line: (id, {name, result, time}), or None."""
    m = TABLE_ROW.match(line)
    return (m.group(1), {'name': m.group(2).strip(), 'result': m.group(3), 'time': m.group(4)}) if m else None


def table_rows(cards):
    """The rows of every results table, one list per table: [(id, {name, result, time}), ...]. Every card has a group: the number of
    results tables before it, so a step belongs to the table that follows it."""
    tables, group = [], 0
    for card in cards:
        card['group'] = group
        if card['kind'] == 'table':
            tables.append([r for r in (row_of(x) for x in card['lines']) if r])
            group += 1
    return tables


def parse_run(text):
    """The cards of one stored run, in order. A step gets the result that the results table after it gives it."""
    cards = []
    for unit in units(text.split('\n')[:-1] if text.endswith('\n') else text.split('\n')):
        if unit['kind'] in ('step', 'table'):
            unit['lines'] = trim(unit['lines'])
            cards.append(unit)
        else:
            cards += cards_of_unit(unit) if trim(unit['lines']) else []
    tables = table_rows(cards)
    for card in cards:
        if card['kind'] == 'step':
            rows = dict(tables[card['group']]) if card['group'] < len(tables) else {}
            card['result'] = rows.get(card['id'], {}).get('result', '')
        if card['kind'] == 'table':
            card['title'] = 'Results table: ' + card['lines'][1].strip()
    return cards, tables


def section_lines(text, name, stop=""):
    """The lines of one section of a run (from its ==== line up to the next marker, or up to a line that matches stop),
    without blank lines at the ends."""
    out = None
    for line in text.split('\n'):
        marker = SECTION.match(line) or BLOCK.match(line) or STEP_HEAD.match(line) or TABLE_MARK.match(line)
        if out is not None and (marker or (stop and re.match(stop, line))):
            break
        if out is None and SECTION.match(line) and SECTION.match(line).group(1) == name:
            out = []
        if out is not None:
            out.append(line)
    return trim(out or [])
