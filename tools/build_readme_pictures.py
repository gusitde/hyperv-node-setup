#!/usr/bin/env python3
"""Builds the console pictures of the README (SVG files) from the stored runs.

  python3 -B tools/build_readme_pictures.py           writes docs/img/<name>.svg for each picture
  python3 -B tools/build_readme_pictures.py --check   writes nothing; exit 1 when a file is not what the runs give now

The pictures are named in source/readme/pictures.json: the run, a pattern for the first line, a pattern for the last
line (or a number of lines) and the title of the window. Every line in a picture is a line of a stored run in
source/dryrun/runs/, captured from the real code by the end-to-end tests: nothing of it is typed here. A line longer
than 110 characters is wrapped at a space; the status word at the start of a line gets the colour of the dry run page.
The same input gives the same bytes. Standard library only.
"""
import argparse
import json
import os
import re
import sys
import xml.etree.ElementTree as ElementTree

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
CONFIG = os.path.join(PROJECT, 'source', 'readme', 'pictures.json')
RUNS = os.path.join(PROJECT, 'source', 'dryrun', 'runs')
OUT = os.path.join(PROJECT, 'docs', 'img')

WRAP, MIN_ROWS, MAX_ROWS = 110, 16, 34
FONT = 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace'
FONT_SIZE, LINE_H, PAD_X, PAD_TOP, PAD_BOTTOM, BAR_H, RADIUS = 13, 18, 16, 14, 16, 30, 10
# The width of one character at 13 px: 0.6 em, written as 39/5 so that every size is a whole number.
CHAR_W_NUM, CHAR_W_DEN = 39, 5

# The console colours of the dry run page (source/dryrun/css/10-theme.css, the --term-* values).
COLOURS = {'bg': '#11161b', 'bar': '#232b33', 'ink': '#d5dce2', 'dim': '#7b8792', 'ok': '#5fd0a8', 'ask': '#f2c14e',
           'warn': '#f39a4b', 'info': '#9aa6b1', 'cyan': '#6cc4e0', 'fail': '#ff7b72', 'white': '#ffffff'}
# The colour of each status word, as on the dry run page (source/dryrunlib/render.py); STEP and TYPED added.
WORDS = {'OK': 'ok', 'PASS': 'ok', 'DONE': 'ok', 'INFO': 'info', 'WARN': 'warn', 'STOP': 'warn', 'ASK': 'ask', 'FAIL': 'fail',
         'TODO': 'cyan', 'SKIP': 'dim', 'LEFT': 'dim', 'STEP': 'cyan', 'TYPED': 'ask'}

STATUS = re.compile(r'^(  )(' + '|'.join(WORDS) + r')( +.*|)$')
ROW = re.compile(r'^(  [\dMCTIOR]\.\d[a-c]? +.+? +)(OK|DONE|FAIL|SKIP|STOP|LEFT)( +\S+)$')
LABEL = re.compile(r'^( +)(What|Why|Command):(.*)$')
SECTION = re.compile(r'^(====.*|-- \S.*\S -{2,}|  ={72})$')
BAR = re.compile(r'^  \[[' + chr(0x2588) + chr(0x2591) + r']+\]  \d+/\d+ steps')
TEXT_START = re.compile(r'^(  (?:' + '|'.join(WORDS) + r') +| +(?:What|Why|Command): +| *)')
SAFE_NAME = re.compile(r'^[a-z0-9][a-z0-9-]*$')
SAFE_RUN = re.compile(r'^run\d+\.txt$')


class PictureError(Exception):
    """A picture that cannot be built as it is described."""


def esc(text):
    """XML-safe ASCII text: the markup characters escaped, every other character above 127 as its code."""
    if any(ord(c) < 32 for c in text):
        raise PictureError('a line holds a control character')
    text = text.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;').replace('"', '&quot;')
    return text.encode('ascii', 'xmlcharrefreplace').decode('ascii')


