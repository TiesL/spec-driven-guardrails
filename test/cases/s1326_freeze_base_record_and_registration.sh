#!/usr/bin/env bash
# S1326 — The freeze reads one base record, and no case or fixture names a link's pair file or loader variable (#1028 AC1, AC14; A141 D1, A142 D1)
# Covers: F115
#
# Two arms, in-process, no git. Arm 1 (the base record): test/fixtures/wip-706-substitutions.json holds a
# 40-hex base, a vX.Y.Z tag, an ISO date and a one-line provenance; and no freeze reader carries a base of its own
# (A142 addendum 1). A reader is the loader, the record, or any other file of test/cases/ or test/fixtures/ (any
# depth, any suffix) whose text names the loader or the record, except the ledger test/fixtures/freeze-resets.md.
# The set is built from the tree at run time. Identity probe: a reader holds no retired identity (a 7-character
# prefix and 33 hex digits), and holds the S764 pin's prefix and 33 hex digits only in S764's case. Archive probe: a
# reader names no archive pin ref, neither through the origin namespace nor by the old pin's name. Arm 2
# (registration): no case under test/cases/ and no .py or .sh fixture under test/fixtures/ names a loader variable
# or a pair file, except the loader itself; JSON, .md and .tsv files are data and are not scanned. Each arm has
# scratch controls and their twins. The control strings are put together at run time, so no byte of this file names
# a pair file, a loader variable, a 40-hex retired identity or an archive pin ref. This file names the loader, so it
# is a reader and the probes below read it too.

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

# --- arm 1, second part: the freeze's readers carry no base of their own (A142 addendum 1) ---------------------------
# A reader takes its base from the record through the loader, so a retired 40-hex identity in a reader is a base of its
# own (AC1), and so is a read of the freeze's old archive pin. A file that is not a reader has no base to take: the two
# #1035 trial fixtures name two commits as data, and the resource-cleanup cases keep scratch archive refs, and they
# pass because of what they are. The readers are found in the tree at run time: no list of files here. The only paths
# named are the ledger and S764's case, which the ruling itself names. Only 7-character prefixes are held, and the
# archive refs are put together from halves, so this file (it names the loader, so it is a reader) is no hit.
MARK = 'wip-706-substitutions'
LEDGER = 'test/fixtures/freeze-resets.md'
PIN_CASE = 'test/cases/s764_link2_not_yes_unchanged.sh'
RETIRED = ('255040e', '5117885', 'b22b476', 'bf05422')
PINNED = '16ad3aa'
ARCHIVE_REFS = ('origin/' + 'archive/', 'archive/' + '646-pin')
HEX33 = ('0123456789abcdef' * 3)[:33]
OTHER40 = ('fedcba9876543210' * 3)[:40]
counter = [0]


def tree(files):
    counter[0] += 1
    top = scratch / ('t%d' % counter[0])
    for rel, text in files.items():
        path = top / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')
    return top


def readers(top):
    """{relative path: text} of the freeze's readers under top: the loader, the record, and any other file of
    test/cases/ or test/fixtures/, at any depth and with any suffix, whose text names the loader or the record, except
    the ledger. Undecodable bytes are replaced."""
    found = {}
    for sub in ('test/cases', 'test/fixtures'):
        for path in sorted((top / sub).rglob('*')):
            rel = path.relative_to(top).as_posix()
            if rel == LEDGER or not path.is_file():
                continue
            text = path.read_text(encoding='utf-8', errors='replace')
            if rel in (LOADER, RECORD) or MARK in text:
                found[rel] = text
    return found


def reader_hits(top):
    """(identity hits as (file, prefix), archive hits as files) over the readers of top."""
    identity, archive = [], []
    for rel, text in readers(top).items():
        for prefix in RETIRED + (PINNED,):
            if prefix == PINNED and rel == PIN_CASE:
                continue
            if re.search(prefix + '[0-9a-f]{33}', text):
                identity.append((rel, prefix))
        if any(ref in text for ref in ARCHIVE_REFS):
            archive.append(rel)
    return identity, archive


