#!/usr/bin/env python3
"""vim-leave-out.py RUNTIME LANGUAGES: what of Vim's runtime directory the bundle
leaves out, one path a line, relative to RUNTIME.

What was new in Vim 4 to 9, the plans for Vim, the help for other systems, compiler
settings for tools that nobody has here, the completion for PHP, the tutor in other languages than
English and Chinese, the spelling lists for other encodings than utf-8 (which our
vimrc sets), and the languages that are neither in the file LANGUAGES nor loaded by
one that is."""
import re
import sys
from pathlib import Path

root, keep = Path(sys.argv[1]), set()
for line in Path(sys.argv[2]).read_text().splitlines():
    if not line.startswith('#'):
        keep.update(line.split())
DIRS = ('syntax', 'ftplugin', 'indent')


def files(name):
    for d in DIRS:
        for pattern in (f'{name}.vim', f'{name}/**/*.vim', f'{name}_*.vim'):
            yield from (root / d).glob(pattern)


def loads(path):
    """The languages whose files this one names: runtime! syntax/x.vim, syn include …,
    and the lists in braces, {ftplugin,indent}/x[.]{vim,lua}."""
    text = path.read_text(encoding='latin-1')
    return set(re.findall(r'(?:syntax|ftplugin|indent|<sfile>:p:h)\}?/([\w+-]+?)(?=\.vim|\[|\{|/|_|\*)', text))


kept, todo = set(), sorted(keep)
while todo:
    name = todo.pop()
    if name not in kept:
        kept.add(name)
        for path in files(name):
            todo += loads(path) - kept

OTHER_SYSTEMS = 'todo gui_w32 if_ole os_390 os_amiga os_beos os_dos os_haiku os_mac os_mint os_msdos os_os2 ' \
    'os_qnx os_risc os_vms os_win32 workshop'
COMPILERS = 'README bash cargo gawk gcc gfortran go icc javac jq jsonlint make modelsim_vcom mypy perl perlcritic ' \
    'podchecker pylint pyright pytest pyunit ruby ruff rustc shellcheck tcl tex xmllint yamllint'

out = [root / 'autoload' / 'phpcomplete.vim', *(root / 'doc').glob('version[4-9].txt')]
out += [root / 'doc' / f'{name}.txt' for name in OTHER_SYSTEMS.split()]
out += [p for p in (root / 'tutor').glob('tutor[12].*') if '.zh_' not in p.name]
out += (root / 'tutor').glob('README.*.txt')
out += [p for p in (root / 'tutor').iterdir() if p.is_dir() and p.name != 'en']
out += [p for p in (root / 'spell').glob('en.*.s[pu]*') if '.utf-8.' not in p.name]
gone = set()
for d in DIRS:
    for p in (root / d).iterdir():
        name = p.name[:-4] if p.name.endswith('.vim') else p.name
        if p.is_dir() and name not in kept and name not in ('shared', 'generator') or \
                p.suffix == '.vim' and name not in kept and name.split('_')[0] not in kept:
            out.append(p)
            gone.add(name)
# The compiler settings that the languages here choose, and those of COMPILERS.
compilers = set(COMPILERS.split())
for path in (root / 'ftplugin').rglob('*.vim'):
    if not any(path == p or p in path.parents for p in out):
        compilers.update(re.findall(r'\bcompiler!?\s+([\w-]+)', path.read_text(encoding='latin-1')))
out += [p for p in (root / 'compiler').iterdir() if p.stem not in compilers]
for p in (root / 'autoload').glob('*complete.vim'):
    if p.name[:-len('complete.vim')] in gone - kept:
        out.append(p)
for p in sorted(p for p in set(out) if p.exists()):
    print(p.relative_to(root))
