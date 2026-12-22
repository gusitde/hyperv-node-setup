#!/usr/bin/env python3
"""Builds the end-to-end dry run page from its sources in source/dryrun/.

  python3 source/build_dryrun.py            writes DRY-RUN.html in the project folder
  python3 source/build_dryrun.py --check    writes nothing; exit 1 when that page differs from the sources

The console text on the page is the stored text of the thirteen runs (source/dryrun/runs/run1.txt ...). Runs 1 to 9 are
captured from the real code by tests/Scenario.EndToEnd.Tests.ps1, runs 10 to 13 by tests/Scenario.EndToEndMoves.Tests.ps1;
each test compares the runs with what the code prints now. Nothing of it is typed here: the page only cuts it into cards and
colours its status words. The short texts are in source/dryrun/texts/, the skeleton in source/dryrun/page.html.
Standard library only.
"""
import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dryrunlib.index import anchors, nav_html, run_entry  # noqa: E402
from dryrunlib.parse import parse_run, section_lines  # noqa: E402
from dryrunlib.render import esc, render_card, render_pre  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
PARTS = os.path.join(HERE, 'dryrun')
PAGE = os.path.join(PROJECT, 'DRY-RUN.html')
VERSION_FILE = os.path.join(PROJECT, 'HyperVNode', 'Core', 'Version.ps1')
CAPTURED = '22 December 2026'
INCLUDE = {'<!-- include css -->': ('css', '.css'), '<!-- include js -->': ('js', '.js')}


def read_text(path):
    """The text of a file, line ends untouched."""
    with open(path, encoding='utf-8', newline='') as handle:
        return handle.read().replace('\r\n', '\n')


def join_parts(folder, suffix):
    """The files of one part folder, in name order, one after the other."""
    base = os.path.join(PARTS, folder)
    return ''.join(read_text(os.path.join(base, n)) for n in sorted(os.listdir(base)) if n.endswith(suffix))


def read_json(name):
    """A list of texts from source/dryrun/texts/."""
    return json.loads(read_text(os.path.join(PARTS, 'texts', name)))


def script_version():
    """The version of the script, read from the code (Core/Version.ps1)."""
    return re.search(r"ScriptVersion = '([^']+)'", read_text(VERSION_FILE)).group(1)


def load_runs():
    """The runs in order: the texts of each, its stored console text, its cards and its results table."""
    runs = []
    for number, info in enumerate(read_json('runs.json'), 1):
        text = read_text(os.path.join(PARTS, 'runs', info['file']))
        cards, rows = parse_run(text)
        runs.append({'no': number, 'info': info, 'text': text, 'cards': cards, 'rows': rows})
    return runs


def run_html(run):
    """One run: its title, its sentences and its cards."""
    paragraphs = ''.join('<p>%s</p>\n' % esc(' '.join(t)) for t in run['info']['text'])
    links = anchors(run['no'], run['cards'])
    cards = '\n'.join(render_card(c, a) for c, a in zip(run['cards'], links))
    return '<section class="run" id="run-%d">\n<h2><span class="run-no">Run %d</span> %s</h2>\n%s<div class="cards">\n%s\n</div>\n</section>' % (
        run['no'], run['no'], esc(run['info']['title']), paragraphs, cards)


def standin_html(runs):
    """The stand-in server and cluster: sections of the stored runs, each with a short note."""
    texts = {r['info']['file']: r['text'] for r in runs}
    figures = []
    for item in read_json('standin.json'):
        lines = section_lines(texts[item['run']], item['section'], item.get('stop', ''))
        figures.append('<figure><figcaption><b>%s.</b> %s</figcaption>\n<div class="card">%s</div></figure>' % (
            esc(item['title']), esc(item['note']), render_pre(lines)))
    head = '<h2>The stand-in server and the cluster</h2>\n<p>The wizard ran against a made-up server and a made-up cluster. ' + \
        'This is how the wizard itself describes them. The text below is taken from the runs.</p>\n'
    return '<section class="panel" id="stand-in">\n%s<div class="standin">\n%s\n</div>\n</section>' % (head, '\n'.join(figures))


def build_page():
    """The page: the skeleton with every marker replaced."""
    runs = load_runs()
    nav = nav_html([run_entry(r['no'], r['info']['title'], r['cards'], r['rows']) for r in runs])
    parts = {'<!-- nav -->': nav, '<!-- standin -->': standin_html(runs), '<!-- runs -->': '\n'.join(run_html(r) for r in runs)}
    out = []
    for line in read_text(os.path.join(PARTS, 'page.html')).splitlines(keepends=True):
        key = line.strip()
        text = re.match(r'<!-- text (\w+) -->', key)
        if key in INCLUDE:
            out.append(join_parts(*INCLUDE[key]))
        elif text:
            out.append(read_text(os.path.join(PARTS, 'texts', text.group(1) + '.html')))
        else:
            out.append(parts[key] + '\n' if key in parts else line)
    return ''.join(out).replace('{{version}}', script_version()).replace('{{date}}', CAPTURED)


def main(argv):
    """Writes the page, or with --check compares it; returns the exit code."""
    parser = argparse.ArgumentParser(description='Build DRY-RUN.html from source/dryrun/.')
    parser.add_argument('--check', action='store_true', help='write nothing; exit 1 when the page differs')
    page = build_page()
    if parser.parse_args(argv).check:
        same = os.path.exists(PAGE) and read_text(PAGE) == page
        print('DRY-RUN.html matches its sources' if same else 'DRY-RUN.html differs from its sources')
        return 0 if same else 1
    with open(PAGE, 'w', encoding='utf-8', newline='') as handle:
        handle.write(page)
    print('wrote DRY-RUN.html (' + str(len(page.splitlines())) + ' lines)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
