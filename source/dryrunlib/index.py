"""The anchors of the cards and the index of the page: the runs and, under each, its steps. Every step is a link; a
step that was found done (it has no card of its own) leads to the line of the dry run that says so."""
import re

from dryrunlib.render import chip, esc


def card_anchor(run_no, card, at):
    """The anchor of a card: r<run>-<step id> for a step, r<run>-c<n> for the others."""
    return 'r%d-%s' % (run_no, card['id']) if card['kind'] == 'step' else 'r%d-c%d' % (run_no, at)


def anchors(run_no, cards):
    """The anchor of every card of a run, in order."""
    return [card_anchor(run_no, card, at) for at, card in enumerate(cards)]


def says_step(card, step_id):
    """True when a dry-run line of the card names the step: its status word, then the number in the first words."""
    base = re.sub(r'[a-c]$', '', step_id)
    pattern = re.compile(r'^  (?:OK|TODO|INFO|WARN|PASS) +(?:[\d.]+(?: and | to ))?(?:%s|%s)\b' % (re.escape(step_id), re.escape(base)))
    return card['kind'] != 'step' and any(pattern.match(x) for x in card['lines'])


def step_target(run_no, cards, links, step_id):
    """The anchor that a step of the index leads to: its own card, else the dry run line that names it, else the table."""
    for card, anchor in zip(cards, links):
        if card['kind'] == 'step' and card['id'] == step_id:
            return anchor
    for card, anchor in zip(cards, links):
        if says_step(card, step_id):
            return anchor
    return next(a for c, a in zip(cards, links) if c['kind'] == 'table')


def step_item(run_no, cards, links, step_id, row):
    """One step of the index: number, name, result, link."""
    target = step_target(run_no, cards, links, step_id)
    return '<li><a href="#%s"><span class="sid">%s</span> %s %s</a></li>' % (target, esc(step_id), esc(row['name']), chip(row['result']))


def run_entry(run_no, title, cards, rows):
    """The index entry of one run: its title and its steps."""
    links = anchors(run_no, cards)
    items = '\n'.join(step_item(run_no, cards, links, i, r) for i, r in rows.items())
    steps = '<ul class="steps">\n%s\n</ul>' % items if items else ''
    return '<li class="run-link"><a href="#run-%d"><b>Run %d</b> %s</a>%s</li>' % (run_no, run_no, esc(title), steps)


def nav_html(entries):
    """The index: a list of the run entries."""
    return '<ol class="runs-nav">\n%s\n</ol>' % '\n'.join(entries)