def read_run(name):
    """The lines of a stored run, line ends taken off."""
    with open(os.path.join(RUNS, name), encoding='utf-8', newline='') as handle:
        return handle.read().replace('\r\n', '\n').split('\n')


def find(lines, pattern, start, what):
    """The index of the first line from `start` on that matches `pattern`."""
    rx = re.compile(pattern)
    for index in range(start, len(lines)):
        if rx.search(lines[index]):
            return index
    raise PictureError('no line matches the %s pattern %r' % (what, pattern))


def pick(pic, lines):
    """The first and the last index of the lines of a picture in its run."""
    first = find(lines, pic['first'], 0, 'first')
    if 'last' in pic:
        last = find(lines, pic['last'], first, 'last')
    else:
        last = first + int(pic['count']) - 1
    if last >= len(lines):
        raise PictureError('the run has fewer lines than the picture needs')
    return first, last


def console_lines(chosen, joins):
    """The lines as the console shows them: run lines that the code writes as one line (one_line) are put together."""
    spans = dict((int(a), int(b)) for a, b in joins)
    out, index = [], 0
    while index < len(chosen):
        end = spans.get(index, index)
        out.append(''.join(chosen[index:end + 1]))
        index = end + 1
    return out


def wrap(line):
    """A line cut into rows of at most WRAP characters at a space; the rows after the first start where its text does."""
    if len(line) <= WRAP:
        return [line]
    indent = ' ' * min(len(TEXT_START.match(line).group(1)), 40)
    rows, rest = [], line
    while len(rest) > WRAP:
        cut = rest.rfind(' ', len(indent) + 1, WRAP + 1)
        if cut <= len(indent):
            rows.append(rest[:WRAP])
            rest = indent + rest[WRAP:]
            continue
        rows.append(rest[:cut].rstrip(' '))
        rest = indent + rest[cut:].lstrip(' ')
    rows.append(rest)
    return rows


def pieces(row):
    """A first row as pieces of (text, colour, bold): the status word, a label, a section or a bar in its colour."""
    m = STATUS.match(row)
    if m and m.group(2) == 'TYPED':
        return [(m.group(1), None, False), ('TYPED', 'ask', False), (m.group(3), 'white', True)]
    if m:
        return [(m.group(1), None, False), (m.group(2), WORDS[m.group(2)], m.group(2) == 'STEP'), (m.group(3), None, False)]
    m = ROW.match(row)
    if m:
        return [(m.group(1), None, False), (m.group(2), WORDS[m.group(2)], False), (m.group(3), None, False)]
    m = LABEL.match(row)
    if m:
        return [(m.group(1), None, False), (m.group(2) + ':', 'white', True), (m.group(3), None, False)]
    if SECTION.match(row):
        return [(row, 'cyan', False)]
    if BAR.match(row):
        return [(row, 'dim', False)]
    return [(row, None, False)]


def tspans(parts):
    """The pieces of a row as SVG text: plain text, or a tspan with its colour."""
    out = []
    for text, colour, bold in parts:
        if not text:
            continue
        if colour is None and not bold:
            out.append(esc(text))
            continue
        weight = ' font-weight="700"' if bold else ''
        out.append('<tspan fill="%s"%s>%s</tspan>' % (COLOURS[colour or 'ink'], weight, esc(text)))
    return ''.join(out)


def rows_of(lines):
    """The rows of the picture: (text, True for the first row of a console line)."""
    rows = []
    for line in lines:
        parts = wrap(line)
        rows.append((parts[0], True))
        rows += [(p, False) for p in parts[1:]]
    return rows


