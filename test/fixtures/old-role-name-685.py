"""#685 remainder (A70): oracles for the retired-role-name guard. No network, no model.

Usage: old-role-name-685.py <754|755|756|757>
The retired name is never spelled here: it is built from two halves, as S714 does,
so this file and TEST-SCENARIOS.md never add to the guard's own counts.
Each check prints PASS/FAIL <label>; the process exits 1 when any check failed.
"""
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
GUARD = ROOT / 'test/fixtures/old-role-name-guard.py'
ALLOW = 'test/fixtures/old-role-name-allow.tsv'
W1 = 'Full' + 'stack'
W2 = 'Devel' + 'oper'
OLD = W1 + ' ' + W2
MODES = ('walk', 'git')
failures = []


def check(ok, label):
    if ok:
        print('PASS ' + label)
    else:
        print('FAIL ' + label)
        failures.append(label)


def guard(root, guard_path=GUARD):
    r = subprocess.run(['python3', '-I', str(guard_path), str(root)],
                       text=True, capture_output=True)
    return r.returncode, r.stdout, r.stderr


def git(root, *args):
    subprocess.run(['git', '-C', str(root), *args], check=True, capture_output=True,
                   env={**os.environ, 'GIT_CONFIG_GLOBAL': os.devnull, 'GIT_CONFIG_NOSYSTEM': '1'})


def scratch(mode, tracked, untracked=None, allow='# header\n', gitignore=None, links=None):
    """A scratch root. walk: a plain directory. git: git init + git add of `tracked`.
    `untracked` files are written but never added. `allow` None means no allow file."""
    root = Path(tempfile.mkdtemp(prefix='s685-')).resolve()
    def put(name, data):
        target = root / name
        target.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(data, bytes):
            target.write_bytes(data)
        else:
            target.write_text(data)
    for name, data in tracked.items():
        put(name, data)
    for name, target in (links or {}).items():
        (root / name).parent.mkdir(parents=True, exist_ok=True)
        (root / name).symlink_to(target)
    if allow is not None:
        put(ALLOW, allow)
    if gitignore is not None:
        put('.gitignore', gitignore)
    for name, data in (untracked or {}).items():
        put(name, data)
    if mode == 'git':
        git(root, 'init', '-q')
        names = [n for n in list(tracked) + list(links or {}) + ([ALLOW] if allow is not None else [])
                 + (['.gitignore'] if gitignore is not None else [])]
        git(root, 'add', '--', *names)
    return root


def run(mode, tracked, **kw):
    root = scratch(mode, tracked, **kw)
    try:
        return guard(root)
    finally:
        shutil.rmtree(root, ignore_errors=True)


def fails_naming(mode, tracked, name, label, word='', **kw):
    rc, out, err = run(mode, tracked, **kw)
    check(rc == 1 and name in err and word in err and 'Traceback' not in err,
          f'{label}/{mode}: exit 1 naming {name} (exit={rc} stderr={err.strip()[:160]!r})')


def passes(mode, tracked, label, **kw):
    rc, out, err = run(mode, tracked, **kw)
    check(rc == 0 and 'old role name: bounded' in out,
          f'{label}/{mode}: exit 0, bounded (exit={rc} stderr={err.strip()[:160]!r})')