def ident(prefix):
    return prefix + HEX33


def expect_hits(label, files, identity, archive):
    got = reader_hits(tree(files))
    if (sorted(got[0]), sorted(got[1])) != (sorted(identity), sorted(archive)):
        bad('readers/control/' + label, 'expected %r, got %r' % ((sorted(identity), sorted(archive)), got))


LOADS = 'loads = "%s.py"\n' % MARK
EVERY = RETIRED + (PINNED,)
TRIAL = ''.join(ident(p) + '\n' for p in EVERY) + 'hooks/rules.sh\n'
# Refused, each with the file (and the prefix) named: a reader that holds a retired identity as 40 hex digits.
for prefix in RETIRED:
    expect_hits('refused/a-case-holds-' + prefix, {'test/cases/c.sh': LOADS + 'base = "%s"\n' % ident(prefix)},
                [('test/cases/c.sh', prefix)], [])
    expect_hits('refused/a-py-fixture-in-a-subdirectory-holds-' + prefix,
                {'test/fixtures/sub/deep/f.py': LOADS + 'base = "%s"\n' % ident(prefix)},
                [('test/fixtures/sub/deep/f.py', prefix)], [])
    expect_hits('refused/a-json-file-holds-' + prefix,
                {'test/fixtures/data.json': '{"loader": "%s.py", "base": "%s"}\n' % (MARK, ident(prefix))},
                [('test/fixtures/data.json', prefix)], [])
expect_hits('refused/a-loader-at-its-real-path-holds-' + RETIRED[1], {LOADER: 'A = "%s"\n' % ident(RETIRED[1])},
            [(LOADER, RETIRED[1])], [])
expect_hits('refused/a-record-at-its-real-path-holds-' + RETIRED[0], {RECORD: '{"base": "%s"}\n' % ident(RETIRED[0])},
            [(RECORD, RETIRED[0])], [])
expect_hits('refused/the-pin-in-a-reader-that-is-not-s764s-case', {'test/cases/c.sh': LOADS + ident(PINNED) + '\n'},
            [('test/cases/c.sh', PINNED)], [])
expect_hits('refused/a-retired-identity-in-s764s-case', {PIN_CASE: LOADS + ident(RETIRED[2]) + '\n'},
            [(PIN_CASE, RETIRED[2])], [])
expect_hits('refused/a-note-other-than-the-ledger-that-does-the-same', {'test/fixtures/notes.md': LOADS + TRIAL},
            [('test/fixtures/notes.md', p) for p in EVERY], [])
# Refused, with the file named: a reader that names an archive pin ref.
expect_hits('refused/the-pin-through-the-origin-namespace',
            {'test/cases/c.sh': LOADS + 'git rev-parse %s646-pin-1234567\n' % ARCHIVE_REFS[0]}, [], ['test/cases/c.sh'])
expect_hits('refused/the-pin-by-its-name', {'test/fixtures/sub/f.py': LOADS + 'ref = "%s"\n' % ARCHIVE_REFS[1]},
            [], ['test/fixtures/sub/f.py'])
expect_hits('refused/an-origin-archive-ref-of-another-name',
            {'test/cases/c.sh': LOADS + 'git rev-parse %sx\n' % ARCHIVE_REFS[0]}, [], ['test/cases/c.sh'])
