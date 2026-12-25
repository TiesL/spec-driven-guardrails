#!/usr/bin/env bash
# S1271 — the QA provenance line shape names the script's printed fields in its order, and script_sha256 hashes the script text of the fence (#1108 AC1, AC2; #1010; A128 D6)
# Covers: F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

# The reference hash of the script text, by a route that shares no slicing code with the Python below: the lines of
# SKILL.md between the `python3 - owner/repo ...` line and the first following bare `PY` line, both exclusive, each with its
# newline (A128 D2.2). Hashed with the repo's own convention (sha256sum where it exists, else shasum -a 256).
hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum | cut -d' ' -f1; else shasum -a 256 | cut -d' ' -f1; fi
}
skill="$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
shell_hash="$(sed -n '/^python3 - owner\/repo COMMENT_ID/,/^PY$/p' "$skill" | sed '1d;$d' | hash_stdin)"

python3 -I - "$TEST_REPO_ROOT" "$shell_hash" <<'PY' || fail "S1271 — QA provenance line shape against the comparison script"
"""The line shape of SKILL.md against the script it describes.

The published comparison fence is extracted as S468 extracts it and run on a small offline graph (real git in a
disposable repository, a fake `gh` that serves one raw comment): no network, no gh. Its printed fields, in order, are
the reference for (1) the `QA provenance:` shape and (2) the hash of the script text. It checks the shape against the
script; it does not check that an orchestrator writes the shape (A128 Q5 (1)).
"""
from pathlib import Path
import hashlib, os, re, shutil, subprocess, sys, tempfile

root = Path(sys.argv[1])
shell_hash = sys.argv[2]
text = (root / 'skills/role-contracts/SKILL.md').read_text()
section = text.split('## QA scenario comparison\n', 1)[1].split('\n## ', 1)[0]
blocks = re.findall(r'^```bash\n(.*?)^```$', section, re.M | re.S)
if len(blocks) != 1:
    print('FAIL: S1271/extract: the comparison fence must be unambiguous, found %d' % len(blocks))
    sys.exit(1)
block = blocks[0]
arguments = 'owner/repo COMMENT_ID FULL_DEVELOPER_HEAD_SHA APPLICABLE_BASE_SHA'
if block.count(arguments) != 1:
    print('FAIL: S1271/extract: the comparison invocation changed')
    sys.exit(1)
errors = []


def sha(data):
    return hashlib.sha256(data).hexdigest()


# --- (2) the hashed bytes: the block minus its first and last line, each line with its newline.
lines = block.splitlines(keepends=True)
if not (lines[0].startswith('python3 - ') and lines[0].rstrip('\n').endswith("<<'PY'") and lines[-1] == 'PY\n'):
    errors.append("S1271/fence-shape: the fence must open with the `python3 - ... <<'PY'` line and close with a bare `PY` line")
script_text = ''.join(lines[1:-1]).encode()
if not re.fullmatch(r'[0-9a-f]{64}', shell_hash):
    errors.append('S1271/hash-route: the shell route printed %r, not a SHA-256' % shell_hash)
elif sha(script_text) != shell_hash:
    errors.append('S1271/hash-agree: the Python slice hashes to %s, the shell pipeline to %s' % (sha(script_text), shell_hash))
# Falsifiers of the hash definition: the block hashed with its PY line, with its python3 line, whole, or with the final
# newline dropped must each differ from the reference.
for label, data in (('with the PY line', ''.join(lines[1:]).encode()),
                    ('with the python3 line', ''.join(lines[:-1]).encode()),
                    ('whole fence', block.encode()),
                    ('without the last newline', script_text[:-1])):
    if sha(data) == shell_hash:
        errors.append('S1271/hash-control: the hash of the script text %s equals the reference' % label)
    else:
        print('KILLED: S1271/hash %s' % label)

env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
env.update(GIT_AUTHOR_NAME='t', GIT_AUTHOR_EMAIL='t@example.invalid',
           GIT_COMMITTER_NAME='t', GIT_COMMITTER_EMAIL='t@example.invalid',
           GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM='1')