# ---------------------------------------------------------------- S754 (AC5, AC6)
def s743():
    plant = 'line\n' + OLD + '\nline\n'
    classes = ['check-plant.sh', 'check-commit', 'generate-prd-block', 'test/cases/s1_plant.sh',
               'test/cases/s700_other.sh', 'WORKFLOW-ADOPTION.md', 'docs/note.md', 'CHANGES-ARCHIEF.md',
               'CONTEXT.md', 'USER-CLAUDE.md', 'nfr/x.md', 'settings/x.json', '.github/workflows/x.yml',
               'test/top-level.sh', 'test/helper.py', 'foo/bar/new-dir.txt']
    for mode in MODES:
        for name in classes:
            fails_naming(mode, {name: plant}, name, 'S754/plant')
        three = {n: plant for n in ('check-plant.sh', 'test/cases/s1_plant.sh', 'WORKFLOW-ADOPTION.md')}
        rc, out, err = run(mode, three)
        check(rc == 1 and all(n in err for n in three),
              f'S754/all-three-named/{mode}: stderr names each file (exit={rc} stderr={err.strip()[:200]!r})')
        passes(mode, {'docs/note.md': 'clean\n', 'check-plant.sh': '#!/bin/sh\n'}, 'S754/clean-tree')
        # skips only itself, by repository-relative path
        passes(mode, {'test/fixtures/old-role-name-guard.py': OLD + '\n'}, 'S754/guard-path-skipped')
        fails_naming(mode, {'docs/old-role-name-guard.py': OLD + '\n'}, 'docs/old-role-name-guard.py',
                     'S754/same-basename-not-skipped')
        # binary files: NUL byte, invalid UTF-8
        passes(mode, {'skills/blob.bin': b'\x00' + OLD.encode()}, 'S754/nul-byte-skipped')
        passes(mode, {'skills/latin.txt': b'\xff\xfe ' + OLD.encode()}, 'S754/invalid-utf8-skipped')
        # symlinks are not followed: not twice, not out of the root
        outside = Path(tempfile.mkdtemp(prefix='s685-out-')).resolve()
        (outside / 'secret.md').write_text(OLD + '\n')
        try:
            passes(mode, {'skills/real.md': OLD + '\n'}, 'S754/symlink-not-counted-twice',
                   links={'skills/link.md': 'real.md'}, allow='skills/real.md\t1\n')
            passes(mode, {'skills/ok.md': 'clean\n'}, 'S754/symlink-outside-root-ignored',
                   links={'skills/out.md': str(outside / 'secret.md')})
        finally:
            shutil.rmtree(outside, ignore_errors=True)
        # a path with a space is named whole
        fails_naming(mode, {'docs/with space.md': plant}, 'docs/with space.md', 'S754/space-in-path')
    # git mode only: an untracked, non-ignored plant is scanned; an ignored one is not;
    # a tracked file deleted from disk is skipped, not a crash
    rc, out, err = run('git', {'docs/ok.md': 'clean\n'}, untracked={'docs/new.md': plant})
    check(rc == 1 and 'docs/new.md' in err, f'S754/untracked-plant/git: exit 1 naming docs/new.md (exit={rc} stderr={err.strip()[:160]!r})')
    rc, out, err = run('git', {'docs/ok.md': 'clean\n'}, untracked={'skills/ignored.md': plant},
                       gitignore='skills/ignored.md\n')
    check(rc == 0 and 'bounded' in out, f'S754/ignored-plant-skipped/git: exit 0 (exit={rc} stderr={err.strip()[:160]!r})')
    root = scratch('git', {'docs/ok.md': 'clean\n', 'docs/gone.md': 'clean\n'})
    try:
        (root / 'docs/gone.md').unlink()
        rc, out, err = guard(root)
        check(rc == 0 and 'Traceback' not in err, f'S754/deleted-tracked-entry-skipped/git: exit 0 (exit={rc} stderr={err.strip()[:160]!r})')
    finally:
        shutil.rmtree(root, ignore_errors=True)
    # walk mode skips .git
    root = scratch('walk', {'docs/ok.md': 'clean\n'})
    try:
        (root / '.git').mkdir()
        (root / '.git/COMMIT_EDITMSG').write_text(OLD + '\n')
        rc, out, err = guard(root)
        check(rc == 0, f'S754/walk-skips-dot-git: exit 0 (exit={rc} stderr={err.strip()[:160]!r})')
    finally:
        shutil.rmtree(root, ignore_errors=True)


# ---------------------------------------------------------------- S755 (AC7)
PREFIXES = ['#', '//', '--', ';', '>', '*', '|', '"', "'", '`']


def doc(text):
    return {'PRD.md': 'intro\n' + text + '\nouttro\n'}


