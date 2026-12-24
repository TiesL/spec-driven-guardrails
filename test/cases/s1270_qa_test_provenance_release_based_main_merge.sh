#!/usr/bin/env bash
# S1270 — a release-based item with a main merge: the documented QA test provenance command prints exactly the item's own commits (#1010 AC3, AC4; A128 D6)
# Covers: F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY' || fail "S1270 — QA test provenance command on a release-based graph with a main merge"
r"""Run the command extracted unchanged from SKILL.md against a release-based graph.

Git runs for real in a disposable repository (no gh, no network). Only the four
placeholders are substituted. The graph is the one of #1009 in miniature: a work
branch cut from a release branch that merged the tip of `main` after QA's handoff.

    main:     B0 ---- X                      (both touch a QA path; X is main's tip)
                 \      \
    release:      R1 - R  \                  (R1 touches a QA path, R none; R is the PR base)
                       \   \
    work:               Q - D0 - D1 - M - D2 (Q: QA commit; D0, D2: Developer commits on a QA path;
                                              D1: no QA path; M: merge of X)
"""
from pathlib import Path
import hashlib, os, re, shlex, shutil, subprocess, sys, tempfile

root = Path(sys.argv[1])
text = (root / 'skills/role-contracts/SKILL.md').read_text()
found = sorted(set(re.findall(r'`(git log --no-merges[^`]*)`', text)))
if len(found) != 1:
    print('FAIL: S1270/extract: SKILL.md must document exactly one `git log --no-merges ...` command, found %d' % len(found))
    sys.exit(1)
COMMAND = found[0]
for placeholder in ('<PR head>', '<applicable base>', '<main tip>', '<qa_tests paths>'):
    if COMMAND.count(placeholder) != 1:
        print('FAIL: S1270/extract: placeholder %s must occur exactly once in: %s' % (placeholder, COMMAND))
        sys.exit(1)