# Accepted: what a reader may hold, and the files that are not readers.
expect_hits('accepted/the-pin-in-s764s-case', {PIN_CASE: LOADS + ident(PINNED) + '\n'}, [], [])
expect_hits('accepted/the-trial-shape-a-py-fixture', {'test/fixtures/trial/m.py': TRIAL}, [], [])
expect_hits('accepted/the-trial-shape-a-json-file', {'test/fixtures/trial/o.json': TRIAL}, [], [])
expect_hits('accepted/the-ledger-names-the-loader-and-every-identity', {LEDGER: LOADS + TRIAL}, [], [])
expect_hits('accepted/a-reader-with-no-identity', {'test/cases/c.sh': LOADS}, [], [])
expect_hits('accepted/a-reader-with-an-unrelated-40-hex-sha', {'test/cases/c.sh': LOADS + OTHER40 + '\n'}, [], [])
expect_hits('accepted/a-reader-with-the-prefixes-alone', {'test/cases/c.sh': LOADS + ' '.join(EVERY) + '\n'}, [], [])
expect_hits('accepted/a-reader-one-digit-short',
            {'test/cases/c.sh': LOADS + ''.join(p + HEX33[:32] + '.\n' for p in EVERY)}, [], [])
expect_hits('accepted/a-reader-with-a-scratch-ref', {'test/cases/c.sh': LOADS + 'git branch archive/726-x\n'}, [], [])
expect_hits('accepted/origin-archive-in-a-file-that-is-not-a-reader',
            {'test/cases/c.sh': 'git rev-parse %sx\n' % ARCHIVE_REFS[0]}, [], [])
expect_hits('accepted/the-pin-name-in-a-file-that-is-not-a-reader',
            {'test/cases/c.sh': 'ref = "%s"\n' % ARCHIVE_REFS[1]}, [], [])

# The readers follow the tree: a file becomes a reader by gaining the loader's name and stops being one by losing it,
# its other bytes unchanged; and the set is the files of the two directories that name the loader or the record.
BODY = ident(RETIRED[0]) + '\n' + ARCHIVE_REFS[0] + 'x\n'
FLIP = 'test/fixtures/sub/f.py'
flip_top = tree({FLIP: BODY})
for step, text, want in (('without the name', BODY, ([], [])),
                         ('gaining the name', BODY + '# ' + MARK + '\n', ([(FLIP, RETIRED[0])], [FLIP])),
                         ('losing the name again', BODY, ([], []))):
    (flip_top / FLIP).write_text(text, encoding='utf-8')
    if reader_hits(flip_top) != want:
        bad('readers/control/follow-the-tree/' + step, 'expected %r, got %r' % (want, reader_hits(flip_top)))
SET = {'test/cases/names-it.sh': LOADS, 'test/cases/names-nothing.sh': 'echo hi\n',
       'test/fixtures/names-the-record.txt': 'file = "%s.json"\n' % MARK, 'test/fixtures/sub/deep/names-it.py': LOADS,
       'test/fixtures/also-a-note.md': LOADS, LEDGER: LOADS, LOADER: 'x = 1\n', RECORD: '{}\n',
       'test/fixtures/names-nothing.py': 'x = 1\n', 'test/helper.py': LOADS + ident(RETIRED[0]) + '\n',
       'docs/note.md': LOADS}
set_top = tree(SET)
want_set = sorted(['test/cases/names-it.sh', 'test/fixtures/names-the-record.txt', 'test/fixtures/sub/deep/names-it.py',
                   'test/fixtures/also-a-note.md', LOADER, RECORD])
if sorted(readers(set_top)) != want_set:
    bad('readers/control/the-set', 'expected %r, got %r' % (want_set, sorted(readers(set_top))))
if reader_hits(set_top) != ([], []):
    bad('readers/control/the-set', 'a file outside the two directories was read: %r' % (reader_hits(set_top),))

real_readers = readers(root)
for must in (LOADER, RECORD):
    if must not in real_readers:
        bad('readers', '%s is not among the readers found in the tree' % must)
if len(real_readers) <= 2:
    bad('readers', 'only the loader and the record were found: the scan reads no other file')
real_identity, real_archive = reader_hits(root)
for rel, prefix in real_identity:
    bad('identity', '%s holds a 40-hex SHA that starts %s (a freeze reader takes its base from the record, not from a '
        'literal of its own)' % (rel, prefix))
for rel in real_archive:
    bad('archive', '%s names an archive pin ref (a freeze reader reads no archive ref)' % rel)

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
