#!/usr/bin/env bash
# S805 — the documented provenance command lists exactly the non-merge commits since the applicable base that touch a QA test path (#684)
# Covers: F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY' || fail "S805 — documented QA test provenance command"
"""Run the command extracted unchanged from SKILL.md against real commits.

Git runs for real in a disposable repository (no gh, no network). Only the
four placeholders are substituted (`<main tip>` since #1010, A128 D2.3).
"""
from pathlib import Path
import hashlib, os, re, shlex, subprocess, sys, tempfile

root = Path(sys.argv[1])
text = (root / 'skills/role-contracts/SKILL.md').read_text()
found = sorted(set(re.findall(r'`(git log --no-merges[^`]*)`', text)))
if len(found) != 1:
    print('FAIL: S805/extract: SKILL.md must document exactly one `git log --no-merges ...` command, found %d' % len(found))
    sys.exit(1)
COMMAND = found[0]
for placeholder in ('<PR head>', '<applicable base>', '<main tip>', '<qa_tests paths>'):
    if COMMAND.count(placeholder) != 1:
        print('FAIL: S805/extract: placeholder %s must occur exactly once in: %s' % (placeholder, COMMAND))
        sys.exit(1)

env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
env.update(GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@example.invalid',
           GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@example.invalid',
           GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
scratch = tempfile.TemporaryDirectory(prefix='s805-')  # removed when the interpreter exits, by any path
repo = Path(scratch.name) / 'repo'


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


OLD = ''.join('line %d\n' % i for i in range(1, 8))
subprocess.run(['git', 'init', '-q', '-b', 'main', str(repo)], check=True, env=env)
c = {}
write('test/cases/s0_old.sh', OLD); c['B0'] = commit('B0')
write('README', 'base\n'); c['B'] = commit('B')
git('checkout', '-q', '-b', 'work')
write('test/cases/s1_new.sh', 'new 1\n')
write('test/cases/s0_old.sh', OLD.replace('line 1\n', 'line 1 qa\n')); c['Q1'] = commit('Q1')
write('test/cases/s1_new.sh', 'new 2\n'); c['Q2'] = commit('Q2')
write('app.sh', 'app\n'); c['D1'] = commit('D1')
write('test/cases/s1_new.sh', 'new 2 dev\n'); c['D2'] = commit('D2')
q1_old = (repo / 'test/cases/s0_old.sh').read_text()
write('test/cases/s0_old.sh', q1_old.replace('line 2\n', 'line 2 dev\n')); c['D3'] = commit('D3')
write('test/cases/s0_old.sh', q1_old); c['D4'] = commit('D4 reverts D3')
git('checkout', '-q', 'main')
write('test/cases/s0_old.sh', OLD.replace('line 7\n', 'line 7 main\n')); c['M0'] = commit('M0')
write('README', 'main tip\n'); c['T'] = commit('T')
git('checkout', '-q', 'work')
git('merge', '-q', '--no-ff', '--no-commit', 'main')
write('test/cases/s1_new.sh', 'new 2 dev merge-resolved\n')
git('add', '-A')
git('commit', '-q', '-m', 'M')
c['M'] = git('rev-parse', 'HEAD').strip()
name = {v: k for k, v in c.items()}
QA_TESTS = ['test/cases/s1_new.sh', 'test/cases/s0_old.sh']


def snapshot():
    files = sorted(str(p.relative_to(repo)) + ':' + hashlib.sha256(p.read_bytes()).hexdigest()
                   for p in repo.rglob('*') if p.is_file() and p.relative_to(repo).parts[0] != '.git')
    return (files, git('ls-files', '-s'), git('for-each-ref'), git('rev-parse', 'HEAD'),
            git('status', '--porcelain'))


def run(command, head, base, main='T'):
    line = (command.replace('<PR head>', c[head]).replace('<applicable base>', c[base])
            .replace('<main tip>', c[main])
            .replace('<qa_tests paths>', ' '.join(shlex.quote(p) for p in QA_TESTS)))
    out = subprocess.run(shlex.split(line), cwd=repo, env=env, stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE)
    return {name.get(x, x) for x in out.stdout.decode().split()}


# The main tip is T, the tip of `main`, in every case (#1010, A128 D5 item 4): every head's base is already an ancestor of T, so the
# added `^<main tip>` term prints nothing more in the first four cases (AC5). `stale-base-main-merge` is the control for the term: the
# base B is the one the PR was cut from, not T, and the merge of T into the branch brought M0 (another item's QA-path commit) in.
CASES = [('qa-only', 'D1', 'B', {'Q1', 'Q2'}),
         ('foreign', 'D2', 'B', {'Q1', 'Q2', 'D2'}),
         ('revert-pair', 'D4', 'B', {'Q1', 'Q2', 'D2', 'D3', 'D4'}),
         ('after-main-merge', 'M', 'T', {'Q1', 'Q2', 'D2', 'D3', 'D4'}),
         ('stale-base-main-merge', 'M', 'B', {'Q1', 'Q2', 'D2', 'D3', 'D4'})]


def failures(command):
    return [f'S805/{label}: head {head} base {base}: got {sorted(got)}, want {sorted(want)}'
            for label, head, base, want in CASES
            if (got := run(command, head, base)) != want]


before = snapshot()
errors = failures(COMMAND)
if snapshot() != before:
    errors.append('S805/read-only: the command changed the working tree, index or refs')
# The mutant "no ^<applicable base>" is not here: with `^<main tip>` present and every base in this graph already an ancestor of the
# main tip, it prints the same sets, so this case cannot kill it. S1270 kills it (its release-only commit R1, A128 D5 item 4).
for got_label, mutant, killer in (
        ('no --no-merges', COMMAND.replace(' --no-merges', '', 1), 'after-main-merge'),
        ('no ^main tip', COMMAND.replace(' ^<main tip>', '', 1), 'stale-base-main-merge'),
        ('git diff --name-only', 'git diff --name-only <applicable base> <PR head> -- <qa_tests paths>', 'revert-pair')):
    assert mutant != COMMAND, 'S805 mutant identical: ' + got_label
    killed = [f for f in failures(mutant) if f.startswith('S805/' + killer + ':')]
    if not killed:
        errors.append('S805/control: mutant survived: ' + got_label)
    else:
        print('KILLED: S805/' + got_label)
# The "no ^<main tip>" mutant must die for the scenario's reason: it prints M0, the commit of `main` that touches a QA path and came
# in through the merge M, and nothing else extra.
no_main_tip = run(COMMAND.replace(' ^<main tip>', '', 1), 'M', 'B')
if no_main_tip != {'Q1', 'Q2', 'D2', 'D3', 'D4', 'M0'}:
    errors.append('S805/control: without ^<main tip> head M base B must print M0 as well, got %s' % sorted(no_main_tip))
for e in errors:
    print('FAIL: ' + e)
if not errors:
    print('PASS: S805 documented command: ' + COMMAND)
sys.exit(bool(errors))
PY
test_done
