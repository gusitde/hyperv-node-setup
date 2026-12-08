#!/usr/bin/env python3
"""Builds the wizard mock-up page from its sources in source/mockup/.

  python3 source/build_mockup.py            writes WIZARD-MOCKUP.html in the project folder
  python3 source/build_mockup.py --check    writes nothing; exit 1 when that page differs from the sources

source/mockup/page.html is the skeleton. A line that holds only an include marker is replaced by
the files of a folder, read in name order (10-theme.css, 20-base.css, ...). In the HTML parts a line
that ends in {{+}} continues on the next line (its leading spaces are dropped): the long lines of the
page, which must keep every space, are written as short lines. Standard library only.
"""
import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
PARTS = os.path.join(HERE, 'mockup')
MARKERS = {'<!-- include css -->': ('css', '.css'), '<!-- include html -->': ('html', '.html'),
           '<!-- include js -->': ('js', '.js')}
PAGE = os.path.join(PROJECT, 'WIZARD-MOCKUP.html')
CONTINUATION = re.compile(r'\{\{\+\}\}\n *')


def read_text(path):
    """The text of a file, line ends untouched."""
    with open(path, encoding='utf-8', newline='') as handle:
        return handle.read()


def read_part(path):
    """A part file; in an HTML part a line that ends in the continuation mark is joined with the next
    line (its indent dropped), so a long line of the page can be written as several short ones."""
    text = read_text(path)
    return CONTINUATION.sub('', text) if path.endswith('.html') else text


def join_parts(folder, suffix):
    """The files of one part folder, in name order, one after the other."""
    base = os.path.join(PARTS, folder)
    names = sorted(n for n in os.listdir(base) if n.endswith(suffix))
    return ''.join(read_part(os.path.join(base, n)) for n in names)


def build_page():
    """The page: the skeleton with every include marker replaced."""
    out = []
    for line in read_text(os.path.join(PARTS, 'page.html')).splitlines(keepends=True):
        marker = MARKERS.get(line.strip())
        out.append(join_parts(*marker) if marker else line)
    return ''.join(out)


def main(argv):
    """Writes the page, or with --check compares it; returns the exit code."""
    parser = argparse.ArgumentParser(description='Build WIZARD-MOCKUP.html from source/mockup/.')
    parser.add_argument('--check', action='store_true', help='write nothing; exit 1 when the page differs')
    page = build_page()
    if parser.parse_args(argv).check:
        same = os.path.exists(PAGE) and read_text(PAGE) == page
        print('WIZARD-MOCKUP.html matches its sources' if same else 'WIZARD-MOCKUP.html differs from its sources')
        return 0 if same else 1
    with open(PAGE, 'w', encoding='utf-8', newline='') as handle:
        handle.write(page)
    print('wrote WIZARD-MOCKUP.html (' + str(len(page.splitlines())) + ' lines)')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
