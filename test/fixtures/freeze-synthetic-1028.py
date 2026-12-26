#!/usr/bin/env python3
"""Seam of S1327 (#1028; A141 D6; A142 D2, D6): the shared functions of the freeze loader on a synthetic chain.

Usage:
  freeze-synthetic-1028.py check ROOT    print one problem per line (nothing = pass); a summary goes to stderr

The loader test/fixtures/wip-706-substitutions.py of ROOT runs in a private namespace. BASE_TABLE, AMENDMENT_CHAIN
and TABLE are set in compose.__globals__, the live namespace of the functions (runpy.run_path returns a copy, which
cannot be patched), and compose, apply, restore and controls run on a synthetic chain over the bytes of
`git show <record base>:<path>` of every path the loader's TABLE has. No parameter is added to compose.

Arms per path: the valid chain; each pair omitted; a flipped and an extra byte; the edit with no link; an old text
that occurs twice or not at all; a twice-counted fold and a two-owner fold; link B before link A; three orders of
disjoint links; the omission control on a pair that changes nothing; restore on a file without or with a doubled
new text. Then the same arms run on copies of the loader's source with one line of the shared functions changed:
each must turn an arm red. A fixture for S1327 only; no consumer loads it.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

LOADER = 'test/fixtures/wip-706-substitutions.py'
RECORD = 'test/fixtures/wip-706-substitutions.json'
MA, MB, MC = '[synthetic-a]', '[synthetic-b]', '[synthetic-c]'
ABSENT = '[synthetic-absent]'

# One line of the shared functions each, changed. The anchor must occur once in the loader: if the functions change
# shape, the mutant is reported until QA updates it, so that no mutant is silently a no-op.
MUTANTS = (
    ('omission-loop-emptied', 'for omitted in range(len(TABLE.get(path, []))):', 'for omitted in range(0):'),
    ('compose-owner-count-dropped', 'assert len(owners) == 1,', 'assert True,'),
    ('compose-fold-count-dropped', 'assert pair[1].count(old) == 1,', 'assert True,'),
    ('apply-count-one-dropped', 'if data.count(old) != 1:', 'if False:'),
    ('restore-count-one-dropped', 'if data.count(new) != 1:', 'if False:'),
)


def end_state_source(text):
    """The loader's source as A142 D2 shapes it: compose(path) over the whole chain, without the prefix argument,
    its assertion tuple and its break. Derived in memory, so that the arms can be shown satisfiable before the chain
    is reset. A loader that already is the end state comes back unchanged."""
    if 'def compose(path, through):' not in text:
        return text
    out = text
    for old, new in (('def compose(path, through):', 'def compose(path):'),
                     ('        if number == through:\n            break\n', ''),
                     ('compose(path, 981)', 'compose(path)')):
        if out.count(old) != 1:
            raise SystemExit('end_state_source: %r is not in the loader exactly once' % old)
        out = out.replace(old, new)
    return re.sub(r'(?m)^    assert through in .*\n', '', out)


def load(root, source):
    """Run a loader source in a private namespace. __file__ is the real loader's path, so its sibling files resolve."""
    path = str(root / LOADER)
    ns = {'__file__': path, '__name__': 'freeze_loader_under_test'}
    exec(compile(source, path, 'exec'), ns)
    if ns['compose'].__globals__ is not ns:
        raise SystemExit('the functions do not run in the namespace that was loaded')
    return ns


def attempt(fn, *args):
    """(True, value), or (False, message) when the function refuses with an assertion."""
    try:
        return True, fn(*args)
    except AssertionError as error:
        return False, str(error)


def set_chain(ns, path, links):
    """Set the loader's data names in the functions' live namespace for one chain and compose it."""
    g = ns['compose'].__globals__
    g['BASE_TABLE'] = {path: []}
    g['AMENDMENT_CHAIN'] = tuple((number, {path: [list(pair) for pair in pairs]}) for number, pairs in links)
    g['TABLE'] = {}
    ok, value = attempt(ns['compose'], path)
    if ok:
        g['TABLE'] = {path: value}
    return ok, value