def s744():
    matches = {'single-space': OLD, 'two-spaces': W1 + '  ' + W2, 'tab': W1 + '\t' + W2,
               'nbsp': W1 + ' ' + W2,
               'wrap-plain': W1 + '\n    ' + W2, 'wrap-col0': W1 + '\n' + W2,
               'wrap-crlf': W1 + '\r\n' + W2, 'wrap-crlf-indent': W1 + '\r\n  ' + W2,
               'wrap-trailing-space': W1 + '  \n  ' + W2,
               'wrap-prefix-run': W1 + '\n# > ' + W2, 'wrap-indent-prefix': W1 + '\n    # ' + W2,
               'wrap-prefix-no-space': W1 + '\n#' + W2,
               'wrap-prefix-pair': W1 + '\n> ' + W2 + '\n> ' + W1 + '\n> ' + W2,
               'case-lower': OLD.lower(), 'case-upper': OLD.upper(),
               'case-second-upper': W1 + ' ' + W2.upper(), 'case-first-upper': W1.upper() + ' ' + W2,
               'case-wrap-upper': W1.upper() + '\n# ' + W2.upper(),
               'case-wrap-lower-prefix': W1.lower() + '\n> ' + W2.lower()}
    for p in PREFIXES:
        matches['wrap-prefix ' + p] = W1 + '\n' + p + ' ' + W2
        matches['wrap-prefix-tight ' + p] = W1 + '\n' + p + W2
    non = {'comma': W1 + ', ' + W2, 'comma-newline': W1 + ',\n' + W2, 'comma-prefix': W1 + ',\n# ' + W2,
           'blank-line': W1 + '\n\n' + W2, 'blank-line-prefix': W1 + '\n\n# ' + W2,
           'blank-prefix-lines': W1 + '\n#\n# ' + W2,
           'other-word': W1 + ' Senior ' + W2, 'other-word-next-line': W1 + '\nSenior ' + W2,
           'other-word-after-prefix': W1 + '\n# Senior ' + W2, 'period-newline': W1 + '.\n' + W2,
           'list-of-roles': 'Product, ' + W1 + ', ' + W2 + ', QA', 'colon': W1 + ': ' + W2,
           'word-only-first': W1 + ' tools', 'word-only-second': 'the ' + W2 + ' role'}
    for mode in MODES:
        for label, text in matches.items():
            fails_naming(mode, doc(text), 'PRD.md', 'S755/match/' + label)
        for label, text in non.items():
            passes(mode, doc(text), 'S755/non-match/' + label)
        # counting: each wrapped or re-cased occurrence counts once against the row
        two = doc(W1 + '\n# ' + W2 + '\nand ' + OLD.upper())
        passes(mode, two, 'S755/count-two-within-max-2', allow='PRD.md\t2\n')
        fails_naming(mode, two, 'PRD.md', 'S755/count-two-over-max-1', allow='PRD.md\t1\n')