tmp = tempfile.mkdtemp(prefix='s1271-')
try:
    repo = Path(tmp) / 'repo'

    def git(*args):
        return subprocess.run(['git', '-C', str(repo), *args], check=True, env=env,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE).stdout

    def commit(data, message):
        (repo / 'TEST-SCENARIOS.md').write_bytes(data)
        git('add', '-A')
        git('commit', '-q', '-m', message)
        return git('rev-parse', 'HEAD').decode().strip()

    # Eleven lines with the change in the middle, so git's three lines of context stay clear of both ends of the file and the
    # patch applies at an offset after a line is added at the top (a main merge).
    OLD = b''.join(b'expected: old\n' if i == 6 else b'line %d\n' % i for i in range(1, 12))
    NEW = OLD.replace(b'expected: old\n', b'expected: new\n')
    PREFACE = b'new main preface\n'
    subprocess.run(['git', 'init', '-q', '-b', 'main', str(repo)], check=True, env=env)
    base = commit(OLD, 'base')
    head = commit(NEW, 'head')                       # QA's change, no main merge since
    git('checkout', '-q', '-b', 'later', base)
    later = commit(PREFACE + OLD, 'main moved')      # the applicable base after a main merge
    merged_head = commit(PREFACE + NEW, 'merged head')
    patch = git('diff', '--no-color', '--full-index', base, head, '--', 'TEST-SCENARIOS.md').decode()
    report_url = 'https://github.com/owner/repo/issues/40#issuecomment-123'
    body = (f'base: {base}\nbase_sha256: {sha(OLD)}\nresult_sha256: {sha(NEW)}\nempty: no\n~~~diff\n{patch}~~~\n')
    import json
    report = Path(tmp) / 'report.json'
    report.write_text(json.dumps({'123': dict(html_url=report_url,
                                              issue_url='https://api.github.com/repos/owner/repo/issues/40',
                                              body=body)}))
    bindir = Path(tmp) / 'bin'
    bindir.mkdir()
    gh = bindir / 'gh'
    gh.write_text('#!/bin/sh\n'
                  'if [ "$*" = "repo view --json nameWithOwner --jq .nameWithOwner" ]; then\n'
                  '  echo owner/repo\n'
                  'elif [ "$1" = api ]; then\n'
                  "  python3 -c 'import json,os,sys; print(json.dumps(json.load(open(os.environ[\"QA_COMMAND_REPORT\"]))[sys.argv[1].rsplit(\"/\",1)[-1]]))' \"$2\"\n"
                  'else\n  echo "unexpected gh invocation" >&2\n  exit 97\nfi\n')
    gh.chmod(0o755)
    run_env = dict(env, PATH=str(bindir) + os.pathsep + os.environ['PATH'], QA_COMMAND_REPORT=str(report))

    def printed(head_sha, applicable, how='fence'):
        """Run the fence (or a file copy of the script text) and return the printed line's (keys, values)."""
        if how == 'fence':
            argv = ['bash', '-c', block.replace(arguments, f'owner/repo 123 {head_sha} {applicable}')]
        else:
            argv = ['python3', how, 'owner/repo', '123', head_sha, applicable]
        out = subprocess.run(argv, cwd=repo, env=run_env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30)
        if out.returncode != 0:
            errors.append('S1271/run: the comparison exited %d: %s%s' % (out.returncode, out.stdout.decode(), out.stderr.decode()))
            return [], {}
        pairs = [t.split('=', 1) for t in out.stdout.decode().split()]
        return [k for k, _ in pairs], dict(pairs)

    keys, value = printed(head, base)
    mkeys, mvalue = printed(merged_head, later)
    if keys != mkeys:
        errors.append('S1271/print-order: the printed keys differ between a run without and with a main merge: %s / %s' % (keys, mkeys))
    # The contract's claim that the original_* fields equal the base fields when there is no main merge, and differ after one,
    # checked against independently computed identities (never read back from the script's own output).
    for label, got, want in (
            ('no main merge', value, dict(artifact=report_url, original_base=base, original_base_sha256=sha(OLD),
                                          original_qa_sha256=sha(NEW), base=base, base_sha256=sha(OLD), qa_sha256=sha(NEW),
                                          head=head, committed_sha256=sha(NEW), exit='0', result='match')),
            ('after a main merge', mvalue, dict(artifact=report_url, original_base=base, original_base_sha256=sha(OLD),
                                                original_qa_sha256=sha(NEW), base=later, base_sha256=sha(PREFACE + OLD),
                                                qa_sha256=sha(PREFACE + NEW), head=merged_head,
                                                committed_sha256=sha(PREFACE + NEW), exit='0', result='match'))):
        if got != want:
            errors.append('S1271/values: %s: printed %s, want %s' % (label, got, want))
    if value.get('original_base') != value.get('base') or mvalue.get('original_base') == mvalue.get('base'):
        errors.append('S1271/values: original_base must equal base without a main merge and differ from it after one')

    # --- A file copy of exactly the hashed bytes runs the same script and prints the same line; one changed byte hashes differently.
    copy = Path(tmp) / 'qa-compare.py'
    copy.write_bytes(script_text)
    ckeys, cvalue = printed(head, base, str(copy))
    if (ckeys, cvalue) != (keys, value):
        errors.append('S1271/copy-runs: a file copy of the hashed bytes printed %s, the fence %s' % (cvalue, value))
    if sha(copy.read_bytes()) != shell_hash:
        errors.append('S1271/copy-hash: the file copy does not hash to the reference')
    changed = bytearray(script_text)
    changed[len(changed) // 2] ^= 1
    if sha(bytes(changed)) == shell_hash:
        errors.append('S1271/copy-control: a copy with one changed byte hashes the same')
    else:
        print('KILLED: S1271/copy with one changed byte')

    # --- (1) the shape, against the printed keys.
    def shape_problems(names):
        problems = []
        if names[:2] != ['command', 'script_sha256']:
            problems.append('the first two names are %s, want command and script_sha256' % names[:2])
        if 'artifact' not in names or 'result' not in names:
            problems.append('the names %s lack artifact or result' % names)
        else:
            got = names[names.index('artifact'):names.index('result') + 1]
            if got != keys:
                problems.append('artifact..result is %s, the script prints %s' % (got, keys))
        if names[-2:] != ['findings', 'supersedes']:
            problems.append('the last two names are %s, want findings and supersedes' % names[-2:])
        return problems

    reference = ['command', 'script_sha256'] + keys + ['findings', 'supersedes']
    if shape_problems(reference):
        errors.append('S1271/control: the reference shape built from the printed keys fails its own check: %s' % shape_problems(reference))
    swapped = list(reference)
    i, j = swapped.index('base'), swapped.index('base_sha256')
    swapped[i], swapped[j] = swapped[j], swapped[i]
    swapped_head = list(reference)
    swapped_head[0], swapped_head[1] = swapped_head[1], swapped_head[0]
    for label, mutant in [('two fields reordered (base, base_sha256)', swapped),
                          ('command and script_sha256 reordered', swapped_head),
                          ('script_sha256 dropped', [n for n in reference if n != 'script_sha256'])] + [
                          ('%s dropped' % n, [x for x in reference if x != n])
                          for n in ('original_base', 'original_base_sha256', 'original_qa_sha256')]:
        if not shape_problems(mutant):
            errors.append('S1271/control: shape mutant survived: ' + label)
        else:
            print('KILLED: S1271/shape %s' % label)

    shapes = re.findall(r'^`QA provenance: (command=[^`]*)`$', section, re.M)
    if len(shapes) != 1:
        errors.append('S1271/shape: SKILL.md must carry exactly one `QA provenance: command=...` line shape, found %d' % len(shapes))
    else:
        names = [piece.split('=', 1)[0] for piece in shapes[0].split('; ')]
        errors += ['S1271/shape: ' + p for p in shape_problems(names)]
finally:
    shutil.rmtree(tmp, ignore_errors=True)
for e in errors:
    print('FAIL: ' + e)
if not errors:
    print('PASS: S1271 the line shape names the script fields in print order; script_sha256 = %s' % shell_hash)
sys.exit(bool(errors))
PY
test_done
