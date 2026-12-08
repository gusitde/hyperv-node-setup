"""Draws the cards of the stored runs as HTML. The console lines are escaped and coloured by their status word; the
words of a line are never changed. What was typed at a question is marked as typed."""
import html
import re

STATUS = re.compile(r'^(  )(OK|INFO|WARN|FAIL|TODO|ASK|PASS|SKIP)( +)(.*)$')
TYPED = re.compile(r'^  TYPED (.*)$')
BAR = re.compile(r'^  \[[' + chr(0x2588) + chr(0x2591) + r']+\]  \d+/\d+ steps')
ROW = re.compile(r'^(  [\dMCTIOR]\.\d[a-c]? +.+? +)(OK|DONE|FAIL|SKIP|STOP|LEFT)( +\S+)$')
LABEL = re.compile(r'^(      )(What|Why|Command):(.*)$')
CLASSES = {'OK': 'ok', 'PASS': 'ok', 'DONE': 'ok', 'INFO': 'info', 'WARN': 'warn', 'ASK': 'ask', 'FAIL': 'fail', 'TODO': 'todo',
           'SKIP': 'dim', 'STOP': 'warn', 'LEFT': 'dim'}
MEANING = {'OK': 'done, then read back and checked', 'DONE': 'it was already so: nothing to do', 'SKIP': 'asked, and not done',
           'STOP': 'asked, and the phase ended there', 'LEFT': 'not reached in this run', 'FAIL': 'failed'}
KINDS = {'question': 'Question', 'table': 'Results', 'closing': 'Closing lines', 'after': 'After the answer'}


def esc(text):
    """HTML-safe text."""
    return html.escape(text, quote=False)


def word(status, text=None):
    """A status word with its colour."""
    return '<span class="s-%s">%s</span>' % (CLASSES.get(status, 'info'), esc(text or status))


def typed_line(text):
    """The line that records what was typed at the question before it."""
    if text == '<Enter>':
        return '<span class="typed"><span class="typed-lab">you pressed</span> <b>Enter</b></span>'
    return '<span class="typed"><span class="typed-lab">you typed</span> <b>%s</b></span>' % esc(text)


def render_line(line):
    """One console line as HTML, coloured by its status word."""
    m = TYPED.match(line)
    if m:
        return typed_line(m.group(1))
    m = STATUS.match(line)
    if m:
        return esc(m.group(1)) + word(m.group(2)) + esc(m.group(3) + m.group(4))
    m = ROW.match(line)
    if m:
        return esc(m.group(1)) + word(m.group(2)) + esc(m.group(3))
    m = LABEL.match(line)
    if m:
        return esc(m.group(1)) + '<span class="lab">%s:</span>' % m.group(2) + esc(m.group(3))
    if line.startswith('====') or line.startswith('-- ') or re.match(r'^  ={72}$', line):
        return '<span class="s-sec">%s</span>' % esc(line)
    if BAR.match(line):
        return '<span class="s-dim">%s</span>' % esc(line)
    return esc(line)


def render_pre(lines, cls='con'):
    """The console text of a card: one pre element."""
    return '<pre class="%s" tabindex="0">%s</pre>' % (cls, '\n'.join(render_line(x) for x in lines))


def chip(result):
    """The chip of a step: its result word."""
    return '<span class="chip chip-%s" title="%s">%s</span>' % (CLASSES.get(result, 'info'), esc(MEANING.get(result, '')), esc(result))


def card_head(card):
    """The heading of a card: step number and name with the result chip and the flags, or the title with its kind."""
    if card['kind'] == 'step':
        flags = ''.join('<span class="flag">%s</span>' % esc(f.title()) for f in card['flags'])
        return '<h3><span class="sid">%s</span> %s</h3>%s%s' % (esc(card['id']), esc(card['name']), chip(card['result']), flags)
    label = KINDS.get(card['kind'], '')
    tag = '<span class="kind">%s</span>' % label if label and label != card['title'] else ''
    return '<h3>%s</h3>%s' % (esc(card['title']), tag)


def render_card(card, anchor):
    """One card: its heading and its console text."""
    return '<article class="card k-%s" id="%s">\n<header class="card-head">%s</header>\n%s\n</article>' % (
        card['kind'], anchor, card_head(card), render_pre(card['lines']))