# ---------------------------------------------------------------- S756 (AC8)
def s745():
    hit = {'skills/a.md': OLD + '\n'}
    for mode in MODES:
        fails_naming(mode, {'skills/clean.md': 'clean\n'}, 'skills/clean.md', 'S756/stale-row-zero-hits', word='allow row stale',
                     allow='skills/clean.md\t1\n')
        fails_naming(mode, {'skills/clean.md': 'clean\n'}, 'skills/clean.md', 'S756/stale-row-zero-max-zero-hits', word='allow row stale',
                     allow='skills/clean.md\t0\n')
        fails_naming(mode, {'skills/x.md': 'clean\n'}, 'skills/gone.md', 'S756/row-for-missing-file', word='allow row stale',
                     allow='skills/gone.md\t1\n')
        fails_naming(mode, {'skills/x.md': 'clean\n'}, 'prep/**', 'S756/prep-glob-matches-nothing', word='allow row stale',
                     allow='prep/**\t*\n')
        passes(mode, {'prep/a.md': OLD + '\n'}, 'S756/prep-glob-with-hit', allow='prep/**\t*\n')
        fails_naming(mode, {'skills/clean.md': 'clean\n'}, 'CHANGELOG.md', 'S756/star-row-zero-hits-stale', word='allow row stale',
                     allow='CHANGELOG.md\t*\n')
        fails_naming(mode, hit, 'skills/a.md', 'S756/duplicate-row', allow='skills/a.md\t1\nskills/a.md\t1\n')
        fails_naming(mode, hit, 'skills/a.md', 'S756/duplicate-row-differing', allow='skills/a.md\t5\nskills/a.md\t1\n')
        for label, row in (('word', 'skills/a.md\tabc'), ('negative', 'skills/a.md\t-1'), ('float', 'skills/a.md\t1.5'),
                           ('empty', 'skills/a.md\t'), ('extra-field', 'skills/a.md\t1\textra'),
                           ('no-tab', 'skills/a.md'), ('spaces-not-tab', 'skills/a.md 1'),
                           ('double-star', 'skills/a.md\t**')):
            fails_naming(mode, hit, 'skills/a.md', 'S756/bad-row/' + label, allow=row + '\n')
        for path in ('skills/a.md', 'README.md', 'ARCHITECTURE.md', 'skills/dispatch-economy/SKILL.md'):
            fails_naming(mode, {path: OLD + '\n'}, path, 'S756/star-outside-constant/' + path,
                         allow=path + '\t*\n')
        passes(mode, {'CHANGELOG.md': OLD + '\n'}, 'S756/star-allowed/CHANGELOG.md', allow='CHANGELOG.md\t*\n')
        passes(mode, {'test/fixtures/marker-corpus.jsonl': OLD + '\n'}, 'S756/star-allowed/marker-corpus',
               allow='test/fixtures/marker-corpus.jsonl\t*\n')
        fails_naming(mode, hit, 'skills/a.md', 'S756/hit-without-row', allow='# only a header\n')
        fails_naming(mode, {'PRD.md': OLD + '\n'}, 'PRD.md', 'S756/hit-without-row/PRD.md')
        passes(mode, {'skills/a.md': OLD + '\n'}, 'S756/numeric-max-above-count', allow='skills/a.md\t2\n')
        passes(mode, hit, 'S756/comments-and-blank-lines-ignored', allow='# c\n\nskills/a.md\t1\n# d\n\n')
        fails_naming(mode, {'skills/a.md': OLD + '\n' + OLD + '\n'}, 'skills/a.md', 'S756/over-max',
                     allow='skills/a.md\t1\n')
        rc, out, err = run(mode, {'skills/a.md': OLD + '\n', 'skills/b.md': OLD + '\n'})
        check(rc == 1 and 'skills/a.md' in err and 'skills/b.md' in err,
              f'S756/every-offender-named/{mode} (exit={rc} stderr={err.strip()[:200]!r})')
        fails_naming(mode, {'skills/x.md': 'clean\n'}, 'old-role-name-allow.tsv', 'S756/allow-file-missing', allow=None)
    # a stale row and an over-max file are reported together
    rc, out, err = run('walk', {'skills/clean.md': 'clean\n', 'skills/a.md': OLD + '\n' + OLD + '\n'},
                       allow='skills/clean.md\t1\nskills/a.md\t1\n')
    check(rc == 1 and 'skills/clean.md' in err and 'skills/a.md' in err,
          f'S756/stale-and-over-max-both-named (exit={rc} stderr={err.strip()[:200]!r})')


# ---------------------------------------------------------------- S757 (real tree, check wiring, D1, D2, AC9)
PATTERN = re.compile(
    r'(?:' + W1 + r'[ \t ]+' + W2 + r'|' + W1 + r'\r?\n[ \t]*(?:(?:#|//|--|;|>|\*|\||"|\'|`)[ \t]*)*' + W2 + r')',
    re.I)
STAR_OK = {'CHANGELOG.md', 'test/fixtures/marker-corpus.jsonl', 'prep/**'}
SNAPSHOT = 'test/fixtures/baseline/CHANGES.md.snapshot'


def count(path):
    try:
        return len(PATTERN.findall((ROOT / path).read_text()))
    except (OSError, UnicodeError):
        return None


def allow_rows():
    rows = []
    for line in (ROOT / ALLOW).read_text().splitlines():
        if line and not line.startswith('#'):
            path, maximum = line.split('\t')
            rows.append((path, maximum))
    return rows


