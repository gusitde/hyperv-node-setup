#!/usr/bin/env python3
"""Checks the sources of the pages and the build scripts against the code rule of this project.

The rule: a file has fewer than 300 lines, a function fewer than 30 lines, the code is nested at
most 3 levels deep inside a function, and no line is longer than 160 characters.
  .js    all four; the depth is counted in braces from the function's own opening brace
  .py    all four; the depth is counted in indents of 4 spaces from the def line
  .css, .html, .json   the file and the line length
  .md    the file length only (a table row is one line)
PowerShell files are checked by Test-CodeRules.ps1.

Use: python3 tools/Test-SourceRules.py source tools
Prints one line per break and ends with exit code 1 when there is any.
"""
import os
import re
import sys

FILE_MAX, FUNCTION_MAX, DEPTH_MAX, LINE_MAX = 300, 30, 3, 160
KINDS = {'.js': 'js', '.py': 'py', '.css': 'text', '.html': 'text', '.json': 'text', '.md': 'prose'}
JS_FUNCTION = re.compile(r'^\s*(?:async\s+)?function\s+([\w$]+)\s*\(|^\s*(?:const|let|var)\s+([\w$]+)\s*=\s*(?:async\s*)?(?:\([^)]*\)|[\w$]+)\s*=>\s*\{')
PY_FUNCTION = re.compile(r'^(\s*)(?:async\s+)?def\s+(\w+)\s*\(')
REGEX_BEFORE = set('(,=:[!&|?{};\n')


def rule_files(paths):
    """Every file of a known kind under the given files and folders, sorted."""
    found = []
    for path in paths:
        if os.path.isfile(path):
            found.append(path)
            continue
        for folder, _, names in os.walk(path):
            found += [os.path.join(folder, n) for n in names]
    return sorted(f for f in set(found) if os.path.splitext(f)[1] in KINDS)


def skip_quoted(text, at, quote):
    """The index after a string or a regular expression that starts at `at`."""
    at += 1
    while at < len(text) and text[at] != quote:
        at += 2 if text[at] == '\\' else 1
    return at + 1


def starts_regex(text, at):
    """True when the slash at `at` starts a regular expression, not a division."""
    before = text[:at].rstrip(' \t')
    return not before or before[-1] in REGEX_BEFORE or before.endswith('return')


def skip_plain(text, at):
    """The index after a comment, a string or a regular expression at `at`; `at` itself for code."""
    two = text[at:at + 2]
    if two == '//':
        end = text.find('\n', at)
        return len(text) if end < 0 else end
    if two == '/*':
        end = text.find('*/', at)
        return len(text) if end < 0 else end + 2
    if text[at] in '\'"' or (text[at] == '/' and starts_regex(text, at)):
        return skip_quoted(text, at, text[at])
    return at


def js_braces(text):
    """The braces of JavaScript code as (offset, +1 or -1), without those in comments and strings.
    A template literal is skipped whole: braces inside its ${...} parts are not counted."""
    found, at = [], 0
    while at < len(text):
        nxt = skip_quoted(text, at, '`') if text[at] == '`' else skip_plain(text, at)
        if nxt != at:
            at = nxt
            continue
        if text[at] in '{}':
            found.append((at, 1 if text[at] == '{' else -1))
        at += 1
    return found


def js_function_span(braces, start):
    """For the function whose text starts at offset `start`: (offset of its closing brace, deepest
    nesting inside it, counted from its own opening brace)."""
    depth, deepest = 0, 0
    for offset, step in braces:
        if offset < start:
            continue
        depth += step
        deepest = max(deepest, depth)
        if depth == 0:
            return offset, deepest
    return len(braces) and braces[-1][0], deepest


def js_breaks(name, text, lines):
    """The functions of a JavaScript file that are too long or nested too deep."""
    found, braces = [], js_braces(text)
    starts = [0]
    for line in lines:
        starts.append(starts[-1] + len(line) + 1)
    for number, line in enumerate(lines, 1):
        match = JS_FUNCTION.match(line)
        if not match:
            continue
        end, deepest = js_function_span(braces, starts[number - 1])
        span = text.count('\n', starts[number - 1], end) + 1
        label = match.group(1) or match.group(2)
        if span >= FUNCTION_MAX:
            found.append(f'FUNCTION  {name}:{number}  {label} has {span} lines')
        if deepest > DEPTH_MAX:
            found.append(f'DEPTH     {name}:{number}  {label} is nested {deepest} levels')
    return found


def py_function_end(lines, number, indent):
    """The last line of the def that starts at line `number` (1-based) with the given indent."""
    last = number
    for at in range(number, len(lines)):
        text = lines[at]
        if not text.strip():
            continue
        if len(text) - len(text.lstrip(' ')) <= indent and not text.lstrip().startswith(('#', ')')):
            break
        last = at + 1
    return last


def py_breaks(name, lines):
    """The functions of a Python file that are too long or nested too deep."""
    found = []
    for number, line in enumerate(lines, 1):
        match = PY_FUNCTION.match(line)
        if not match:
            continue
        indent, label = len(match.group(1)), match.group(2)
        last = py_function_end(lines, number, indent)
        body = [t for t in lines[number:last] if t.strip()]
        deepest = max([(len(t) - len(t.lstrip(' ')) - indent) // 4 for t in body] or [0])
        if last - number + 1 >= FUNCTION_MAX:
            found.append(f'FUNCTION  {name}:{number}  {label} has {last - number + 1} lines')
        if deepest > DEPTH_MAX:
            found.append(f'DEPTH     {name}:{number}  {label} is nested {deepest} levels')
    return found


def file_breaks(path):
    """Every break of the rule in one file."""
    kind = KINDS[os.path.splitext(path)[1]]
    with open(path, encoding='utf-8') as handle:
        text = handle.read()
    lines = text.split('\n')
    if lines and lines[-1] == '':
        lines.pop()
    found = []
    if len(lines) >= FILE_MAX:
        found.append(f'FILE      {path}  {len(lines)} lines')
    if kind != 'prose':
        found += [f'LINE      {path}:{n}  {len(t)} characters' for n, t in enumerate(lines, 1) if len(t) > LINE_MAX]
    if kind == 'js':
        found += js_breaks(path, text, lines)
    if kind == 'py':
        found += py_breaks(path, lines)
    return found


def main(paths):
    files = rule_files(paths or ['source', 'tools'])
    breaks = [b for f in files for b in file_breaks(f)]
    for line in breaks:
        print(line)
    rule = f'files < {FILE_MAX} lines, functions < {FUNCTION_MAX} lines, depth <= {DEPTH_MAX}, lines <= {LINE_MAX}'
    if not breaks:
        print(f'SOURCE RULES: clean ({len(files)} files; {rule})')
        return 0
    print(f'SOURCE RULES: {len(breaks)} break(s) in {len(files)} files')
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
