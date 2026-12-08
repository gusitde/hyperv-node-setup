#!/usr/bin/env python3
"""Builds the sizing report page from its sources in source/report/.

  python3 source/build_report.py                  writes REPORT-TEMPLATE.html in the project folder
  python3 source/build_report.py --check          writes nothing; exit 1 when that page differs from the sources
  python3 source/build_report.py --sample FILE    writes REPORT-SAMPLE.html with the JSON of FILE as its data

source/report/page.html is the skeleton. A line that holds only an include marker is replaced by
the files of a folder, read in name order (10-base.css, 20-cards.css, ...). Standard library only.
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
PARTS = os.path.join(HERE, 'report')
MARKERS = {'<!-- include css -->': ('css', '.css'), '<!-- include js -->': ('js', '.js')}
PLACEHOLDER = '"__REPORT_DATA__"'
TEMPLATE = os.path.join(PROJECT, 'REPORT-TEMPLATE.html')
SAMPLE = os.path.join(PROJECT, 'REPORT-SAMPLE.html')


def read_text(path):
    """The text of a file, line ends untouched."""
    with open(path, encoding='utf-8', newline='') as handle:
        return handle.read()


def write_text(path, text):
    """Writes text exactly as given."""
    with open(path, 'w', encoding='utf-8', newline='') as handle:
        handle.write(text)


def join_parts(folder, suffix):
    """The files of one part folder, in name order, one after the other."""
    base = os.path.join(PARTS, folder)
    names = sorted(n for n in os.listdir(base) if n.endswith(suffix))
    return ''.join(read_text(os.path.join(base, n)) for n in names)


def build_page():
    """The page: the skeleton with every include marker replaced."""
    out = []
    for line in read_text(os.path.join(PARTS, 'page.html')).splitlines(keepends=True):
        marker = MARKERS.get(line.strip())
        out.append(join_parts(*marker) if marker else line)
    return ''.join(out)


def sample_page(json_path):
    """The page with the JSON of a file in place of the data placeholder."""
    page = build_page()
    if page.count(PLACEHOLDER) != 1:
        raise SystemExit('the data placeholder is not in the page exactly once')
    data = read_text(json_path).strip().replace('</', '<\\/')
    return page.replace(PLACEHOLDER, data)


def check():
    """0 when the page in the project folder equals the build, else 1."""
    if os.path.exists(TEMPLATE) and read_text(TEMPLATE) == build_page():
        print('REPORT-TEMPLATE.html equals its sources')
        return 0
    print('REPORT-TEMPLATE.html differs from its sources: run source/build_report.py')
    return 1


def main(argv):
    parser = argparse.ArgumentParser(description='Builds the sizing report page.')
    parser.add_argument('--check', action='store_true', help='write nothing, exit 1 on a difference')
    parser.add_argument('--sample', metavar='JSON', help='write REPORT-SAMPLE.html with this JSON')
    args = parser.parse_args(argv)
    if args.check:
        return check()
    if args.sample:
        write_text(SAMPLE, sample_page(args.sample))
        print('wrote REPORT-SAMPLE.html')
        return 0
    write_text(TEMPLATE, build_page())
    print('wrote REPORT-TEMPLATE.html')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
