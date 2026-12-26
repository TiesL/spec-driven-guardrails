#!/usr/bin/env bash
# S1326 — The freeze reads one base record, and no case or fixture names a link's pair file or loader variable (#1028 AC1, AC14; A141 D1, A142 D1)
# Covers: F115
#
# Two arms, in-process, no git. Arm 1 (the base record): test/fixtures/wip-706-substitutions.json holds a
# 40-hex base, a vX.Y.Z tag, an ISO date and a one-line provenance. Arm 2 (registration): no case under
# test/cases/ and no .py or .sh fixture under test/fixtures/ names a loader variable or a pair file, except the
# loader itself; JSON, .md and .tsv files are data and are not scanned. Each arm has scratch controls and their
# twins. The control strings are put together at run time, so no byte of this file names a pair file or a loader
# variable (the scan below reads this file too). Held back for the Architect (OR19): the scan for a retired 40-hex
# identity and for an archive ref, which two fixtures of the #1035 run meet (see S1326's "Not asserted").

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I - "$TEST_REPO_ROOT" "$SANDBOX" >"$SANDBOX/s1326.out" <<'PY'
import json
import re
import sys
from datetime import date
from pathlib import Path

root, scratch = Path(sys.argv[1]), Path(sys.argv[2])
LOADER = 'test/fixtures/wip-706-substitutions.py'
RECORD = 'test/fixtures/wip-706-substitutions.json'
problems = []


def bad(arm, message):
    problems.append('%s — %s' % (arm, message))


# --- arm 1: the base record -----------------------------------------------------------------------------------
HEX40 = re.compile(r'[0-9a-f]{40}')
TAG = re.compile(r'v[0-9]+\.[0-9]+\.[0-9]+')
DAY = re.compile(r'[0-9]{4}-[0-9]{2}-[0-9]{2}')


def record_problems(record):
    """One problem per defective field, each starting with the field's name."""
    if not isinstance(record, dict):
        return ['record: not a JSON object']
    out = []
    base = record.get('base')
    if not (isinstance(base, str) and HEX40.fullmatch(base)):
        out.append('base: not a full 40-hex SHA in lower case (%r)' % (base,))
    tag = record.get('tag')
    if not (isinstance(tag, str) and TAG.fullmatch(tag)):
        out.append('tag: missing or not a vX.Y.Z name (%r)' % (tag,))
    day = record.get('date')
    try:
        valid = isinstance(day, str) and DAY.fullmatch(day) is not None and date.fromisoformat(day) is not None
    except ValueError:
        valid = False
    if not valid:
        out.append('date: missing or not a calendar date YYYY-MM-DD (%r)' % (day,))
    why = record.get('base_provenance')
    if not (isinstance(why, str) and why.strip() and '\n' not in why):
        out.append('base_provenance: missing, empty or not one line (%r)' % (why,))
    return out


good = {'base': 'a' * 40, 'tag': 'v1.2.3', 'date': '2026-12-25', 'base_provenance': 'One sentence of provenance.'}
if record_problems(good):
    bad('record/control', 'the good scratch record is refused: %s' % record_problems(good))
for name, change, field in (
        ('base-short', {'base': 'a' * 39}, 'base:'),
        ('base-upper-case', {'base': 'A' * 40}, 'base:'),
        ('base-not-hex', {'base': 'g' * 40}, 'base:'),
        ('base-is-a-tag', {'base': 'v1.2.3'}, 'base:'),
        ('base-is-a-branch', {'base': 'main'}, 'base:'),
        ('base-missing', {'base': None}, 'base:'),
        ('tag-missing', {'tag': None}, 'tag:'),
        ('tag-without-v', {'tag': '1.2.3'}, 'tag:'),
        ('tag-two-parts', {'tag': 'v1.2'}, 'tag:'),
        ('date-missing', {'date': None}, 'date:'),
        ('date-day-first', {'date': '25-12-2026'}, 'date:'),
        ('date-impossible', {'date': '2026-13-40'}, 'date:'),
        ('provenance-missing', {'base_provenance': None}, 'base_provenance:'),
        ('provenance-blank', {'base_provenance': '  '}, 'base_provenance:'),
        ('provenance-two-lines', {'base_provenance': 'one\ntwo'}, 'base_provenance:')):
    variant = dict(good)
    for key, value in change.items():
        if value is None:
            del variant[key]
        else:
            variant[key] = value
    found = record_problems(variant)
    if not any(line.startswith(field) for line in found):
        bad('record/control/' + name, 'not refused naming %s (got %r)' % (field, found))
    elif len(found) != 1:
        bad('record/control/' + name, 'refused for more than its own defect: %r' % (found,))

