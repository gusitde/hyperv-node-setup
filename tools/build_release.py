"""Makes the release zip: exactly what an operator copies to the server, and nothing else.

Use:    python3 tools/build_release.py [--out <folder>]
Check:  python3 tools/build_release.py --list     prints the files that would go in; writes nothing.
Parts:  python3 tools/build_release.py --parts    writes HyperVNode/Parts.psd1, the list of the part files
                                                  that the module loads; run it after adding or removing a part.

In the zip, under the one folder HyperV-Node-Setup: the launcher, the update script, the module HyperVNode, the example
settings file, the five pages, the deployment guide and the licence. Not in it: the tests, the tools, the sources of the pages,
the README.
No zip is made while Parts.psd1 does not name exactly the part files: the module would refuse to start.
The version in the file name is read from HyperVNode/Core/Version.ps1. The same files give the same
zip on the same Python, byte for byte (the names are sorted and every entry carries one fixed time),
so the SHA-256 that is printed can be made again from the repository at the release tag.
"""
import argparse
import hashlib
import io
import os
import re
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOP = 'HyperV-Node-Setup'
FILES = ('Setup-HyperVNode.ps1', 'HyperV-Node.example.json', 'REPORT-TEMPLATE.html', 'GUIDE.html',
         'WIZARD-MOCKUP.html', 'REPORT-SAMPLE.html', 'DRY-RUN.html', 'DEPLOYMENT-GUIDE.md', 'LICENSE',
         'Update-HyperVNode.ps1')
MODULE = 'HyperVNode'
MODULE_ENDINGS = ('.ps1', '.psm1', '.psd1')
PARTS_FILE = 'HyperVNode/Parts.psd1'
PARTS_HEAD = ('# The part files of the module HyperVNode: HyperVNode.psm1 loads these and no other.\n'
              '# Written by tools/build_release.py --parts; do not edit it by hand.\n')
FIXED_TIME = (2026, 1, 1, 0, 0, 0)


def read_version():
    """The version of the script, as the module states it."""
    text = io.open(os.path.join(ROOT, MODULE, 'Core', 'Version.ps1'), encoding='utf-8').read()
    found = re.search(r"\$script:ScriptVersion = '([0-9.]+)'", text)
    if not found:
        raise SystemExit('no version found in HyperVNode/Core/Version.ps1')
    return found.group(1)


def module_files():
    """The part files of the module, as paths relative to the project."""
    for folder, _, files in os.walk(os.path.join(ROOT, MODULE)):
        kept = [name for name in files if name.endswith(MODULE_ENDINGS)]
        yield from (os.path.relpath(os.path.join(folder, name), ROOT) for name in kept)


def part_names():
    """The part files (*.ps1) of the module, relative to the module folder, with forward slashes, sorted."""
    base = os.path.join(ROOT, MODULE)
    found = []
    for folder, _, files in os.walk(base):
        found += [os.path.relpath(os.path.join(folder, n), base).replace(os.sep, '/') for n in files if n.endswith('.ps1')]
    return sorted(found)


def parts_text():
    """The text of Parts.psd1 for the part files that are there now."""
    entries = ',\n'.join("        '%s'" % name for name in part_names())
    return PARTS_HEAD + '@{\n    Parts = @(\n' + entries + '\n    )\n}\n'


def parts_stale():
    """True when Parts.psd1 is missing or does not name the part files as they are."""
    path = os.path.join(ROOT, PARTS_FILE)
    return not os.path.isfile(path) or io.open(path, encoding='utf-8', newline='').read() != parts_text()


def write_parts():
    """Writes Parts.psd1 (ASCII, line feeds)."""
    with io.open(os.path.join(ROOT, PARTS_FILE), 'w', encoding='ascii', newline='') as handle:
        handle.write(parts_text())
    print(f'{PARTS_FILE}: {len(part_names())} parts')


def release_files():
    """The files of a release, as paths relative to the project, sorted."""
    if parts_stale():
        raise SystemExit(f'{PARTS_FILE} does not name the part files as they are: run tools/build_release.py --parts')
    names = list(FILES) + list(module_files())
    missing = [n for n in names if not os.path.isfile(os.path.join(ROOT, n))]
    if missing:
        raise SystemExit('missing: ' + ', '.join(missing))
    return sorted(n.replace(os.sep, '/') for n in names)


def write_zip(path, names):
    """Writes the zip with one fixed time on every entry, so that equal files give an equal zip."""
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name in names:
            entry = zipfile.ZipInfo(TOP + '/' + name, date_time=FIXED_TIME)
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o644 << 16
            archive.writestr(entry, read_bytes(os.path.join(ROOT, name)))


def read_bytes(path):
    with open(path, 'rb') as handle:
        return handle.read()


def sha256(path):
    return hashlib.sha256(read_bytes(path)).hexdigest()


def main(argv):
    parser = argparse.ArgumentParser(description='Makes the release zip of the wizard.')
    parser.add_argument('--out', default=ROOT, help='the folder for the zip (default: the project folder)')
    parser.add_argument('--list', action='store_true', help='print the files of the release; write nothing')
    parser.add_argument('--parts', action='store_true', help='write HyperVNode/Parts.psd1 from the part files; make no zip')
    args = parser.parse_args(argv)
    if args.parts:
        write_parts()
        return 0
    names = release_files()
    if args.list:
        print('\n'.join(names))
        print(f'{len(names)} files')
        return 0
    target = os.path.join(args.out, f'HyperV-Node-Setup-{read_version()}.zip')
    write_zip(target, names)
    print(f'{target}')
    print(f'{len(names)} files, {os.path.getsize(target)} bytes')
    print(f'SHA-256 {sha256(target)}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
