"""Makes the release zip: exactly what an operator copies to the server, and nothing else.

Use:    python3 tools/build_release.py [--out <folder>]
Check:  python3 tools/build_release.py --list     prints the files that would go in; writes nothing.
Parts:  python3 tools/build_release.py --parts    writes HyperVNode/Parts.psd1 and AzureLocalCluster/Parts.psd1, the lists
                                                  of the part files that the two modules load; run it after adding or
                                                  removing a part.
Lab:    python3 tools/build_release.py --lab [--out <folder>]
                                                  a build for test servers alone, HyperV-Node-Setup-<version>-LAB.zip: it
                                                  offers the tasks of steps 16 and 17 that no run on real servers has shown
                                                  yet, and says so at the head of every step. It is never given to a customer.

In the zip, under the one folder HyperV-Node-Setup: the two launchers (Setup-HyperVNode.ps1 for the wizard and its first
page, Setup-AzureLocalCluster.ps1 for chapter 2 alone), the update script, the modules HyperVNode and AzureLocalCluster, the
example settings file, the five pages, the deployment guide and the licence. Not in it: the tests, the tools, the sources of
the pages, the README.
No zip is made while a Parts.psd1 does not name exactly the part files of its module: the module would refuse to start.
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
FILES = ('Setup-HyperVNode.ps1', 'Setup-AzureLocalCluster.ps1', 'HyperV-Node.example.json', 'REPORT-TEMPLATE.html',
         'GUIDE.html', 'WIZARD-MOCKUP.html', 'REPORT-SAMPLE.html', 'DRY-RUN.html', 'DEPLOYMENT-GUIDE.md', 'LICENSE',
         'Update-HyperVNode.ps1')
VERSION_FILE = 'HyperVNode/Core/Version.ps1'
# The list of what runs on real servers have shown. A build for the lab differs from the release in this one line of it.
LAB_FILE = 'AzureLocalCluster/Lab/LabProofs.psd1'
LAB_OFF = b"    Build = ''"
LAB_ON = b"    Build = 'LAB BUILD'"
# The modules of the kit, each with the first lines of its list of parts. HyperVNode is the wizard and the parts that
# both chapters share; AzureLocalCluster is chapter 2 (the new cluster).
MODULES = {
    'HyperVNode': '# The part files of the module HyperVNode: HyperVNode.psm1 loads these and no other.\n',
    'AzureLocalCluster': ('# The part files of the module AzureLocalCluster (chapter 2): AzureLocalCluster.psm1 and the first page\n'
                          '# of the wizard load these and no other. The shared parts come from the module HyperVNode, by its own list.\n'),
}
MODULE_ENDINGS = ('.ps1', '.psm1', '.psd1')
PARTS_NOTE = '# Written by tools/build_release.py --parts; do not edit it by hand.\n'
FIXED_TIME = (2026, 1, 1, 0, 0, 0)


def read_version():
    """The version of the script, as the module states it."""
    text = io.open(os.path.join(ROOT, VERSION_FILE), encoding='utf-8').read()
    found = re.search(r"\$script:ScriptVersion = '([0-9.]+)'", text)
    if not found:
        raise SystemExit(f'no version found in {VERSION_FILE}')
    return found.group(1)


def check_modules():
    """Stops when the folder of a module is not there: nothing can be listed or written for it."""
    gone = [module for module in MODULES if not os.path.isdir(os.path.join(ROOT, module))]
    if gone:
        raise SystemExit('missing: the folder ' + ', '.join(gone))


def module_files():
    """The files of the modules, as paths relative to the project."""
    for module in MODULES:
        for folder, _, files in os.walk(os.path.join(ROOT, module)):
            kept = [name for name in files if name.endswith(MODULE_ENDINGS)]
            yield from (os.path.relpath(os.path.join(folder, name), ROOT) for name in kept)


def part_names(module):
    """The part files (*.ps1) of a module, relative to its folder, with forward slashes, sorted."""
    base = os.path.join(ROOT, module)
    found = []
    for folder, _, files in os.walk(base):
        found += [os.path.relpath(os.path.join(folder, n), base).replace(os.sep, '/') for n in files if n.endswith('.ps1')]
    return sorted(found)


def parts_text(module):
    """The text of a module's Parts.psd1 for the part files that are there now."""
    entries = ',\n'.join("        '%s'" % name for name in part_names(module))
    return MODULES[module] + PARTS_NOTE + '@{\n    Parts = @(\n' + entries + '\n    )\n}\n'