env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
env.update(GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@example.invalid',
           GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@example.invalid',
           GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
tmp = tempfile.mkdtemp(prefix='s1270-')
repo = Path(tmp) / 'repo'
errors = []


def git(*args):
    return subprocess.run(['git', '-C', str(repo), *args], check=True, env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout.decode()


def write(path, data):
    p = repo / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(data)


def commit(message):
    git('add', '-A')
    git('commit', '-q', '-m', message)
    return git('rev-parse', 'HEAD').strip()


try:
    subprocess.run(['git', 'init', '-q', '-b', 'main', str(repo)], check=True, env=env)
    c = {}
    SCEN = ''.join('line %d\n' % i for i in range(1, 9))
    write('TEST-SCENARIOS.md', SCEN); c['B0'] = commit('B0')
    write('test/cases/s1270_main.sh', 'main\n'); c['X'] = commit('X')
    git('checkout', '-q', '-b', 'release', c['B0'])
    write('test/cases/s1270_release.sh', 'release only\n'); c['R1'] = commit('R1')
    write('README', 'release tip\n'); c['R'] = commit('R')
    git('checkout', '-q', '-b', 'work')
    write('TEST-SCENARIOS.md', SCEN.replace('line 4\n', 'line 4 qa\n'))
    write('test/cases/s1270_work.sh', 'qa\n'); c['Q'] = commit('Q')
    write('test/cases/s1270_work.sh', 'qa\ndev 0\n'); c['D0'] = commit('D0')
    write('app.sh', 'app\n'); c['D1'] = commit('D1')
    git('merge', '-q', '--no-ff', '-m', 'M', c['X'])
    c['M'] = git('rev-parse', 'HEAD').strip()
    write('test/cases/s1270_work.sh', 'qa\ndev 0\ndev 2\n'); c['D2'] = commit('D2')
    name = {v: k for k, v in c.items()}
    QA_TESTS = ['TEST-SCENARIOS.md', 'test/cases/s1270_work.sh', 'test/cases/s1270_main.sh',
                'test/cases/s1270_release.sh']

    def snapshot():
        files = sorted(str(p.relative_to(repo)) + ':' + hashlib.sha256(p.read_bytes()).hexdigest()
                       for p in repo.rglob('*') if p.is_file() and p.relative_to(repo).parts[0] != '.git')
        return (files, git('ls-files', '-s'), git('for-each-ref'), git('rev-parse', 'HEAD'),
                git('status', '--porcelain'))

    def run(command, head, base, main):
        line = (command.replace('<PR head>', c[head]).replace('<applicable base>', c[base])
                .replace('<main tip>', c[main])
                .replace('<qa_tests paths>', ' '.join(shlex.quote(p) for p in QA_TESTS)))
        out = subprocess.run(shlex.split(line), cwd=repo, env=env, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE)
        return {name.get(x, x) for x in out.stdout.decode().split()}

    # AC3 and AC4: the base is R (the release tip the PR was cut from), the main tip is X.
    CASES = [('merge-head', 'M', 'R', 'X', {'Q', 'D0'}),
             ('after-merge-head', 'D2', 'R', 'X', {'Q', 'D0', 'D2'})]

    def failures(command):
        return [f'S1270/{label}: head {head} base {base} main tip {main}: got {sorted(got)}, want {sorted(want)}'
                for label, head, base, main, want in CASES
                if (got := run(command, head, base, main)) != want]

    before = snapshot()
    errors += failures(COMMAND)
    for head in ('M', 'D2'):
        never = run(COMMAND, head, 'R', 'X') & {'X', 'R1', 'B0', 'R'}
        if never:
            errors.append('S1270/never: head %s printed %s, a commit of main or of the release' % (head, sorted(never)))
    if snapshot() != before:
        errors.append('S1270/read-only: the command changed the working tree, index or refs')

    # Falsifiers, applied to the extracted command in memory. Each must fail the named assertion for its own reason
    # (the printed set differs by exactly the commit the dropped term was there to exclude) while the command passes.
    for label, mutant, killer, extra in (
            ('no ^<main tip>', COMMAND.replace(' ^<main tip>', '', 1), 'merge-head', {'X'}),
            ('no ^<applicable base>', COMMAND.replace(' ^<applicable base>', '', 1), 'merge-head', {'R1'})):
        assert mutant != COMMAND, 'S1270 mutant identical: ' + label
        killed = [f for f in failures(mutant) if f.startswith('S1270/' + killer + ':')]
        got = run(mutant, 'M', 'R', 'X')
        if not killed:
            errors.append('S1270/control: mutant survived: ' + label)
        elif got != {'Q', 'D0'} | extra:
            errors.append('S1270/control: mutant %s died for another reason: head M printed %s, want Q, D0 and %s'
                          % (label, sorted(got), sorted(extra)))
        else:
            print('KILLED: S1270/' + label)

    # A stale main tip (a fetch that missed X: B0) lists more, never fewer: the safe side, `different`.
    stale = run(COMMAND, 'M', 'R', 'B0')
    if stale != {'Q', 'D0', 'X'}:
        errors.append('S1270/stale-main-tip: head M with main tip B0 must print Q, D0 and X, got %s' % sorted(stale))
    else:
        print('KILLED: S1270/stale main tip lists X (more, never fewer)')

    # The documented hazard D-A2 forbids: the merge commit of the branch as the applicable base hides the branch's own earlier
    # commits (a false match). A fact about git, asserted so the sentence has something to forbid.
    hidden = run(COMMAND, 'D2', 'M', 'X')
    if hidden != {'D2'}:
        errors.append('S1270/hazard: with the merge commit M as base, head D2 must print only D2, got %s' % sorted(hidden))
    else:
        print('KILLED: S1270/hazard (merge commit as base hides Q and D0)')
finally:
    shutil.rmtree(tmp, ignore_errors=True)
for e in errors:
    print('FAIL: ' + e)
if not errors:
    print('PASS: S1270 documented command on a release-based graph: ' + COMMAND)
sys.exit(bool(errors))
PY
test_done
