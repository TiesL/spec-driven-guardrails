"""Reject uses of the retired role name anywhere in the repository (#685, A70).

Usage: old-role-name-guard.py [root]
Scans every tracked text file and every untracked, non-ignored one (git roots), or
walks the root (plain directories). Matches the two-word name case-insensitively, also
wrapped across a line break behind comment or quote prefixes. Counts per file are
checked against test/fixtures/old-role-name-allow.tsv: a path without a row has
maximum 0, a row is a maximum or `*` (only the paths in STAR_PATHS), and a row whose
file has no occurrence is stale.
"""
import os
from pathlib import Path
import re
import subprocess
import sys

STAR_PATHS = {'CHANGELOG.md', 'test/fixtures/marker-corpus.jsonl', 'prep/**'}
ALLOW_PATH = 'test/fixtures/old-role-name-allow.tsv'
GUARD_PATH = 'test/fixtures/old-role-name-guard.py'
PREFIX = r'(?:(?:#|//|--|;|>|\*|\||"|\'|`)[ \t]*)*'
OLD_NAME = re.compile(
    r'Fullstack(?:[ \t ]+|[ \t]*\r?\n[ \t]*' + PREFIX + r')Developer', re.IGNORECASE)

root = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]


def file_names():
    """Repository-relative paths: git's view in a git root, else a walk without .git."""
    top = subprocess.run(['git', '-C', str(root), 'rev-parse', '--show-toplevel'],
                         capture_output=True, text=True)
    if top.returncode == 0 and Path(top.stdout.strip()).resolve() == root:
        listing = subprocess.run(
            ['git', '-C', str(root), 'ls-files', '-z', '--cached', '--others', '--exclude-standard'],
            capture_output=True)
        if listing.returncode == 0:
            return sorted(set(os.fsdecode(n) for n in listing.stdout.split(b'\0') if n))
    names = []
    for directory, subdirs, files in os.walk(root):
        subdirs[:] = [d for d in subdirs if d != '.git']
        names.extend(os.path.relpath(os.path.join(directory, f), root) for f in files)
    return sorted(names)


def parse_allow(errors):
    allow = {}
    allow_file = root / ALLOW_PATH
    if not allow_file.is_file():
        errors.append(f'allow file missing: {ALLOW_PATH}')
        return allow
    for number, line in enumerate(allow_file.read_text().splitlines(), 1):
        if not line or line.startswith('#'):
            continue
        fields = line.split('\t')
        problem = None
        if len(fields) != 2 or not fields[0]:
            problem = 'expected path<TAB>maximum'
        elif fields[0] in allow:
            problem = 'duplicate row'
        elif fields[1] == '*':
            if fields[0] not in STAR_PATHS:
                problem = '* is not allowed for this path'
        elif not (fields[1].isascii() and fields[1].isdigit()):
            problem = 'maximum must be a non-negative integer or *'
        if problem:
            errors.append(f'allow row invalid: {fields[0]} (line {number}: {problem})')
        else:
            allow[fields[0]] = fields[1]
    return allow


errors = []
allow = parse_allow(errors)
counts = {}
for relative in file_names():
    path = root / relative
    if relative == GUARD_PATH or path.is_symlink() or not path.is_file():
        continue
    data = path.read_bytes()
    if b'\0' in data:
        continue
    try:
        counts[relative] = len(OLD_NAME.findall(data.decode('utf-8')))
    except UnicodeError:
        continue

for row, maximum in allow.items():
    if row.endswith('**'):
        hits = sum(n for p, n in counts.items() if p.startswith(row[:-2]))
    else:
        hits = counts.get(row, 0)
    if not hits:
        errors.append(f'allow row stale: {row}')
    elif maximum != '*' and hits > int(maximum):
        errors.append(f'{row}: {hits} > {maximum}')
for relative, n in counts.items():
    covered = relative in allow or any(r.endswith('**') and relative.startswith(r[:-2]) for r in allow)
    if n and not covered:
        errors.append(f'{relative}: {n} > 0')
if errors:
    print('old role name exceeds allow-list: ' + '; '.join(errors), file=sys.stderr)
    raise SystemExit(1)
print('old role name: bounded')