def frame(width, height, title):
    """The window: rounded corners, a plain title bar with the title, the near-black console under it."""
    inner = width - 2 * RADIUS
    bar = 'M0 %d a%d %d 0 0 1 %d -%d h%d a%d %d 0 0 1 %d %d v%d h-%d z' % (
        RADIUS, RADIUS, RADIUS, RADIUS, RADIUS, inner, RADIUS, RADIUS, RADIUS, RADIUS, BAR_H - RADIUS, width)
    return [
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" role="img" aria-label="%s">'
        % (width, height, width, height, esc(title)),
        '<title>%s</title>' % esc(title),
        '<rect width="%d" height="%d" rx="%d" ry="%d" fill="%s"/>' % (width, height, RADIUS, RADIUS, COLOURS['bg']),
        '<path d="%s" fill="%s"/>' % (bar, COLOURS['bar']),
        '<text x="%d" y="%d" text-anchor="middle" font-family="%s" font-size="12" fill="%s">%s</text>'
        % (width // 2, BAR_H // 2 + 4, FONT, COLOURS['info'], esc(title)),
    ]


def render(title, lines):
    """The SVG text of a picture, its number of columns and its number of rows."""
    rows = rows_of(lines)
    columns = max(len(text) for text, _ in rows)
    width = 2 * PAD_X + (columns * CHAR_W_NUM + CHAR_W_DEN - 1) // CHAR_W_DEN
    height = BAR_H + PAD_TOP + len(rows) * LINE_H + PAD_BOTTOM
    out = frame(width, height, title)
    out.append('<g font-family="%s" font-size="%d" fill="%s">' % (FONT, FONT_SIZE, COLOURS['ink']))
    for number, (text, first) in enumerate(rows):
        if not text.strip():
            continue
        parts = pieces(text) if first else [(text, None, False)]
        y = BAR_H + PAD_TOP + number * LINE_H + FONT_SIZE
        out.append('<text x="%d" y="%d" xml:space="preserve">%s</text>' % (PAD_X, y, tspans(parts)))
    out += ['</g>', '</svg>']
    return '\n'.join(out) + '\n', columns, len(rows)


def build(pic):
    """One picture from its description: the SVG text and the facts of its line printed by the tool."""
    if not SAFE_NAME.match(pic['name']) or not SAFE_RUN.match(pic['run']):
        raise PictureError('the name or the run file is not a plain name')
    lines = read_run(pic['run'])
    first, last = pick(pic, lines)
    shown = console_lines(lines[first:last + 1], pic.get('one_line', []))
    text, columns, rows = render(pic['title'], shown)
    if not MIN_ROWS <= rows <= MAX_ROWS:
        raise PictureError('%d lines: a picture has %d to %d' % (rows, MIN_ROWS, MAX_ROWS))
    facts = '%s lines %d-%d, %d columns, %d lines' % (pic['run'], first + 1, last + 1, columns, rows)
    return text, facts


def load_config():
    """The descriptions of the pictures."""
    with open(CONFIG, encoding='utf-8') as handle:
        return json.load(handle)['pictures']


def check_file(path, text):
    """What --check finds for one file: same, missing, differs or not XML."""
    if not os.path.isfile(path):
        return 'missing'
    with open(path, encoding='ascii', errors='replace', newline='') as handle:
        if handle.read() != text:
            return 'differs'
    try:
        ElementTree.parse(path)
    except ElementTree.ParseError:
        return 'not XML'
    return 'same'


def write_file(path, text):
    """Writes one picture with LF line ends."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='ascii', newline='\n') as handle:
        handle.write(text)
    return 'written'


def main():
    parser = argparse.ArgumentParser(description='Builds the console pictures of the README from the stored runs.')
    parser.add_argument('--check', action='store_true', help='write nothing; exit 1 when a file differs')
    check = parser.parse_args().check
    bad = []
    for pic in load_config():
        try:
            text, facts = build(pic)
        except (PictureError, KeyError, ValueError, OSError) as error:
            print('%s: cannot be built: %s' % (pic.get('name', '?'), error))
            bad.append(pic.get('name', '?'))
            continue
        path = os.path.join(OUT, pic['name'] + '.svg')
        result = check_file(path, text) if check else write_file(path, text)
        print('%s: %s, %s' % (pic['name'], facts, result))
        if result not in ('same', 'written'):
            bad.append(pic['name'])
    if bad:
        print('not as the runs give them: ' + ', '.join(bad) + ' (build them: python3 -B tools/build_readme_pictures.py)')
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