try:
    record = json.loads((root / RECORD).read_text(encoding='utf-8'))
except (OSError, ValueError) as error:
    bad('record', '%s cannot be read as JSON: %s' % (RECORD, error))
else:
    for line in record_problems(record):
        bad('record', line)

# --- arm 2: registration ---------------------------------------------------------------------------------------
NAME = re.compile(r'AMENDMENTS_[0-9]+|backlog-[0-9]+(?:-[a-z0-9]+)*-substitutions')


def scan(tree):
    """(file, name) for every scanned file that names a loader variable or a pair file: the cases, and the .py and
    .sh fixtures at any depth, but not the loader itself."""
    cases = sorted((tree / 'test' / 'cases').glob('*.sh'))
    fixtures = sorted(p for p in (tree / 'test' / 'fixtures').rglob('*') if p.suffix in ('.py', '.sh'))
    hits = []
    for path in cases + fixtures:
        rel = path.relative_to(tree).as_posix()
        if rel == LOADER or not path.is_file():
            continue
        found = NAME.search(path.read_text(encoding='utf-8', errors='replace'))
        if found:
            hits.append((rel, found.group(0)))
    return hits


VAR = 'AMENDMENTS_' + '1022'
PAIR = 'backlog-' + '1022' + '-substitutions'
TWIN = 'a case or fixture that names no link\n'
SOURCES = {'var': 'link = %s\n' % VAR, 'pair': 'pairs = "%s.json"\n' % PAIR}
loader_text = (root / LOADER).read_text(encoding='utf-8') if (root / LOADER).is_file() else ''
counter = [0]


def tree(files):
    counter[0] += 1
    top = scratch / ('t%d' % counter[0])
    for rel, text in files.items():
        path = top / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')
    return top


def expect(label, files, want):
    got = scan(tree(files))
    if got != want:
        bad('registration/control/' + label, 'expected %r, got %r' % (want, got))


expect('twins-pass', {'test/cases/c.sh': TWIN, 'test/fixtures/f.py': TWIN, 'test/fixtures/sub/g.sh': TWIN}, [])
expect('case-names-a-variable', {'test/cases/c.sh': SOURCES['var']}, [('test/cases/c.sh', VAR)])
expect('case-names-a-pair-file', {'test/cases/c.sh': SOURCES['pair']}, [('test/cases/c.sh', PAIR)])
expect('fixture-py-names-a-variable', {'test/fixtures/f.py': SOURCES['var']}, [('test/fixtures/f.py', VAR)])
expect('fixture-sh-names-a-pair-file', {'test/fixtures/f.sh': SOURCES['pair']}, [('test/fixtures/f.sh', PAIR)])
expect('fixture-in-a-subdirectory', {'test/fixtures/sub/deep/f.py': SOURCES['pair']},
       [('test/fixtures/sub/deep/f.py', PAIR)])
LONGER = 'backlog-' + '1022' + '-pmr-substitutions'
expect('longer-pair-file-name', {'test/cases/c.sh': 'x = "%s.json"\n' % LONGER}, [('test/cases/c.sh', LONGER)])
expect('data-files-are-not-scanned',
       {'test/fixtures/freeze-resets.md': SOURCES['pair'], 'test/fixtures/' + PAIR + '.json': '{"changes": {}}\n',
        'test/fixtures/rows.tsv': SOURCES['pair'], 'test/fixtures/record.json': SOURCES['var'],
        'test/cases/c.sh': TWIN}, [])
expect('the-loader-passes-whatever-it-names',
       {LOADER: SOURCES['var'] + SOURCES['pair'], 'test/cases/c.sh': TWIN}, [])
if loader_text:
    expect('a-copy-of-the-real-loader-passes', {LOADER: loader_text, 'test/cases/c.sh': TWIN}, [])
else:
    bad('registration/control/real-loader', '%s is missing' % LOADER)
expect('a-second-loader-copy-is-refused',
       {LOADER: SOURCES['var'], 'test/fixtures/wip-706-substitutions-copy.py': SOURCES['var'],
        'test/cases/c.sh': TWIN}, [('test/fixtures/wip-706-substitutions-copy.py', VAR)])

for rel, name in scan(root):
    bad('registration', '%s names %s (a case or fixture may not name a link\'s pair file or loader variable)' % (rel, name))

print('\n'.join(problems))
PY
rc=$?
[ "$rc" -eq 0 ] || fail "S1326 — the scan could not run (exit $rc)"
while IFS= read -r line; do
  [ -n "$line" ] && fail "S1326/$line"
done <"$SANDBOX/s1326.out"

test_done
