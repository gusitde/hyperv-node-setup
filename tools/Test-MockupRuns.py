#!/usr/bin/env python3
"""Checks that every console line of the screens of phase 5 in the mock-up (source/mockup/html/95*.html) is a line of a stored run
(source/dryrun/runs/). A question and its answer are one line on the real console: the prompt, a colon and what was typed.

Use: python3 tools/Test-MockupRuns.py
Prints the lines that no stored run holds and ends with exit code 1 when there are any."""
import glob
import html
import os
import re
import sys

PROJECT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CONTINUATION = re.compile(r'\{\{\+\}\}\n *')
PRE = re.compile(r'<pre>(.*?)</pre>', re.S)


def read(path):
    """The text of a file, line ends as LF."""
    with open(path, encoding='utf-8', newline='') as handle:
        return handle.read().replace('\r\n', '\n')


def answered(lines):
    """The lines of a question and its answer as one console line: the prompt, a colon and what was typed."""
    out = set()
    for ask, typed in zip(lines, lines[1:]):
        if ask.startswith('  ASK ') and typed.startswith('  TYPED '):
            out.add(ask[8:] + ': ' + ('' if typed.endswith('<Enter>') else typed[len('  TYPED '):]))
    return out


def run_lines():
    """Every line of every stored run, and every question joined with its answer as the real console shows it."""
    known = set()
    for path in glob.glob(os.path.join(PROJECT, 'source', 'dryrun', 'runs', 'run*.txt')):
        lines = read(path).split('\n')
        known.update(lines)
        known.update(answered(lines))
    return known


def screen_lines(path):
    """The console lines of the screens of one source file, as the page shows them (tags gone, entities decoded)."""
    text = CONTINUATION.sub('', read(path))
    return [x for block in PRE.findall(text) for x in html.unescape(re.sub(r'<[^>]+>', '', block)).split('\n')]


def main():
    """Prints the lines of the screens that no run holds; returns the exit code."""
    known = run_lines()
    missing = []
    for path in sorted(glob.glob(os.path.join(PROJECT, 'source', 'mockup', 'html', '95*.html'))):
        missing += [(os.path.basename(path), x) for x in screen_lines(path) if x.strip() and x not in known]
    for name, line in missing:
        print('NOT IN A RUN  %s  %s' % (name, line[:120]))
    print('MOCKUP LINES: %s' % ('all lines of the screens of phase 5 are lines of a stored run' if not missing else '%d line(s) are not' % len(missing)))
    return 1 if missing else 0


if __name__ == '__main__':
    sys.exit(main())