def s746():
    rc, out, err = guard(ROOT)
    check(rc == 0 and out.strip() == 'old role name: bounded',
          f'S757/real-tree-passes: exit 0, bounded (exit={rc} stderr={err.strip()[:200]!r})')
    rows = dict(allow_rows())
    # D1 and D2: no rows
    for path in ('skills/dispatch-economy/SKILL.md', 'CHANGES.md', SNAPSHOT):
        check(path not in rows, f'S757/no-allow-row/{path}')
    # AC8: independent stale and bound oracle over every row
    for path, maximum in rows.items():
        if path.endswith('**'):
            files = [str(p.relative_to(ROOT)) for p in (ROOT / path[:-2]).rglob('*') if p.is_file()]
            n = sum(count(f) or 0 for f in files)
        else:
            n = count(path)
        check(n is not None and n >= 1, f'S757/row-not-stale/{path}: {n} occurrences')
        if maximum != '*' and n is not None:
            check(maximum.isdigit() and n <= int(maximum), f'S757/row-bound/{path}: {n} <= {maximum}')
    check({p for p, m in rows.items() if m == '*'} <= STAR_OK,
          'S757/star-rows-only-A70-constant: ' + str(sorted(p for p, m in rows.items() if m == '*' and p not in STAR_OK)))
    check(rows.get('test/fixtures/agent-dispatch/agent-pretooluse-2.1.301.json', '').isdigit(),
          'S757/captured-input-row-numeric (A70)')
    # D1: the skill text
    skill = (ROOT / 'skills/dispatch-economy/SKILL.md').read_text()
    check(not PATTERN.search(skill), 'S757/D1/skill-has-no-old-name-match')
    para = skill.split('## Why (the case that produced them)', 1)[1].split('\n## ', 1)[0]
    flat = re.sub(r'\s+', ' ', para)
    for fact in ('On #499 one ', ' agent ran 269 turns: 54.5M cache-read tokens, 5.0M cache-write tokens, '
                 'a final context near 300k. It was continued three times for a script run and a commit.'):
        check(fact in flat, 'S757/D1/fact-unchanged: ' + fact[:48])
    # AC9 / D2: no #685 CHANGES entry; snapshot repinned for #953's adopter guidance, #995's wrapped-question header and #1047's model-choice entry.
    # Re-pinned for #1052 step 8 (D108/D12 v3); prior SHA-256: 1e2261d34eef72d53eaf18a0de863f4666a07847d5a72f9e63963c0ae8f1b0a5.
    # Re-pinned for #1169 (A146 addendum 2, Decision 226: process-multi-agent-roles v5); prior SHA-256: f15fc9affbb403d7408d00768dc98ea4098e9607b2abbdd5c2e449cffa56968c.
    # Re-pinned for #1226 (D244 (a): v5 text also names #1022's duties); prior SHA-256: fe85b8bb40834d2908de76c5d7a0002da3525c4959bbf7fac66e82820ac2d78d.
    changes = (ROOT / 'CHANGES.md').read_text()
    check('#685' not in changes and 'old-role-name' not in changes and 'old role name' not in changes.lower(),
          'S757/AC9/no-CHANGES-entry')
    check(hashlib.sha256((ROOT / SNAPSHOT).read_bytes()).hexdigest() ==
          '85350bd016dc85490c5e2b38c9f098e97937b8e6c31468d6046260ec60b12fd0',
          'S757/AC9/snapshot-unchanged')
    # ./check wiring on a scratch project (static checks only): the guard runs with the allow file
    # present, and still fails the check when the allow file is removed
    root = Path(tempfile.mkdtemp(prefix='s685-check-')).resolve()
    try:
        (root / 'test/fixtures').mkdir(parents=True)
        (root / 'settings').mkdir()
        shutil.copy(GUARD, root / 'test/fixtures/old-role-name-guard.py')
        shutil.copy(ROOT / 'settings/session-hooks.json', root / 'settings/session-hooks.json')
        (root / ALLOW).write_text('# header\n')
        env = {**os.environ, 'CHECK_SKIP_SHELLCHECK': '1'}
        def run_check():
            return subprocess.run([str(ROOT / 'check'), '--no-tests', str(root)], text=True,
                                  capture_output=True, env=env)
        r = run_check()
        check(r.returncode == 0, f'S757/check-passes-with-allow-file (exit={r.returncode} {r.stderr.strip()[:160]!r})')
        (root / ALLOW).unlink()
        r = run_check()
        check(r.returncode != 0 and 'old-role-name' in r.stderr,
              f'S757/check-fails-without-allow-file (exit={r.returncode} stderr={r.stderr.strip()[:160]!r})')
        (root / ALLOW).write_text('# header\n')
        (root / 'docs').mkdir()
        (root / 'docs/n.md').write_text(OLD + '\n')
        r = run_check()
        check(r.returncode != 0 and 'docs/n.md' in r.stderr,
              f'S757/check-fails-on-planted-docs-file (exit={r.returncode} stderr={r.stderr.strip()[:160]!r})')
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == '__main__':
    {'754': s743, '755': s744, '756': s745, '757': s746}[sys.argv[1]]()
    if failures:
        print(f'{len(failures)} check(s) failed')
        raise SystemExit(1)