def pick(text):
    """Three distinct lines that occur once in the text (first, middle, last), or None."""
    lines = text.split('\n')
    for floor in (24, 12):
        def first(candidates, taken):
            for line in candidates:
                if len(line) >= floor and line.strip() and line not in taken and text.count(line) == 1:
                    return line
            return None
        a = first(lines, ())
        d = first(reversed(lines), (a,))
        c = first(lines[len(lines) // 2:], (a, d))
        if a and c and d:
            return a, c, d
    return None


def flip(data, position):
    out = bytearray(data)
    out[position] ^= 1
    return bytes(out)


def arms(ns, path, data, lines):
    out = []

    def bad(arm, message):
        out.append('%s/%s: %s' % (path, arm, message))

    la, lc, ld = lines
    new_a, new_c = la + ' ' + MA, lc + ' ' + MC
    link_a, link_b, link_c, noop = (la, new_a), (MA, MA + MB), (lc, new_c), (ld, ld)
    abc = [(9001, [link_a]), (9002, [link_b]), (9003, [link_c])]
    expected = data.decode('utf-8').replace(la, new_a + MB, 1).replace(lc, new_c, 1).encode('utf-8')

    # The valid chain.
    ok, pairs = set_chain(ns, path, abc)
    if not ok:
        bad('accept', 'compose refused the valid chain: %s' % pairs)
        return out
    if len(pairs) != 2:
        bad('fold', "link B, whose old text lies inside link A's new text, did not fold into A: %d pairs, expected 2"
            % len(pairs))
    ok, got = attempt(ns['apply'], path, data)
    if not ok or got != expected:
        bad('accept', 'apply does not give the bytes that a direct replace gives (%s)' % (got if not ok else 'differs'))
        return out
    ok, got = attempt(ns['controls'], path, data)
    if not ok:
        bad('accept', 'controls refused the valid chain: %s' % got)
    elif got != expected:
        bad('accept', 'controls returned other bytes than apply')
    ok, back = attempt(ns['restore'], path, expected)
    if not ok or back != data:
        bad('restore', 'restore of the expected bytes does not give the base back')

    # What a consumer refuses: a file that is not exactly apply's bytes.
    for index in range(len(pairs)):
        candidate = data
        for k, (old, new) in enumerate(pairs):
            if k != index:
                candidate = candidate.replace(old.encode(), new.encode(), 1)
        if candidate == expected:
            bad('omit', 'a file without pair %d equals the expected bytes' % (index + 1))
    for label, candidate in (('a flipped byte in the first edited line', flip(expected, expected.index(la.encode()) + 1)),
                             ("a flipped byte in link A's marker", flip(expected, expected.index(MA.encode()) + 2)),
                             ("a flipped byte in link C's marker", flip(expected, expected.index(MC.encode()) + 2)),
                             ('one extra byte', expected + b'\n'), ('one byte less', expected[:-1])):
        ok, got = attempt(ns['apply'], path, data)
        if ok and candidate == got:
            bad('mutant-file', '%s equals the expected bytes' % label)
    ok, _ = set_chain(ns, path, [])
    ok, got = attempt(ns['apply'], path, data)
    if not ok or got != data:
        bad('no-link', 'with no link apply does not give the base back unchanged')
    elif got == expected:
        bad('no-link', 'the edit is accepted with no link')

    # Count-one: apply refuses an old text that occurs twice or not at all; compose refuses a fold that is not one.
    for label, old in (('twice', '\n'), ('absent', ABSENT)):
        ok, _ = set_chain(ns, path, [(9001, [(old, old + MA)])])
        if not ok:
            bad('count-one-' + label, 'compose refused the pair (apply is the one that must)')
            continue
        ok, _ = attempt(ns['apply'], path, data)
        if ok:
            bad('count-one-' + label, 'apply accepted an old text that occurs %s in the file' % label)
    ok, _ = set_chain(ns, path, [(9001, [(la, new_a + MA)]), (9002, [link_b])])
    if ok:
        bad('fold-twice', "compose accepted an old text that occurs twice in the pair it folds into")
    ok, _ = set_chain(ns, path, [(9001, [link_a]), (9002, [(lc, lc + ' ' + MA)]), (9003, [link_b])])
    if ok:
        bad('fold-two-owners', 'compose accepted an old text that lies in two pairs')

    # The place rule: B before A is refused, by compose or by apply.
    ok, _ = set_chain(ns, path, [(9002, [link_b]), (9001, [link_a]), (9003, [link_c])])
    if ok:
        ok, _ = attempt(ns['apply'], path, data)
        if ok:
            bad('place', 'link B registered before link A was accepted')

    # Disjoint links compose to the same bytes in any order that keeps B after A.
    for label, order in (('C, A, B', [(9003, [link_c]), (9001, [link_a]), (9002, [link_b])]),
                         ('A, C, B', [(9001, [link_a]), (9003, [link_c]), (9002, [link_b])])):
        ok, value = set_chain(ns, path, order)
        if not ok:
            bad('order', 'compose refused the order %s: %s' % (label, value))
            continue
        ok, got = attempt(ns['apply'], path, data)
        if not ok or got != expected:
            bad('order', 'the order %s gives other bytes than A, B, C' % label)

    # The omission control: a pair whose omission changes nothing must make controls raise.
    ok, _ = set_chain(ns, path, abc + [(9004, [noop])])
    if not ok:
        bad('omission-control', 'compose refused a pair on a third line')
    else:
        ok, _ = attempt(ns['controls'], path, data)
        if ok:
            bad('omission-control', 'controls accepted a pair whose omission changes nothing')

    # restore: a file without a pair's new text, and one that holds it twice, are refused.
    set_chain(ns, path, abc)
    ok, _ = attempt(ns['restore'], path, data)
    if ok:
        bad('restore-missing', 'restore accepted a file that lacks the new texts')
    doubled = expected.replace(new_c.encode(), new_c.encode() + b'\n' + new_c.encode(), 1)
    ok, _ = attempt(ns['restore'], path, doubled)
    if ok:
        bad('restore-twice', 'restore accepted a file that holds a new text twice')
    return out


def run_all(ns, fixtures, first_only=False):
    problems = []
    for path, (data, lines) in fixtures.items():
        problems += arms(ns, path, data, lines)
        if problems and first_only:
            break
    return problems


def check(root):
    real = (root / LOADER).read_text(encoding='utf-8')
    ns = load(root, real)
    base = json.loads((root / RECORD).read_text(encoding='utf-8'))['base']
    fixtures, problems = {}, []
    for path in sorted(ns['TABLE']):
        proc = subprocess.run(['git', '-C', str(root), 'show', base + ':' + path], capture_output=True)
        if proc.returncode != 0:
            problems.append('%s/base: git show %s:%s failed: %s'
                            % (path, base[:7], path, proc.stderr.decode(errors='replace').strip()[:120]))
            continue
        lines = pick(proc.stdout.decode('utf-8'))
        if lines is None:
            problems.append('%s/base: fewer than three distinct lines that occur once' % path)
            continue
        fixtures[path] = (proc.stdout, lines)
    if problems or not fixtures:
        return problems or ['the loader\'s TABLE has no path']

    first = next(iter(fixtures))
    try:
        set_chain(ns, first, [(9001, [(fixtures[first][1][0], fixtures[first][1][0] + ' ' + MA)])])
    except TypeError as error:
        problems.append('compose: compose(path) cannot be called with the path alone, the loader still takes a prefix '
                        'argument (%s)' % error)
        real_clean = False
    else:
        found = run_all(ns, fixtures)
        problems += found
        real_clean = not found

    # The loader as A142 D2 shapes it must pass every arm, or the arms are not satisfiable.
    shaped = end_state_source(real)
    if shaped == real:
        reference_clean = real_clean
    else:
        found = run_all(load(root, shaped), fixtures)
        problems += ['control (the loader shaped by A142 D2): ' + line for line in found]
        reference_clean = not found

    # A mutant of a loader that already fails an arm would be red for the wrong reason, so none runs then.
    if not reference_clean:
        print('S1327: %d paths; the mutants did not run, because the loader fails an arm' % len(fixtures),
              file=sys.stderr)
        return problems
    killed = 0
    for name, anchor, replacement in MUTANTS:
        if shaped.count(anchor) != 1:
            problems.append('mutant %s: the line %r is not in the loader exactly once; the shared functions '
                            'changed shape, so the mutant must be updated' % (name, anchor))
            continue
        if run_all(load(root, shaped.replace(anchor, replacement)), fixtures, first_only=True):
            killed += 1
        else:
            problems.append('mutant %s: no arm turned red' % name)
    print('S1327: %d paths, %d of %d mutants of the shared functions caught' % (len(fixtures), killed, len(MUTANTS)),
          file=sys.stderr)
    return problems


def main(argv):
    if len(argv) != 3 or argv[1] != 'check':
        print(__doc__, file=sys.stderr)
        return 2
    problems = check(Path(argv[2]).resolve())
    if problems:
        print('\n'.join(problems))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
