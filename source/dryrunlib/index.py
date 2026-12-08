"""The anchors of the cards and the index of the page: the runs and, under each, its steps. Every step is a link; a
step that was found done (it has no card of its own) leads to the line of the dry run that says so."""
import re

from dryrunlib.render import chip, esc


def card_anchor(run_no, card, at, repeats):
    """The anchor of a card: r<run>-<step id> for a step, r<run>-c<n> for the others. A step id that comes more than once in
    a run (every VM has its own I.1 to I.5) gets the number of its results table behind it."""
    if card['kind'] != 'step':
        return 'r%d-c%d' % (run_no, at)
    if card['id'] in repeats:
        return 'r%d-%s-%d' % (run_no, card['id'], card['group'] + 1)
    return 'r%d-%s' % (run_no, card['id'])


def anchors(run_no, cards):
    """The anchor of every card of a run, in order."""
    ids = [c['id'] for c in cards if c['kind'] == 'step']
    repeats = {i for i in ids if ids.count(i) > 1}
    return [card_anchor(run_no, card, at, repeats) for at, card in enumerate(cards)]


def says_step(card, step_id):
    """True when a dry-run line of the card names the step: its status word, then the number in the first words."""
    base = re.sub(r'[a-c]$', '', step_id)
    pattern = re.compile(r'^  (?:OK|TODO|INFO|WARN|PASS) +(?:[\d.]+(?: and | to ))?(?:%s|%s)\b' % (re.escape(step_id), re.escape(base)))
    return card['kind'] != 'step' and any(pattern.match(x) for x in card['lines'])


def step_target(cards, links, step_id, group):
    """The anchor that a step of the index leads to: its own card, else the dry run line that names it, else the table of its group."""
    for card, anchor in zip(cards, links):
        if card['kind'] == 'step' and card['id'] == step_id and card['group'] == group:
            return anchor
    for card, anchor in zip(cards, links):
        if says_step(card, step_id):
            return anchor
    return next(a for c, a in zip(cards, links) if c['kind'] == 'table' and c['group'] == group)


def step_item(cards, links, step_id, row, group):
    """One step of the index: number, name, result, link."""
    target = step_target(cards, links, step_id, group)
    return '<li><a href="#%s"><span class="sid">%s</span> %s %s</a></li>' % (target, esc(step_id), esc(row['name']), chip(row['result']))


def table_titles(cards):
    """The names of the results tables of a run, in order (what the table says it is for)."""
    return [c['title'].replace('Results table: ', '', 1) for c in cards if c['kind'] == 'table']


def run_entry(run_no, title, cards, tables):
    """The index entry of one run: its title and its steps. When a step id comes in more than one results table, each table
    has a line of its own with its name."""
    links = anchors(run_no, cards)
    ids = [i for rows in tables for i, _ in rows]
    named = len(tables) > 1 and len(ids) != len(set(ids))
    titles = table_titles(cards)
    items = []
    for group, rows in enumerate(tables):
        if named:
            items.append('<li class="grp">%s</li>' % esc(titles[group]))
        items += [step_item(cards, links, i, r, group) for i, r in rows]
    steps = '<ul class="steps">\n%s\n</ul>' % '\n'.join(items) if items else ''
    return '<li class="run-link"><a href="#run-%d"><b>Run %d</b> %s</a>%s</li>' % (run_no, run_no, esc(title), steps)


def nav_html(entries):
    """The index: a list of the run entries."""
    return '<ol class="runs-nav">\n%s\n</ol>' % '\n'.join(entries)