def parts_stale():
    """The lists of parts that are missing or do not name the part files of their module as they are."""
    stale = []
    for module in MODULES:
        path = os.path.join(ROOT, module, 'Parts.psd1')
        if not os.path.isfile(path) or io.open(path, encoding='utf-8', newline='').read() != parts_text(module):
            stale.append(f'{module}/Parts.psd1')
    return stale


def write_parts():
    """Writes the list of parts of each module (ASCII, line feeds). A text is made before its file is opened."""
    check_modules()
    for module in MODULES:
        text = parts_text(module)
        with io.open(os.path.join(ROOT, module, 'Parts.psd1'), 'w', encoding='ascii', newline='') as handle:
            handle.write(text)
        print(f'{module}/Parts.psd1: {len(part_names(module))} parts')


def release_files():
    """The files of a release, as paths relative to the project, sorted."""
    check_modules()
    stale = parts_stale()
    if stale:
        verb = 'does not name' if len(stale) == 1 else 'do not name'
        raise SystemExit(f"{' and '.join(stale)} {verb} the part files as they are: run tools/build_release.py --parts")
    names = list(FILES) + list(module_files())
    missing = [n for n in names if not os.path.isfile(os.path.join(ROOT, n))]
    if missing:
        raise SystemExit('missing: ' + ', '.join(missing))
    return sorted(n.replace(os.sep, '/') for n in names)


def lab_list(lab):
    """The list of the lab as it goes into the zip. A list that is one of a lab build already goes into none."""
    data = read_bytes(os.path.join(ROOT, LAB_FILE))
    if data.count(LAB_OFF) != 1:
        raise SystemExit(f"{LAB_FILE} does not say Build = '', as every list in the project does: no zip is made")
    return data.replace(LAB_OFF, LAB_ON) if lab else data


def write_zip(path, names, own):
    """Writes the zip with one fixed time on every entry, so that equal files give an equal zip. own: texts that are given here."""
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name in names:
            entry = zipfile.ZipInfo(TOP + '/' + name, date_time=FIXED_TIME)
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.external_attr = 0o644 << 16
            archive.writestr(entry, own[name] if name in own else read_bytes(os.path.join(ROOT, name)))


def read_bytes(path):
    with open(path, 'rb') as handle:
        return handle.read()


def sha256(path):
    return hashlib.sha256(read_bytes(path)).hexdigest()


def main(argv):
    parser = argparse.ArgumentParser(description='Makes the release zip of the wizard.')
    parser.add_argument('--out', default=ROOT, help='the folder for the zip (default: the project folder)')
    parser.add_argument('--list', action='store_true', help='print the files of the release; write nothing')
    parser.add_argument('--parts', action='store_true', help='write the Parts.psd1 of each module from its part files; make no zip')
    parser.add_argument('--lab', action='store_true', help='make a build for test servers alone, never for a customer')
    args = parser.parse_args(argv)
    if args.parts:
        write_parts()
        return 0
    names = release_files()
    if args.list:
        print('\n'.join(names))
        print(f'{len(names)} files')
        return 0
    kind = '-LAB' if args.lab else ''
    target = os.path.join(args.out, f'HyperV-Node-Setup-{read_version()}{kind}.zip')
    write_zip(target, names, {LAB_FILE: lab_list(args.lab)})
    print(f'{target}')
    print(f'{len(names)} files, {os.path.getsize(target)} bytes')
    print(f'SHA-256 {sha256(target)}')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
