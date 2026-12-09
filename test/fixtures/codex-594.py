"""#594 public adoption/guard tests. All mutations stay in SANDBOX.

No Git write commands, network calls or model-record emitter. Minimal Git
metadata is fixture data, not a checkout of the developer's repository.
Manifest/provenance assertions deliberately do not prescribe a serialization.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import stat
import subprocess
import sys

ROOT = Path(sys.argv[1]).resolve()
SCENARIO = int(sys.argv[2])
TMP = Path(os.environ['SANDBOX']).resolve()
FILES = ('hooks/git-guardrails', 'hooks/read-command.py', 'hooks/rules.sh',
         'lib/markdown.sh', 'lib/changes.sh', 'lib/model-record.sh', 'lib/model-record-epic.py',
         'skills/pre-merge-review/model-record-gate.sh',
         # A71 addendum 1 D3 (#767): the link-2 step of the bundled guard.
         'skills/pre-merge-review/scenario-gate.sh', 'lib/link2.py',
         # A97 addendum 5 (#735): the Review pair is judged through the score lookup,
         # so the Module and the two policy files it reads travel with the gate.
         'lib/model-scores.sh', 'policy/MODEL-SCORES.md', 'policy/model-ids.tsv')
LINK2_FILES = ('skills/pre-merge-review/scenario-gate.sh', 'lib/link2.py')
PAIR_FILES = ('lib/model-scores.sh', 'policy/MODEL-SCORES.md', 'policy/model-ids.tsv')
OLD_REV = '1' * 40
NEW_REV = '2' * 40


def require(ok, message):
    assert ok, message


def snapshot(path):
    paths = [path, *sorted(path.rglob('*'))] if path.exists() else []
    return {str(p.relative_to(path)): ('link', os.readlink(p)) if p.is_symlink()
            else ('file', stat.S_IMODE(p.stat().st_mode), p.read_bytes()) if p.is_file()
            else ('dir', stat.S_IMODE(p.stat().st_mode)) for p in paths}


def git_metadata(path, revision=None):
    g = path / '.git'
    (g / 'objects').mkdir(parents=True)
    (g / 'refs/heads').mkdir(parents=True)
    (g / 'HEAD').write_text((revision or 'ref: refs/heads/main') + '\n')
    (g / 'config').write_text('[core]\nrepositoryformatversion = 0\nbare = false\n'
                             '[remote "origin"]\nurl = https://github.com/Example-Owner/Guard-Fixture.git\n')


WF = TMP / 'workflow'
shutil.copytree(ROOT, WF, symlinks=True, ignore=shutil.ignore_patterns(
    '.git', '.guardrails', '.agents', '.claude', '.codex', 'CLAUDE.md', 'prep', '__pycache__'))
git_metadata(WF, OLD_REV)
PROJECT = TMP / "project spaces ' dollar$"
PROJECT.mkdir()
git_metadata(PROJECT)
ENV = {k: v for k, v in os.environ.items()
       if not k.startswith(('CLAUDE_WORKFLOW_', 'GH_', 'GIT_')) and k != 'GITHUB_TOKEN'}
ENV.update(HOME=str(TMP / 'home'), CODEX_HOME=str(TMP / 'user-codex'),
           SPEC_DRIVEN_GUARDRAILS_DIR=str(WF), GIT_CONFIG_NOSYSTEM='1',
           GIT_CONFIG_GLOBAL=os.devnull, PYTHONDONTWRITEBYTECODE='1')
Path(ENV['CODEX_HOME']).mkdir()


def run(*args, cwd=WF, env=ENV, input=None):
    return subprocess.run(list(map(str, args)), cwd=cwd, env=env, input=input,
                          capture_output=True, text=True)


def adopt(*flags, rc=0, project=PROJECT):
    before = snapshot(Path(ENV['CODEX_HOME']))
    result = run(WF / 'adopt.sh', '--runtime', 'codex', *flags, project)
    require(result.returncode == rc,
            f'adoption expected exit {rc}, got {result.returncode}: {result.stdout}{result.stderr}')
    require(snapshot(Path(ENV['CODEX_HOME'])) == before, 'adoption changed CODEX_HOME')
    return result.stdout + result.stderr


def bundle():
    p = PROJECT / '.codex/sdg-guard'
    require(p.is_dir() and not p.is_symlink(), '--hooks did not install real .codex/sdg-guard directory')
    return p


def command():
    doc = json.loads((PROJECT / '.codex/hooks.json').read_text())
    return doc['hooks']['PreToolUse'][-1]['hooks'][0]['command']


def status(rc, state):
    before = snapshot(PROJECT)
    out = adopt('--status', rc=rc)
    require(snapshot(PROJECT) == before, 'status wrote project files')
    require(re.search(r'(?:bundle|sdg-guard)[^\n]*\b' + state + r'\b', out, re.I),
            f'status did not identify bundle as {state}: {out}')
    require('activation: unverified' in out, 'status omitted activation: unverified')
    return out


def list_files():
    # Architect gave an example filename, not a mandatory pathname. Locate
    # the plain hand-kept list by its entry-point row, without fixing its name.
    candidates = []
    for path in WF.rglob('*'):
        if not path.is_file() or path.is_symlink() or '.git' in path.parts:
            continue
        try:
            rows = [line.strip() for line in path.read_text().splitlines()
                    if line.strip() and not line.lstrip().startswith('#')]
        except UnicodeError:
            continue
        if 'hooks/git-guardrails' in rows:
            candidates.append((path, rows))
    require(candidates, 'hand-kept Codex guard bundle list is absent')
    require(len(candidates) == 1, 'multiple candidate guard bundle lists')
    path, names = candidates[0]
    require(len(names) == len(set(names)) and set(names) == set(FILES),
            f'bundle list must contain exactly the thirteen accepted paths: {names}')
    return names


def verify_manifest(b):
    path = b / 'MANIFEST'
    require(path.is_file(), 'bundle MANIFEST is absent')
    text = path.read_text()
    require(OLD_REV in text, 'MANIFEST omits source revision')
    # Accept text rows or JSON entries. Check association within each entry,
    # rather than accepting seven unrelated digests anywhere in the document.
    try:
        doc = json.loads(text)
    except ValueError:
        entries = text.splitlines()
    else:
        entries = []
        def walk(value, key=''):
            if isinstance(value, dict):
                for k, v in value.items():
                    entries.append(json.dumps({k: v})); walk(v, k)
            elif isinstance(value, list):
                for v in value:
                    entries.append(json.dumps(v)); walk(v)
        walk(doc)
    for name in FILES:
        digest = hashlib.sha256((b / name).read_bytes()).hexdigest()
        mode = stat.S_IMODE((b / name).stat().st_mode)
        modes = (str(mode), oct(mode), format(mode, 'o'), format(mode, '04o'))
        require(any(name in e and digest in e and any(m in e for m in modes) for e in entries),
                f'MANIFEST lacks associated sha256 and mode for {name}')


def guard_fixture():
    """Reuse #593's recording fake gh, never its setup/emitter or Git writes."""
    bindir = TMP / 'bin'
    bindir.mkdir()
    for name in ('bash', 'sh', 'env', 'git', 'python3', 'dirname', 'mktemp', 'rm',
                 'cat', 'grep', 'sed', 'awk', 'sort', 'tr', 'head', 'date', 'readlink'):
        source = shutil.which(name)
        if source:
            (bindir / name).symlink_to(source)
    fake = bindir / 'gh'
    fake.write_text('#!/bin/sh\nexec ' + shlex.quote(shutil.which('python3')) + ' ' +
                    shlex.quote(str(ROOT / 'test/fixtures/merge-repo-593.py')) + ' --fake-gh "$@"\n')
    fake.chmod(0o755)
    env = {k: ENV[k] for k in ('HOME', 'CODEX_HOME', 'GIT_CONFIG_NOSYSTEM', 'GIT_CONFIG_GLOBAL')}
    env.update(PATH=str(bindir), TMPDIR=str(TMP), PYTHONDONTWRITEBYTECODE='1')
    for name in ('STATE', 'CALLS', 'ERRORS'):
        env['REPO593_' + name] = str(TMP / name.lower())
    (PROJECT / 'WORKFLOW-ADOPTION.md').write_text(
        '| quality-review-before-merge | yes | date | fixture |\n'
        '| process-multi-agent-roles | yes | date | fixture |\n')
    sub = PROJECT / 'different working directory'
    sub.mkdir()
    # Synthetic evidence, never emitted or posted as role reports.
    rows = []
    for index, stage in enumerate(('Discovery', 'Planning', 'Test', 'Implementation', 'Review')):
        marker = '<!-- model-record: stage=' + stage + ' model="gpt-6.1-sol"'
        if stage == 'Review':
            marker += ' floor-basis="Same model as Implementation."'
        rows.append(f'2026-10-0{index + 2}T00:00:00Z\t{marker} -->')
    def invoke(guard, kind='role', cmd='gh pr merge 41', installed=False, merge_only=True):
        Path(env['REPO593_STATE']).write_text(json.dumps(
            dict(kind=kind, conflict=False, failure='', stage_rows='\n'.join(rows))))
        for name in ('CALLS', 'ERRORS'):
            Path(env['REPO593_' + name]).write_text('')
        payload = json.dumps(dict(hook_event_name='PreToolUse', tool_name='Bash',
                                  cwd=str(sub), tool_input=dict(command=cmd)))
        args = ['bash', '-c', guard] if installed else [str(guard)] + (['--merge-only'] if merge_only else [])
        result = run(*args, cwd=sub, env=env, input=payload)
        require(not Path(env['REPO593_ERRORS']).read_text(), 'unsupported #593 fake-gh request')
        return result.returncode, result.stdout, result.stderr
    return invoke


def epic_release_fixture():
    """Release-shaped PR #648 on #651's offline REST fake, run against a bundled gate copy."""
    import importlib.util
    spec = importlib.util.spec_from_file_location('epic651', ROOT / 'test/fixtures/epic-651.py')
    epic = importlib.util.module_from_spec(spec); spec.loader.exec_module(epic)
    bindir = TMP / 'epic-bin'; bindir.mkdir()
    for name in ('bash', 'sh', 'env', 'git', 'python3', 'dirname', 'mktemp', 'rm', 'cat', 'grep',
                 'sed', 'awk', 'sort', 'tr', 'head', 'date', 'readlink', 'sleep', 'kill', 'jq'):
        source = shutil.which(name)
        if source: (bindir / name).symlink_to(source)
    fake = bindir / 'gh'
    fake.write_text('#!/bin/sh\nexec ' + shlex.quote(shutil.which('python3')) + ' ' +
                    shlex.quote(str(ROOT / 'test/fixtures/epic-651.py')) + ' serve "$@"\n')
    fake.chmod(0o755)
    project = TMP / 'epic-project'; project.mkdir(); git_metadata(project)
    (project / 'WORKFLOW-ADOPTION.md').write_text(
        '| quality-review-before-merge | yes | date | fixture |\n'
        '| process-multi-agent-roles | yes | date | fixture |\n')
    data = epic.world()
    data['issues/609/comments'] = epic.comments(*(epic.marker(s) for s in epic.STAGES if s != 'Test'))
    (TMP / 'epic-world.json').write_text(json.dumps(data))
    env = {k: ENV[k] for k in ('HOME', 'GIT_CONFIG_NOSYSTEM', 'GIT_CONFIG_GLOBAL')}
    env.update(PATH=str(bindir), TMPDIR=str(TMP), PYTHONDONTWRITEBYTECODE='1',
               EPIC_DATA=str(TMP / 'epic-world.json'), EPIC_LOG=str(TMP / 'epic-calls'))
    def run_gate(gate):
        result = run('bash', gate, '648', cwd=project, env=env)
        return result.stdout + result.stderr
    return run_gate


def link2_fixture():
    """#767 link-2 arm (S407, A71 addendum 1 D3): the fake gh from
    test/fixtures/link2-helpers.sh (built by the case file, passed as
    LINK2_FAKEBIN), a yes project (LINK2_PROJECT) and PR 12, whose head adds
    S9, a heading its base lacks. No network."""
    state = Path(os.environ['FAKE_LINK2'])
    project = Path(os.environ['LINK2_PROJECT'])
    head = os.environ['LINK2_HEAD_SHA']
    env = dict(ENV, FAKE_LINK2=str(state),
               PATH=os.environ['LINK2_FAKEBIN'] + os.pathsep + os.environ['PATH'])
    def invoke(guard, covered=False):
        for old in state.iterdir():
            old.unlink()
        (state / 'calls.log').write_text('')
        (state / 'pr-12.json').write_text(json.dumps(
            {'number': 12, 'head': {'sha': head}, 'base': {'ref': 'main'}}))
        (state / 'ts-main.md').write_text('### S1 \u2014 one\n\n### S2 \u2014 two\n')
        (state / ('ts-' + head + '.md')).write_text(
            '### S1 \u2014 one\n\n### S2 \u2014 two\n\n### S9 \u2014 added by the PR\n')
        issues = [{'number': 1, 'body': '**Covers:** S1, S2'}]
        if covered:
            issues.append({'number': 767, 'body': '## Related\n**Covers:** F13, S9'})
        (state / 'issues.json').write_text(json.dumps(issues))
        payload = json.dumps(dict(tool_name='Bash', cwd=str(project),
                                  tool_input=dict(command='gh pr merge 12')))
        result = run(guard, '--merge-only', cwd=project, env=env, input=payload)
        return result.returncode, result.stdout, result.stderr
    return invoke


def pair_gate_fixture():
    """A97 addendum 5 (#735): a gate copy run directly on PR 246 of the REST fake the
    case file built (PAIR_FAKEBIN, FAKE_GH_DATA): ok Implementation and Review records,
    nothing else for the gate to find. Returns the gate's stdout and checks its exit. The
    Review pair never changes a guard exit code, so it is observed in this output."""
    plain = TMP / 'pair-plain'; plain.mkdir()
    env = dict(ENV, FAKE_GH_DATA=os.environ['FAKE_GH_DATA'],
               PATH=os.environ['PAIR_FAKEBIN'] + os.pathsep + os.environ['PATH'])
    def gate(path):
        result = run('bash', path, '246', cwd=plain, env=env)
        require(result.returncode == 0, f'{path}: gate exit {result.returncode}: {result.stderr}')
        return result.stdout
    return gate


def parity(target, invoke, installed=False):
    reasons = {'missing': 'without a review marker for the current commit',
               'fail': 'ci-593: fail', 'pending': 'ci-593: pending',
               'stale': 'behind its base', 'role': 'role-played run', 'eligible': ''}
    for kind, reason in reasons.items():
        for cmd in ('gh pr merge 41', 'gh pr merge 41 --repo Example-Owner/Guard-Fixture'):
            source = invoke(WF / 'hooks/git-guardrails', kind, cmd)
            require(source[0] == (0 if kind == 'eligible' else 2) and reason in source[2],
                    f'{kind}: source fixture did not reach intended verdict: {source}')
            require(not source[1] and 'warning:' not in source[2].lower(),
                    f'{kind}: source fixture unexpectedly warned: {source}')
            actual = invoke(target, kind, cmd, installed=installed)
            require(actual == source, f'{kind}: bundled stdout/stderr/exit differ: {actual} != {source}')
    for cmd in ('git reset --hard', 'git clean -fd', 'git push origin main', 'printf hello'):
        require(invoke(target, cmd=cmd, installed=installed) == (0, '', ''),
                f'merge-only bundle acquired unrelated check: {cmd}')



# A47 fault injection lives only in the disposable interpreter. Events name
# persisted records and filesystem operations, never private product functions.
INJECTOR = r"""
import ctypes
import errno
import json
import os
from pathlib import Path
import time
project = Path(os.environ['FAULT_PROJECT'])
receipt = Path(os.environ['FAULT_RECEIPT'])
point = os.environ['FAULT_POINT']
side = os.environ.get('FAULT_SIDE', 'before')
record = project / '.guardrails/installation.json'
def hit(event, when):
    if event != point or when != side:
        return
    receipt.write_text(event + ':' + when)
    if os.environ.get('FAULT_PAUSE'):
        deadline = time.monotonic() + 12
        while not Path(os.environ['FAULT_RELEASE']).exists():
            if time.monotonic() > deadline:
                os._exit(87)
            time.sleep(0.02)
        return
    os._exit(86)
def stage_path(value):
    try:
        return Path(os.fsdecode(value)).is_relative_to(project / '.codex') and '.sdg-guard-stage-' in os.fsdecode(value)
    except TypeError:
        return False
for operation in ('replace', 'rename'):
    original = getattr(os, operation)
    def replacement(src, dst, *args, _original=original, **kwargs):
        event = None
        if Path(os.fsdecode(dst)) == record:
            try:
                doc = json.loads(Path(src).read_text())
                tx = doc.get('guard_bundle_transaction')
                event = 'record-' + (tx['phase'] if tx else 'clear')
            except (OSError, ValueError, KeyError, TypeError):
                pass
        hit(event, 'before')
        result = _original(src, dst, *args, **kwargs)
        hit(event, 'after')
        return result
    setattr(os, operation, replacement)
original_write = Path.write_bytes
def write(self, data):
    if stage_path(self) and str(self).endswith('/hooks/rules.sh'):
        hit('stage-write', 'before')
        result = original_write(self, data)
        hit('stage-write', 'after')
        return result
    return original_write(self, data)
Path.write_bytes = write
for operation in ('unlink', 'remove', 'rmdir'):
    original = getattr(os, operation)
    def removal(path, *args, _original=original, _operation=operation, **kwargs):
        event = None
        if stage_path(path):
            path = Path(path)
            event = ('delete-stage' if _operation == 'rmdir' and path.name.startswith('.sdg-guard-stage-')
                     else 'delete-directory' if _operation == 'rmdir'
                     else 'delete-manifest' if path.name == 'MANIFEST' else 'delete-payload')
            # A47's retained evidence is an independent deletion-order oracle.
            if path.name == 'MANIFEST':
                remaining = list(path.parent.iterdir())
                if remaining != [path]:
                    receipt.write_text('MANIFEST removed before old payload/directories')
                    os._exit(88)
        hit(event, 'before')
        result = _original(path, *args, **kwargs)
        hit(event, 'after')
        return result
    setattr(os, operation, removal)
# Intercept the two A47 platform exchanges, including libc syscall fallback.
# Proxies preserve ctypes argtypes/restype assignment and native return values.
class Exchange:
    def __init__(self, native):
        object.__setattr__(self, 'native', native)
    def __setattr__(self, name, value):
        setattr(self.native, name, value)
    def __call__(self, *args):
        paths = []
        for arg in args:
            value = getattr(arg, 'value', arg)
            if isinstance(value, bytes):
                paths.append(os.fsdecode(value))
        active = str(project / '.codex/sdg-guard')
        relevant = active in paths and any('.sdg-guard-stage-' in p for p in paths)
        if relevant:
            if point == 'unsupported-exchange':
                receipt.write_text('unsupported-exchange')
                ctypes.set_errno(errno.ENOSYS)
                return -1
            hit('exchange', 'before')
        result = self.native(*args)
        if relevant and result == 0:
            hit('exchange', 'after')
        return result
original_get = ctypes.CDLL.__getattr__
def get(self, name):
    value = original_get(self, name)
    if name in ('renameatx_np', 'renameat2', 'syscall'):
        value = Exchange(value)
        setattr(self, name, value)
    return value
ctypes.CDLL.__getattr__ = get
"""


def record_path():
    return PROJECT / '.guardrails/installation.json'


def record():
    return json.loads(record_path().read_text())


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def changed_source(revision=NEW_REV):
    path = WF / 'hooks/rules.sh'
    path.write_bytes(path.read_bytes() + ('\n# generation ' + revision + '\n').encode())
    (WF / '.git/HEAD').write_text(revision + '\n')


def policy_control():
    adopt('--hooks')
    invoke = guard_fixture()
    baseline = invoke(command(), kind='missing', installed=True)
    require(baseline[0] == 2 and 'without a review marker for the current commit' in baseline[2],
            f'missing-review control did not reach policy refusal: {baseline}')
    print('GREEN control: installed missing-review refusal has exit 2', flush=True)
    return invoke, baseline


def policy_same(invoke, baseline, label):
    actual = invoke(command(), kind='missing', installed=True)
    require(actual == baseline, f'{label}: interrupted policy stdout/stderr/exit changed: {actual} != {baseline}')


def fault_env(point, side='before', pause=False):
    injection = TMP / 'transaction-injection'
    injection.mkdir(exist_ok=True)
    (injection / 'sitecustomize.py').write_text(INJECTOR)
    receipt = TMP / 'transaction-receipt'
    receipt.unlink(missing_ok=True)
    release = TMP / 'writer-release'
    release.unlink(missing_ok=True)
    return dict(ENV, PYTHONPATH=str(injection), FAULT_PROJECT=str(PROJECT),
                FAULT_POINT=point, FAULT_SIDE=side, FAULT_RECEIPT=str(receipt),
                FAULT_PAUSE='1' if pause else '', FAULT_RELEASE=str(release))


def interrupt(point, side, invoke, baseline):
    env = fault_env(point, side)
    result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT, env=env)
    policy_same(invoke, baseline, point + ':' + side)
    receipt = Path(env['FAULT_RECEIPT'])
    require(receipt.exists() and receipt.read_text() == point + ':' + side,
            f'{point}:{side}: required transaction interruption point not reached')
    require(result.returncode != 0, f'{point}:{side}: interrupted refresh reported success')
    print(f'injected {point}:{side}; exact installed policy preserved', flush=True)


def complete(invoke, baseline):
    adopt('--hooks')
    status(0, 'current')
    rec = record()
    require(rec['version'] == 4 and rec['guard_bundle_transaction'] is None,
            'successful explicit retry did not clear version-4 transaction')
    require(not list((PROJECT / '.codex').glob('.sdg-guard-stage-*')),
            'successful explicit retry left staging artifacts')
    require(rec['guard_bundle']['manifest_sha256'] == digest(bundle() / 'MANIFEST'),
            'committed digest does not authenticate active MANIFEST')
    policy_same(invoke, baseline, 'completed retry')


def seed_transaction(phase='preparing', arrangement='old', partial=False):
    """Build genuine manifests through adoption, then seed specified A47 state.

    No product helpers or historical source snapshot are used for recovery.
    """
    old = TMP / 'old-generation'
    shutil.copytree(bundle(), old)
    changed_source()
    other = TMP / 'new-project'; other.mkdir(); git_metadata(other)
    adopt('--hooks', project=other)
    new = other / '.codex/sdg-guard'
    stage = PROJECT / '.codex/.sdg-guard-stage-QA594'
    if arrangement == 'old':
        shutil.copytree(new, stage)
    else:
        shutil.copytree(old, stage)
        shutil.rmtree(bundle())
        shutil.copytree(new, PROJECT / '.codex/sdg-guard')
    tx = dict(phase=phase, staging_path=str(stage.relative_to(PROJECT)),
              old_manifest_sha256=digest(old / 'MANIFEST'),
              new_manifest_sha256=digest(new / 'MANIFEST'))
    rec = record()
    rec.update(version=4, guard_bundle_transaction=tx)
    rec['guard_bundle']['manifest_sha256'] = tx['new_manifest_sha256' if phase == 'cleanup' else 'old_manifest_sha256']
    record_path().write_text(json.dumps(rec))
    if partial:
        (stage / 'hooks/rules.sh').write_bytes(b'')
    return stage, tx


def pending_read_only(flags, classification, invoke, baseline):
    before = snapshot(PROJECT)
    result = run(WF / 'adopt.sh', '--runtime', 'codex', *flags, PROJECT)
    out = result.stdout + result.stderr
    require(result.returncode == 1 and 'recovery pending' in out.lower(),
            f'{flags}: valid transaction must report recovery pending with exit 1: {out}')
    require(re.search(r'(?:bundle|sdg-guard)[^\n]*\b' + classification + r'\b', out, re.I),
            f'{flags}: pending transaction lost {classification} content classification: {out}')
    require('activation: unverified' in out, 'pending status omits unverified activation')
    require('TiesL' in out and 'outside' in out and 'sandbox' in out,
            'pending status omits explicit recovery by TiesL outside sandbox')
    require(snapshot(PROJECT) == before, f'{flags}: pending transaction or staging changed')
    policy_same(invoke, baseline, 'read-only pending')


def conflict_unchanged(label, offending=None):
    before = snapshot(PROJECT)
    result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT)
    out = result.stdout + result.stderr
    require(result.returncode == 1 and 'conflict' in out.lower(), f'{label}: expected ownership conflict exit 1: {out}')
    if offending:
        require(offending in out, f'{label}: refusal omitted offending path {offending}: {out}')
    require(snapshot(PROJECT) == before, f'{label}: conflict wrote project files')


def transaction_scenario():
    import time
    invoke, baseline = policy_control()
    if SCENARIO in (420, 421, 423, 424):
        points = {420: ('record-preparing',), 421: ('record-ready',),
                  423: ('record-cleanup',),
                  424: ('delete-payload', 'delete-directory', 'delete-manifest', 'delete-stage', 'record-clear')}[SCENARIO]
        backup = TMP / 'initial-project'; shutil.copytree(PROJECT, backup, symlinks=True)
        old_digest = digest(bundle() / 'MANIFEST')
        changed_source()
        for point in points:
            for side in ('before', 'after'):
                shutil.rmtree(PROJECT); shutil.copytree(backup, PROJECT, symlinks=True)
                interrupt(point, side, invoke, baseline)
                rec = record(); tx = rec.get('guard_bundle_transaction')
                if point in ('record-preparing', 'record-ready'):
                    require(digest(bundle() / 'MANIFEST') == old_digest,
                            point + ': active generation changed before exchange')
                if point == 'record-preparing':
                    require(tx is None if side == 'before' else tx and tx['phase'] == 'preparing',
                            'preparation record interruption exposed neither expected complete record')
                if point == 'record-ready':
                    require(tx and tx['phase'] == ('preparing' if side == 'before' else 'ready'),
                            'ready record interruption exposed wrong phase')
                    require(digest(PROJECT / tx['staging_path'] / 'MANIFEST') == tx['new_manifest_sha256'],
                            'ready record did not retain verified new staging')
                if point == 'record-cleanup':
                    require(tx and tx['phase'] == ('ready' if side == 'before' else 'cleanup'),
                            'ownership replacement exposed wrong phase')
                    require(digest(bundle() / 'MANIFEST') == tx['new_manifest_sha256'],
                            'ownership commit occurred before new active generation')
                    require(digest(PROJECT / tx['staging_path'] / 'MANIFEST') == tx['old_manifest_sha256'],
                            'ownership commit did not preserve complete old staging')
                if tx:
                    committed = tx['new_manifest_sha256' if tx['phase'] == 'cleanup' else 'old_manifest_sha256']
                    require(rec['guard_bundle']['manifest_sha256'] == committed,
                            'record phase and committed ownership digest disagree')
                if point.startswith('delete-'):
                    require(tx and tx['phase'] == 'cleanup', 'old generation removed before ownership commit')
                    stage = PROJECT / tx['staging_path']
                    if point in ('delete-payload', 'delete-directory'):
                        require(digest(stage / 'MANIFEST') == tx['old_manifest_sha256'],
                                'cleanup removed old MANIFEST before payload/directories')
                    if point == 'delete-stage' or (point == 'delete-manifest' and side == 'after'):
                        require(not stage.exists() or not list(stage.iterdir()), 'MANIFEST removed before old stage was empty')
                if point == 'record-clear':
                    require(not list((PROJECT / '.codex').glob('.sdg-guard-stage-*')),
                            'transaction cleared before old stage was absent')
                complete(invoke, baseline)
    elif SCENARIO == 422:
        backup = TMP / 'initial-project'; shutil.copytree(PROJECT, backup, symlinks=True)
        old_digest = digest(bundle() / 'MANIFEST'); changed_source()
        for side in ('before', 'after'):
            shutil.rmtree(PROJECT); shutil.copytree(backup, PROJECT, symlinks=True)
            interrupt('exchange', side, invoke, baseline)
            tx = record()['guard_bundle_transaction']; stage = PROJECT / tx['staging_path']
            require(tx['phase'] == 'ready', 'exchange interruption lost ready record')
            require(digest(bundle() / 'MANIFEST') == (old_digest if side == 'before' else tx['new_manifest_sha256']),
                    'exchange interruption left wrong active generation')
            require(digest(stage / 'MANIFEST') == (tx['new_manifest_sha256'] if side == 'before' else old_digest),
                    'exchange interruption left wrong staged generation')
            complete(invoke, baseline)
    elif SCENARIO == 425:
        stage, tx = seed_transaction(partial=True)
        interrupt('stage-write', 'after', invoke, baseline)
        require(record()['guard_bundle_transaction']['phase'] == 'preparing', 'interrupted recovery lost preparing phase')
        complete(invoke, baseline)
    elif SCENARIO == 426:
        stage, tx = seed_transaction(partial=True)
        changed_source('3' * 40)
        interrupt('record-ready', 'before', invoke, baseline)
        new_tx = record()['guard_bundle_transaction']
        require(new_tx['phase'] == 'preparing' and new_tx['new_manifest_sha256'] != tx['new_manifest_sha256'],
                'retry did not record new target digest from current source')
        require(new_tx['old_manifest_sha256'] == tx['old_manifest_sha256'] and new_tx['staging_path'] == tx['staging_path'],
                'retry changed old digest or exact staging path')
        require(digest(stage / 'MANIFEST') == new_tx['new_manifest_sha256'], 'rebuilt stage differs from retargeted digest')
        require('3' * 40 in (stage / 'MANIFEST').read_text(), 'retry retained historical source revision')
        require((stage / 'hooks/rules.sh').read_bytes() == (WF / 'hooks/rules.sh').read_bytes(), 'retry retained historical source bytes')
        complete(invoke, baseline)
    elif SCENARIO == 427:
        stage, tx = seed_transaction()
        target = bundle() / 'hooks/rules.sh'; target.write_bytes(target.read_bytes() + b'\n# tampering\n')
        conflict_unchanged('tampered active despite transaction', '.codex/sdg-guard')
        policy_same(invoke, baseline, 'tamper refusal')
        # Restore fixture tampering, then prove explicit recovery is still possible.
        shutil.copy2(TMP / 'old-generation/hooks/rules.sh', target)
        complete(invoke, baseline)
    elif SCENARIO == 428:
        stage, tx = seed_transaction()
        pending_read_only(('--status',), 'stale', invoke, baseline)
        good = record()
        mutations = [[], {}, dict(tx, phase='unknown'), dict(tx, phase=3),
                     dict(tx, staging_path='/tmp/foreign'), dict(tx, staging_path='.codex/../foreign'),
                     dict(tx, staging_path='.codex/.sdg-guard-stage-'), dict(tx, staging_path='.codex/.sdg-guard-stage-a/b'),
                     dict(tx, old_manifest_sha256='A' * 64), dict(tx, new_manifest_sha256=3),
                     dict(tx, extra=True), {k: v for k, v in tx.items() if k != 'phase'},
                     dict(tx, new_manifest_sha256=tx['old_manifest_sha256'])]
        for bad in mutations:
            rec = dict(good, guard_bundle_transaction=bad)
            record_path().write_text(json.dumps(rec))
            conflict_unchanged('malformed transaction ' + repr(bad))
        rec = dict(good); rec['guard_bundle'] = dict(good['guard_bundle'], manifest_sha256='0' * 64)
        record_path().write_text(json.dumps(rec)); conflict_unchanged('inconsistent committed digest')
        record_path().write_text(json.dumps(good)); complete(invoke, baseline)
    elif SCENARIO == 429:
        stage, tx = seed_transaction(partial=True)
        outside = TMP / 'foreign-target'; outside.mkdir(); (outside / 'sentinel').write_text('foreign')
        baseline_tree = snapshot(outside)
        for parent in (stage, bundle()):
            target = parent / 'hooks/rules.sh'; saved = target.read_bytes(); mode = stat.S_IMODE(target.stat().st_mode)
            target.unlink(); target.symlink_to(outside / 'sentinel')
            conflict_unchanged('symlink transaction entry', str(target.relative_to(PROJECT)))
            require(snapshot(outside) == baseline_tree, 'transaction followed external symlink')
            target.unlink(); target.write_bytes(saved); target.chmod(mode)
        # The stage itself must also never be followed or removed.
        saved_stage = TMP / 'saved-stage'; stage.rename(saved_stage); stage.symlink_to(outside, target_is_directory=True)
        conflict_unchanged('symlink stage', tx['staging_path'])
        require(snapshot(outside) == baseline_tree, 'stage symlink target changed')
        stage.unlink(); saved_stage.rename(stage)
        complete(invoke, baseline)
    elif SCENARIO == 430:
        old = snapshot(bundle()); changed_source()
        env = fault_env('unsupported-exchange')
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT, env=env)
        receipt = Path(env['FAULT_RECEIPT'])
        require(receipt.exists(), 'unsupported atomic exchange injector not reached')
        require(result.returncode == 1, 'unsupported exchange must refuse refresh with exit 1')
        require(snapshot(bundle()) == old, 'unsupported exchange changed active bundle')
        policy_same(invoke, baseline, 'unsupported exchange')
        complete(invoke, baseline)
    elif SCENARIO == 431:
        changed_source(); env = fault_env('record-preparing', 'after', pause=True)
        child = subprocess.Popen([str(WF / 'adopt.sh'), '--runtime', 'codex', '--hooks', str(PROJECT)],
                                 cwd=WF, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            deadline = time.monotonic() + 6
            receipt = Path(env['FAULT_RECEIPT'])
            while not receipt.exists() and child.poll() is None and time.monotonic() < deadline:
                time.sleep(0.02)
            require(receipt.exists(), 'overlapping-writer control never reached locked preparing transition')
            before = snapshot(PROJECT)
            for flags in ((), ('--hooks',)):
                result = run(WF / 'adopt.sh', '--runtime', 'codex', *flags, PROJECT)
                require(result.returncode == 1, f'overlapping writer {flags} did not refuse')
                require(snapshot(PROJECT) == before, f'overlapping writer {flags} wrote adoption files')
            policy_same(invoke, baseline, 'paused writer')
        finally:
            Path(env['FAULT_RELEASE']).touch()
            child.communicate(timeout=15)
        complete(invoke, baseline)
    elif SCENARIO in (432, 433):
        phase = 'preparing' if SCENARIO == 432 else 'cleanup'
        stage, tx = seed_transaction(phase, 'old' if phase == 'preparing' else 'new', partial=phase == 'preparing')
        for flags in ((), ('--status',)):
            pending_read_only(flags, 'stale' if phase == 'preparing' else 'current', invoke, baseline)
        complete(invoke, baseline)
    elif SCENARIO == 434:
        historical = TMP / 'historical-start'
        shutil.copytree(PROJECT, historical, symlinks=True)
        failures = []
        for version in (1, 2, 3):
            shutil.rmtree(PROJECT)
            # Construct each exact historical schema from an actual installation.
            shutil.copytree(historical, PROJECT, symlinks=True)
            rec = record()
            rec.pop('guard_bundle_transaction', None); rec['version'] = version
            if version < 3:
                rec.pop('guard_bundle', None); shutil.rmtree(bundle())
                ignore = PROJECT / '.gitignore'
                ignore.write_text(ignore.read_text().replace('/.codex/sdg-guard\n', ''))
                old_group = {'matcher': 'Bash', 'hooks': [{'type': 'command', 'command':
                    shlex.quote(str(PROJECT / '.guardrails/source/hooks/git-guardrails')) + ' --merge-only'}]}
                if version == 1:
                    rec.pop('managed_hook', None); (PROJECT / '.codex/hooks.json').unlink()
                else:
                    rec['managed_hook'] = old_group
                    (PROJECT / '.codex/hooks.json').write_text(json.dumps({'hooks': {'PreToolUse': [old_group]}}))
            record_path().write_text(json.dumps(rec, indent=2, sort_keys=True) + '\n')
            before = snapshot(PROJECT)
            # Version 2's owned source-path command is readable but stale.
            out = adopt('--status', rc=1 if version == 2 else 0)
            require('malformed/foreign provenance' not in out, f'version {version}: historical record rejected')
            require(snapshot(PROJECT) == before, f'version {version}: status upgraded provenance')
            adopt()
            require(record()['version'] == version, f'version {version}: default adoption upgraded provenance')
            print(f'GREEN control: version {version} read without implicit upgrade', flush=True)
            out = adopt('--hooks')
            if record()['version'] != 4:
                failures.append(f'version {version}: explicit bundle adoption did not upgrade to version 4')
                continue
            require('upgrade' in out.lower() and '4' in out, f'version {version}: upgrade not reported')
            complete(invoke, baseline)
        require(not failures, '; '.join(failures))
    elif SCENARIO == 435:
        status(0, 'current')
        # Valid default absence and invalid input remain separate exit controls.
        absent = TMP / 'default-project'; absent.mkdir(); git_metadata(absent)
        adopt(project=absent); adopt('--status', project=absent)
        invalid = TMP / 'not-a-project'; invalid.mkdir()
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--status', invalid)
        require(result.returncode == 2, 'invalid input did not exit 2')
        changed_source(); status(1, 'stale')
        # Seed helper expects unchanged old source; it still creates a distinct new digest.
        stage, tx = seed_transaction()
        pending_read_only(('--status',), 'stale', invoke, baseline)
        complete(invoke, baseline)


def current_directory_adoption():
    failures = []
    env = dict(ENV)
    env.pop('SDG_ADOPTION_LOCK_FD', None)
    for runtime, flags in (('claude', ()), ('codex', ('--runtime', 'codex'))):
        project = TMP / ('no-project-argument-' + runtime)
        project.mkdir(); git_metadata(project)
        before_home = snapshot(Path(env['HOME']))
        before_codex = snapshot(Path(env['CODEX_HOME']))
        result = run('/bin/bash', WF / 'adopt.sh', *flags, cwd=project, env=env)
        if result.returncode != 0:
            failures.append(f'{runtime}: current-directory adoption expected exit 0, got '
                            f'{result.returncode}: {result.stdout}{result.stderr}')
            continue
        for name in ('PRD.md', 'TEST-SCENARIOS.md', 'WORKFLOW-ADOPTION.md', '.gitignore'):
            require((project / name).is_file(), f'{runtime}: adoption omitted {name}')
        for name in ('pre-commit', 'commit-msg', 'pre-push'):
            require(os.access(project / '.git/hooks' / name, os.X_OK),
                    f'{runtime}: adoption omitted executable native hook {name}')
        if runtime == 'claude':
            require((project / 'CLAUDE.md').resolve() == WF / 'WORKFLOW.md',
                    'claude: adoption omitted workflow instructions')
            require((project / '.claude/settings.json').resolve() == WF / 'settings/session-hooks.json',
                    'claude: adoption omitted settings link')
        else:
            source = project / '.guardrails/source'
            require(source.is_symlink() and source.resolve() == WF,
                    'codex: adoption did not link workflow source')
            require('spec-driven-guardrails: begin' in (project / 'AGENTS.md').read_text(),
                    'codex: adoption omitted managed instructions')
            require(json.loads((project / '.guardrails/installation.json').read_text())['runtime'] == 'codex',
                    'codex: adoption omitted runtime provenance')
            require(not (project / '.codex/sdg-guard').exists(),
                    'codex: default adoption installed opt-in guard bundle')
        require(snapshot(Path(env['HOME'])) == before_home and
                snapshot(Path(env['CODEX_HOME'])) == before_codex,
                f'{runtime}: project adoption changed user configuration')
        print(f'GREEN control: {runtime} current-directory adoption postconditions', flush=True)
    require(not failures, '; '.join(failures))


def lock_environment_scenario(kind):
    import fcntl
    import time
    invoke, baseline = policy_control()
    # Normal public adoption already exercised the serializer's inherited FD.
    status(0, 'current')
    print('GREEN control: legitimate internally inherited lock completed adoption', flush=True)
    changed_source(); env = fault_env('record-preparing', 'after', pause=True)
    child = subprocess.Popen([str(WF / 'adopt.sh'), '--runtime', 'codex', '--hooks', str(PROJECT)],
                             cwd=WF, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    fd = None
    try:
        deadline = time.monotonic() + 60
        receipt = Path(env['FAULT_RECEIPT'])
        while not receipt.exists() and child.poll() is None and time.monotonic() < deadline:
            time.sleep(0.02)
        require(receipt.exists() and receipt.read_text() == 'record-preparing:after',
                'overlapping-writer control never reached locked preparing transition')
        require(child.poll() is None, 'lock holder exited before second writer')
        # Confirm the target really is locked, independently of its environment.
        target_fd = os.open(PROJECT, os.O_RDONLY)
        try:
            try:
                fcntl.flock(target_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                pass
            else:
                raise AssertionError('paused writer is not holding the target project lock')
        finally:
            os.close(target_fd)
        pass_fds = ()
        value = '999999'
        if kind == 'stale':
            fd = os.open(TMP, os.O_RDONLY)
            value = str(fd); os.close(fd); fd = None
        elif kind == 'unrelated':
            other = TMP / 'unrelated-project'; other.mkdir(); git_metadata(other)
            fd = os.open(other, os.O_RDONLY)
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            value = str(fd); pass_fds = (fd,)
        before = snapshot(PROJECT)
        result = subprocess.run([str(WF / 'adopt.sh'), '--runtime', 'codex', '--hooks', str(PROJECT)],
                                cwd=WF, env=dict(ENV, SDG_ADOPTION_LOCK_FD=value),
                                pass_fds=pass_fds, capture_output=True, text=True, timeout=10)
        unchanged = snapshot(PROJECT) == before
        print(f'{kind} descriptor: second writer exit {result.returncode}; '
              f'project unchanged={unchanged}', flush=True)
    finally:
        Path(env['FAULT_RELEASE']).touch()
        first_out, first_err = child.communicate(timeout=15)
        if fd is not None:
            os.close(fd)
    require(result.returncode != 0,
            f'{kind} SDG_ADOPTION_LOCK_FD={value}: overlapping writer expected nonzero exit, '
            f'got {result.returncode}; project unchanged={unchanged}')
    require(unchanged, f'{kind} SDG_ADOPTION_LOCK_FD={value}: overlapping writer changed project files')
    require(child.returncode == 0,
            f'legitimate inherited-lock writer failed after release: {first_out}{first_err}')
    complete(invoke, baseline)


def descendant_lock_scenario():
    import fcntl
    import time
    # This observer runs in the disposable writer interpreter, after the real
    # atomic replacement. It never changes the workflow source or lock state.
    injection = TMP / 'descendant-injection'
    injection.mkdir()
    (injection / 'sitecustomize.py').write_text(r'''
import json
import os
from pathlib import Path
import subprocess
import time
project = Path(os.environ['DESC_PROJECT'])
control = Path(os.environ['DESC_CONTROL'])
original_replace = os.replace
def wait(name):
    deadline = time.monotonic() + 20
    while not (control / name).exists():
        if time.monotonic() > deadline:
            os._exit(87)
        time.sleep(0.02)
def replace(src, dst, *args, **kwargs):
    result = original_replace(src, dst, *args, **kwargs)
    if Path(dst) == project / '.guardrails/installation.json':
        doc = json.loads(Path(dst).read_text())
        if (doc.get('guard_bundle_transaction') or {}).get('phase') == 'preparing':
            fd = int(os.environ['SDG_ADOPTION_LOCK_FD'])
            (control / 'paused').write_text(str(fd))
            wait('launch')
            env = {k: v for k, v in os.environ.items()
                   if not k.startswith('DESC_') and k != 'PYTHONPATH'}
            child = subprocess.run([os.environ['DESC_ADOPT'], '--runtime', 'codex',
                                    '--hooks', str(project)], env=env,
                                   pass_fds=(fd,), capture_output=True, text=True, timeout=10)
            (control / 'result').write_text(json.dumps(dict(
                rc=child.returncode, stdout=child.stdout, stderr=child.stderr)))
            wait('release')
    return result
os.replace = replace
''')
    adopt('--hooks')
    status(0, 'current')
    print('GREEN control: normal serializer re-execution completed adoption', flush=True)
    changed_source()
    control = TMP / 'descendant-control'
    control.mkdir()
    env = dict(ENV, PYTHONPATH=str(injection), DESC_PROJECT=str(PROJECT),
               DESC_CONTROL=str(control), DESC_ADOPT=str(WF / 'adopt.sh'))
    first = subprocess.Popen([str(WF / 'adopt.sh'), '--runtime', 'codex', '--hooks', str(PROJECT)],
                             cwd=WF, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    def await_file(name):
        deadline = time.monotonic() + 12
        while not (control / name).exists() and first.poll() is None and time.monotonic() < deadline:
            time.sleep(0.02)
        require((control / name).exists(), f'descendant harness never reached {name}')
        require(first.poll() is None, f'first writer exited before {name}')
    def locked():
        fd = os.open(PROJECT, os.O_RDONLY)
        try:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return
            raise AssertionError('first writer does not hold the target project lock')
        finally:
            os.close(fd)
    try:
        await_file('paused')
        require(record()['guard_bundle_transaction']['phase'] == 'preparing',
                'first writer did not pause after preparing record replacement')
        locked()
        before = snapshot(PROJECT)
        (control / 'launch').touch()
        await_file('result')
        result = json.loads((control / 'result').read_text())
        locked()
        after = snapshot(PROJECT)
        changed = sorted(name for name in before.keys() | after.keys()
                         if before.get(name) != after.get(name))
        print(f'descendant writer exit {result["rc"]}; project unchanged={not changed}; '
              f'changed files={changed}', flush=True)
    finally:
        (control / 'release').touch()
        first_out, first_err = first.communicate(timeout=15)
    print(f'first writer after release exit {first.returncode}: {first_out}{first_err}', flush=True)
    # Always exercise the normal public path again, including recovery after
    # the current defect, before reporting the overlapping-writer assertion.
    adopt('--hooks')
    status(0, 'current')
    if result['rc'] == 0 and changed:
        require(first.returncode == 1 and
                'manifest digest or mode differs from ownership record' in first_out + first_err,
                f'defective overlap did not produce the predictable first-writer conflict: '
                f'{first.returncode}: {first_out}{first_err}')
    require(result['rc'] == 1,
            f'descendant overlapping writer expected exit 1, got {result["rc"]}; '
            f'project unchanged={not changed}; changed files={changed}')
    require(not changed, f'descendant overlapping writer changed project files: {changed}')
    require(first.returncode == 0,
            f'first writer failed after refused descendant: {first_out}{first_err}')



def cold_environment():
    # The test interpreter uses -B, but children must receive neither that flag
    # nor an inherited bytecode cache/prefix/startup suppression mechanism.
    env = {k: v for k, v in ENV.items() if not k.startswith('PYTHON')}
    env['PYTHONPATH'] = ''
    # Apple's system Python defaults to a HOME cache prefix. Explicitly select
    # ordinary adjacent caches, without disabling writes, on every platform.
    bindir = TMP / 'cold-python-bin'
    bindir.mkdir(exist_ok=True)
    shim = bindir / 'python3'
    shim.write_text('#!/bin/sh\nexec ' + shlex.quote(shutil.which('python3')) +
                    ' -X pycache_prefix= "$@"\n')
    shim.chmod(0o755)
    env['PATH'] = str(bindir) + os.pathsep + ENV['PATH']
    probe = run('python3', '-c',
                'import sys; print(sys.dont_write_bytecode); print(sys.pycache_prefix)', env=env)
    require(probe.returncode == 0 and probe.stdout == 'False\nNone\n',
            f'cold child did not enable ordinary local bytecode: {probe}')
    for path in list(WF.rglob('__pycache__')):
        shutil.rmtree(path)
    for path in list(WF.rglob('*.pyc')):
        path.unlink()
    return env


def readonly_probe(env, standalone=False):
    before = snapshot(TMP)
    args = (WF / 'adopt.sh', '--runtime', 'codex', '--status', PROJECT) if standalone else (
        WF / 'session-context.sh', '--runtime', 'codex', PROJECT)
    result = run(*args, env=env)
    out = result.stdout + result.stderr
    expected_rc = 1 if standalone and SCENARIO == 516 else 0
    require(result.returncode == expected_rc, f'read-only CLI exit: {result.returncode}: {out}')
    state = 'stale' if SCENARIO == 516 else 'absent'
    require(re.search(r'guard bundle: ' + state + r'\b', out), f'missing bundle diagnostic: {out}')
    runtime_state = 'installed' if SCENARIO == 516 else 'not-installed'
    require('runtime-hooks: ' + runtime_state in out and 'activation: unverified' in out,
            f'missing runtime/activation diagnostics: {out}')
    if SCENARIO == 516:
        require('Warning: Codex installation' in out and 'outside' in out and 'sandbox' in out,
                f'missing stale warning/recovery directions: {out}')
    after = snapshot(TMP)
    changed = sorted(k for k in before.keys() | after.keys() if before.get(k) != after.get(k))
    print(f'bytecode evidence platform={sys.platform} installation={PROJECT} checkout={WF} '
          f'exit={result.returncode} changed={changed}', flush=True)
    require(not changed, f'read-only CLI changed complete installation/checkout inventory or bytes: {changed}')


def killed(label, action):
    try:
        action()
    except AssertionError as error:
        print(f'KILLED {label}: {error}', flush=True)
    else:
        raise AssertionError('mutation survived: ' + label)


def bytecode_scenario():
    adopt('--hooks') if SCENARIO == 516 else adopt()
    if SCENARIO == 516:
        changed_source()
    env = cold_environment()
    # Public CLI fault controls mutate only the disposable workflow. A clean
    # suppressed run establishes diagnostics before writes/omissions are injected.
    standalone = SCENARIO == 517
    suppressed = dict(env, PYTHONDONTWRITEBYTECODE='1')
    readonly_probe(suppressed, standalone)
    target = WF / ('adopt.sh' if standalone else 'session-context.sh')
    original = target.read_text()
    anchor = 'set -Eeuo pipefail' if standalone else 'set -uo pipefail'
    require(anchor in original, 'CLI mutation anchor absent')
    try:
        for label, command in (
            ('new hidden file', 'touch "' + str(PROJECT / '.unexpected') + '"'),
            ('existing bytes', 'printf x >> "' + str(PROJECT / 'AGENTS.md') + '"')):
            target.write_text(original.replace(anchor, command + '\n' + anchor, 1))
            saved = (PROJECT / 'AGENTS.md').read_bytes()
            killed(label, lambda: readonly_probe(suppressed, standalone))
            (PROJECT / '.unexpected').unlink(missing_ok=True)
            (PROJECT / 'AGENTS.md').write_bytes(saved)
        # Keep the real backend invocation but suppress its visible diagnostics.
        target.write_text(original.replace(anchor, 'exec >/dev/null 2>&1\n' + anchor, 1))
        killed('diagnostics omitted', lambda: readonly_probe(suppressed, standalone))
    finally:
        target.write_text(original)
    if standalone:
        try:
            require('export PYTHONDONTWRITEBYTECODE=1' in original, 'status suppression mutation anchor absent')
            target.write_text(original.replace('export PYTHONDONTWRITEBYTECODE=1',
                                               'unset PYTHONDONTWRITEBYTECODE', 1))
            killed('status bytecode suppression removed', lambda: readonly_probe(env, True))
        finally:
            target.write_text(original)
            cold_environment()
    readonly_probe(env, standalone)


def exchange_evidence(label, result, stage, **observed):
    print(f'exchange evidence platform={sys.platform} active={bundle()} staging={stage} '
          f'result={label} exit={result.returncode} observed={observed} '
          f'diagnostics={result.stdout + result.stderr!r}', flush=True)


def native_linux_exchange():
    if not sys.platform.startswith('linux'):
        print(f'SKIP S518: actual platform={sys.platform}; real renameat2 RENAME_EXCHANGE '
              f'refresh requires Linux; checkout={WF} installation={PROJECT}', flush=True)
        return False
    adopt('--hooks')
    old = snapshot(bundle())
    changed_source()
    expected_project = TMP / 'expected-new-project'
    expected_project.mkdir(); git_metadata(expected_project)
    adopt('--hooks', project=expected_project)
    expected_new = snapshot(expected_project / '.codex/sdg-guard')
    require(old != expected_new, 'exchange fixture generations must differ')
    # Pause immediately after the real libc exchange, before cleanup can erase
    # the old generation. Compare every path, mode and byte in both directories.
    env = fault_env('exchange', 'after')
    result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT, env=env)
    tx = record().get('guard_bundle_transaction')
    require(tx and tx['phase'] == 'ready', 'native exchange did not retain recoverable ready record')
    stage = PROJECT / tx['staging_path']
    exchange_evidence('native-after-exchange', result, stage,
                      receipt=Path(env['FAULT_RECEIPT']).read_text() if Path(env['FAULT_RECEIPT']).exists() else 'absent',
                      active_digest=digest(bundle() / 'MANIFEST'), stage_digest=digest(stage / 'MANIFEST'))
    require(result.returncode == 86 and Path(env['FAULT_RECEIPT']).read_text() == 'exchange:after',
            'real native exchange never completed')
    def exchanged_trees():
        require(snapshot(stage) == old, 'native exchange did not move complete old tree to staging')
        require(snapshot(bundle()) == expected_new, 'native exchange did not activate complete expected new tree')
    exchanged_trees()
    require((bundle() / 'hooks/rules.sh').read_bytes() == (WF / 'hooks/rules.sh').read_bytes(),
            'native exchange did not activate distinct new source bytes')
    require(digest(bundle() / 'MANIFEST') == tx['new_manifest_sha256'] and
            tx['new_manifest_sha256'] != tx['old_manifest_sha256'], 'native exchange manifest mismatch')
    # Assert both generation oracles reject corruption in the observed trees.
    new = snapshot(bundle())
    for root, label in ((stage, 'old staged tree corrupted'), (bundle(), 'new active tree corrupted')):
        path = root / 'hooks/rules.sh'
        saved = path.read_bytes()
        try:
            path.write_bytes(saved + b'\n# exchange mutation\n')
            killed(label, exchanged_trees)
        finally:
            path.write_bytes(saved)
    status(1, 'current')  # valid new generation, transaction recovery still pending
    recovery = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT)
    require(recovery.returncode == 0, f'explicit recovery failed: {recovery.stdout}{recovery.stderr}')
    status_out = status(0, 'current')
    require(snapshot(bundle()) == new, 'recovery changed already exchanged new generation')
    require(record()['guard_bundle_transaction'] is None and not stage.exists(), 'recovery did not clean old tree')
    exchange_evidence('recovered-current', recovery, stage, status=status_out)
    return True


def refused_exchange():
    adopt('--hooks')
    old = snapshot(bundle())
    changed_source()
    backup = TMP / 'refusal-baseline'
    shutil.copytree(PROJECT, backup, symlinks=True)
    for error in ('ENOSYS', 'EACCES'):
        shutil.rmtree(PROJECT); shutil.copytree(backup, PROJECT, symlinks=True)
        env = fault_env('unsupported-exchange')
        injector = Path(env['PYTHONPATH']) / 'sitecustomize.py'
        injector.write_text(INJECTOR.replace('ctypes.set_errno(errno.ENOSYS)',
                                            'ctypes.set_errno(errno.' + error + ')'))
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT, env=env)
        tx = record().get('guard_bundle_transaction')
        require(tx and tx['phase'] == 'ready', error + ': refusal lost recoverable ready record')
        stage = PROJECT / tx['staging_path']
        exchange_evidence(error, result, stage, active_unchanged=snapshot(bundle()) == old)
        require(Path(env['FAULT_RECEIPT']).read_text() == 'unsupported-exchange', 'refusal injector not reached')
        require(result.returncode == 1 and 'exchange refused' in result.stdout + result.stderr,
                error + ': refused exchange did not report failure')
        def active_unchanged():
            require(snapshot(bundle()) == old, error + ': refusal changed old active tree')
        active_unchanged()
        target = bundle() / 'hooks/rules.sh'; saved = target.read_bytes()
        try:
            target.write_bytes(saved + b'\n# unsafe refusal mutation\n')
            killed(error + ' unsafe active-tree control', active_unchanged)
        finally:
            target.write_bytes(saved)
        require(digest(stage / 'MANIFEST') == tx['new_manifest_sha256'], 'refusal lost staged new tree')
        require((stage / 'hooks/rules.sh').read_bytes() == (WF / 'hooks/rules.sh').read_bytes(),
                'refusal lost staged new bytes')
        status(1, 'stale')
        adopt('--hooks'); status(0, 'current')
        require((bundle() / 'hooks/rules.sh').read_bytes() == (WF / 'hooks/rules.sh').read_bytes(),
                'explicit retry did not activate new generation')
        require(record()['guard_bundle_transaction'] is None and not stage.exists(), 'retry left pending state')
        print(f'exchange recovery evidence platform={sys.platform} active={bundle()} '
              f'staging={stage} error={error} retry=current transaction=cleared stage_exists={stage.exists()}', flush=True)


if SCENARIO in (515, 516, 517):
    bytecode_scenario()
elif SCENARIO == 518:
    if not native_linux_exchange():
        sys.exit(0)
elif SCENARIO == 519:
    refused_exchange()
elif SCENARIO == 444:
    descendant_lock_scenario()
elif SCENARIO == 440:
    current_directory_adoption()
elif SCENARIO in (441, 442, 443):
    lock_environment_scenario({441: 'invalid', 442: 'stale', 443: 'unrelated'}[SCENARIO])
elif SCENARIO >= 420:
    transaction_scenario()
elif SCENARIO == 397:
    adopt('--hooks')
    b = bundle()
    require({str(p.relative_to(b)) for p in b.rglob('*') if p.is_file()} == set(FILES) | {'MANIFEST'},
            'installed bundle contains missing or extra files')
    for name in FILES:
        require((b / name).read_bytes() == (WF / name).read_bytes(), f'{name}: bytes differ')
        require(stat.S_IMODE((b / name).stat().st_mode) == stat.S_IMODE((WF / name).stat().st_mode),
                f'{name}: modes differ')
        require(str(WF).encode() not in (b / name).read_bytes(), f'{name}: contains clone path')
    verify_manifest(b)
    require('.codex/sdg-guard/hooks/git-guardrails' in command() and '--merge-only' in command()
            and '.guardrails/source' not in command(), 'hook command does not target bundle')
    before = snapshot(PROJECT)
    adopt('--hooks')
    require(snapshot(PROJECT) == before, 'repeated --hooks changed installation')
elif SCENARIO == 398:
    adopt()
    require(not (PROJECT / '.codex/sdg-guard').exists(), 'default adoption created a bundle')
elif SCENARIO == 399:
    for variant in ('parent', 'bundle', 'inner'):
        q = TMP / variant; q.mkdir(); git_metadata(q)
        outside = TMP / ('target-' + variant); outside.mkdir()
        codex = q / '.codex'
        if variant == 'parent':
            codex.symlink_to(outside, target_is_directory=True); offending = '.codex'
        else:
            codex.mkdir()
            if variant == 'bundle':
                (codex / 'sdg-guard').symlink_to(outside, target_is_directory=True)
                offending = '.codex/sdg-guard'
            else:
                (codex / 'sdg-guard').mkdir()
                (outside / 'sentinel').write_text('foreign\n')
                (codex / 'sdg-guard/inner').symlink_to(outside / 'sentinel')
                offending = '.codex/sdg-guard/inner'
        (q / 'AGENTS.md').write_text('must survive preflight\n')
        before, target_before = snapshot(q), snapshot(outside)
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', q)
        require(result.returncode == 1, f'{variant}: symlink adoption must refuse, got {result.returncode}')
        require(offending in result.stdout + result.stderr, f'{variant}: refusal omitted offending path {offending}')
        require(snapshot(q) == before and snapshot(outside) == target_before, f'{variant}: refusal wrote files')
elif SCENARIO == 400:
    # A97 addendum 5 (#735): a visibly fake table and mapping in the sandbox copy, so the
    # Review pair of the case's PR fails (Implementation opus, Review sonnet, Fixture Hi/Lo).
    shutil.copyfile(os.environ['PAIR_TABLE'], WF / 'policy/MODEL-SCORES.md')
    shutil.copyfile(os.environ['PAIR_MAPPING'], WF / 'policy/model-ids.tsv')
    adopt('--hooks')
    invoke = guard_fixture()
    parity(WF / 'hooks/git-guardrails', invoke)  # validate all source controls before feature assertion
    require('.codex/sdg-guard/' in command(), 'installed command still targets source instead of bundle')
    parity(command(), invoke, installed=True)
    (PROJECT / '.guardrails/source').unlink()
    parity(command(), invoke, installed=True)
    (PROJECT / '.guardrails/source').symlink_to(TMP / 'missing-source')
    parity(command(), invoke, installed=True)
    # The Review pair: the installed gate judges it exactly as the WF gate does, from its own
    # copy of the table and mapping (permission-baseline: it runs without .guardrails/source).
    pair = pair_gate_fixture()
    met = 'model-record: stage=Review floor not met:'
    source_gate = WF / 'skills/pre-merge-review/model-record-gate.sh'
    installed_gate = bundle() / 'skills/pre-merge-review/model-record-gate.sh'
    source_out = pair(source_gate)
    require(met in source_out and 'Fixture Lo' in source_out and 'Fixture Hi' in source_out,
            f'control: the WF gate did not fail the pair against the fixture table: {source_out!r}')
    require(pair(installed_gate) == source_out,
            f'the installed gate prints another pair line than the WF gate: {pair(installed_gate)!r} != {source_out!r}')
    (WF / 'policy/MODEL-SCORES.md').unlink()
    (WF / 'policy/model-ids.tsv').unlink()
    gone = pair(source_gate)
    require('model-record: stage=Review floor not checked:' in gone and met not in gone,
            f'control: the WF gate without its policy files did not print floor not checked: {gone!r}')
    require(pair(installed_gate) == source_out,
            f'the installed gate changed once the WF policy files were deleted: {pair(installed_gate)!r}')
elif SCENARIO == 401:
    adopt('--hooks'); b = bundle()
    foreign = PROJECT / '.codex/foreign.txt'; foreign.write_text('foreign\n')
    before_command = command(); before = snapshot(b)
    changed = WF / 'hooks/rules.sh'; changed.write_text(changed.read_text() + '\n# refresh fixture\n')
    (WF / '.git/HEAD').write_text(NEW_REV + '\n')
    adopt()
    require(snapshot(b) == before, 'default adoption refreshed or removed bundle')
    project_before = snapshot(PROJECT)
    out = adopt('--hooks')
    project_after = snapshot(PROJECT)
    altered = {name for name in project_before.keys() | project_after.keys()
               if project_before.get(name) != project_after.get(name)}
    require(all(name == '.guardrails/installation.json' or name.startswith('.codex/sdg-guard/')
                for name in altered), f'refresh wrote outside owned bundle/record: {altered}')
    require((b / 'hooks/rules.sh').read_bytes() == changed.read_bytes(), 'explicit refresh did not copy changed file')
    require(foreign.read_text() == 'foreign\n' and command() == before_command, 'refresh changed foreign file or command')
    for name in FILES:
        if name != 'hooks/rules.sh':
            require(snapshot(b)[name] == before[name], f'refresh changed unrelated file {name}')
    require(all(s in out for s in ('hooks/rules.sh', OLD_REV, NEW_REV)), 'refresh omits changed path or old/new revisions')
    require(re.search(r'trust[^\n]*(?:not re-prompted|not reprompted)', out, re.I), 'refresh omits trust is not re-prompted')
    status(0, 'current')
    cold = cold_environment()
    before_all = snapshot(TMP)
    result = run(WF / 'adopt.sh', '--runtime', 'codex', '--status', PROJECT, env=cold)
    require(result.returncode == 0 and 'guard bundle: current' in result.stdout, 'cold refresh status missing')
    require(snapshot(TMP) == before_all, 'cold refresh status wrote installation/checkout')
    print(f'S401 cold status platform={sys.platform} checkout={WF} project={PROJECT} exit={result.returncode}')
elif SCENARIO == 402:
    adopt('--hooks')
    recpath = PROJECT / '.guardrails/installation.json'
    rec = json.loads(recpath.read_text())
    old_group = {'matcher': 'Bash', 'hooks': [{'type': 'command', 'command':
        shlex.quote(str(PROJECT / '.guardrails/source/hooks/git-guardrails')) + ' --merge-only'}]}
    old_rec = {k: rec[k] for k in ('owner', 'runtime', 'checkout', 'links')}
    old_rec.update(version=2, managed_hook=old_group)
    recpath.write_text(json.dumps(old_rec))
    (PROJECT / '.codex/hooks.json').write_text(json.dumps({'hooks': {'PreToolUse': [old_group]}}))
    b = PROJECT / '.codex/sdg-guard'
    if b.exists(): shutil.rmtree(b)
    out = adopt('--hooks')
    require('.codex/sdg-guard/' in command(), 'owned version-2 hook was not migrated to bundle')
    require(json.loads(recpath.read_text())['version'] > 2, 'older provenance did not upgrade')
    require('/hooks' in out and re.search(r'(?:review|trust)', out, re.I), 'migration omitted one-time /hooks review/trust')
    before = snapshot(PROJECT); adopt('--hooks')
    require(snapshot(PROJECT) == before, 'migration repeated or duplicated definition')
elif SCENARIO == 403:
    adopt(); status(0, 'absent')
    adopt('--hooks'); b = bundle(); status(0, 'current')
    changed = WF / 'hooks/rules.sh'; changed.write_text(changed.read_text() + '\n# stale fixture\n')
    (WF / '.git/HEAD').write_text(NEW_REV + '\n')
    out = status(1, 'stale')
    require('outside' in out.lower() and 'sandbox' in out.lower() and 'TiesL' in out,
            'stale status omits refresh by TiesL outside sandbox')
    adopt('--hooks'); status(0, 'current')
    target = b / 'lib/model-record.sh'; original = target.read_bytes()
    target.write_bytes(original + b'\n# corrupt\n'); status(1, 'corrupt')
    target.write_bytes(original); target.unlink(); status(1, 'corrupt')
    shutil.rmtree(b); status(1, 'absent')
    invalid = TMP / 'invalid'; invalid.mkdir()
    result = run(WF / 'adopt.sh', '--runtime', 'codex', '--status', invalid)
    require(result.returncode == 2, 'invalid status must exit 2')
elif SCENARIO == 404:
    for variant in ('unrecorded', 'tampered'):
        q = TMP / variant; q.mkdir(); git_metadata(q)
        if variant == 'tampered':
            adopt('--hooks', project=q)
            b = q / '.codex/sdg-guard'
            require(b.is_dir(), '--hooks did not install bundle needed for tamper test')
            target = b / 'lib/model-record.sh'; target.write_bytes(target.read_bytes() + b'\n# tampered\n')
        else:
            b = q / '.codex/sdg-guard'; b.mkdir(parents=True)
            (b / 'foreign').write_text('unowned\n')
        (q / 'AGENTS.md').write_text('pending update must survive\n')
        before = snapshot(q)
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', q)
        require(result.returncode == 1, f'{variant}: expected bundle ownership conflict, got {result.returncode}')
        require('conflict' in (result.stdout + result.stderr).lower(), f'{variant}: missing conflict diagnostic')
        require(snapshot(q) == before, f'{variant}: conflict wrote adoption files')
elif SCENARIO == 405:
    # Amended by #750 (A66 D4): the project answers yes, so the only config
    # adoption may write is the managed project_doc_max_bytes line in the
    # project .codex/config.toml (comments and blank lines aside).
    (PROJECT / 'WORKFLOW-ADOPTION.md').write_text(
        '| process-multi-agent-roles | yes | date | fixture |\n')
    home = Path(ENV['HOME']); before = snapshot(home)
    adopt(); adopt('--hooks')
    require(snapshot(home) == before, 'adoption wrote HOME/Codex config')
    config = PROJECT / '.codex/config.toml'
    require(config.is_file(), 'a yes adoption wrote no project .codex/config.toml')
    if config.is_file():
        lines = [l.strip() for l in config.read_text().splitlines()
                 if l.strip() and not l.strip().startswith('#')]
        require(lines == ['project_doc_max_bytes = 65536'],
                f'project Codex config holds more than the managed key line: {lines}')
    require(not list(PROJECT.rglob('hooks.state')), 'adoption wrote hooks.state')
    for p in PROJECT.rglob('*'):
        if p.is_file() and not p.is_symlink() and '.git' not in p.parts:
            require(b'trust_level' not in p.read_bytes(), f'adoption wrote trust_level: {p}')
elif SCENARIO in (406, 407):
    # First validate the fake-gh controls and accepted closure even on the red
    # tree; missing feature assertions must not conceal a broken harness.
    names = FILES
    built = TMP / 'list-only-bundle'
    for name in names:
        target = built / name; target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(WF / name, target)
    invoke = guard_fixture()
    parity(built / 'hooks/git-guardrails', invoke)
    if SCENARIO == 407:
        epic_arm = epic_release_fixture()
        gate = built / 'skills/pre-merge-review/model-record-gate.sh'
        # Control: the helper is merge-relevant only for release-shaped heads (A52); the
        # complete bundle blocks the release PR on the child's missing Test record.
        full = epic_arm(gate)
        require('role-played' in full and '#609' in full and 'Test' in full,
                f'epic release control did not block with the complete bundle: {full!r}')
        # Link-2 arm (#767): the gate and lib/link2.py act only in a yes
        # project, so their ablation is observed on the link-2 fixture.
        link2 = link2_fixture()
        guard = built / 'hooks/git-guardrails'
        full = link2(guard)
        require(full[0] == 2 and 'S9' in full[1] + full[2],
                f'link-2 control: the complete bundle did not refuse the PR-added S9: {full!r}')
        covered = link2(guard, covered=True)
        require(covered[0] == 0, f'link-2 control: a covered S9 still refused: {covered!r}')
        # Pair arm (A97 addendum 5): the complete bundle never prints floor not checked.
        pair = pair_gate_fixture()
        complete = pair(gate)
        require('floor not checked' not in complete,
                f'pair control: the complete bundle printed floor not checked: {complete!r}')
        for name in names:
            if name == 'hooks/rules.sh': continue  # sourced but unused by merge-only
            if name in PAIR_FILES:
                # A97 addendum 5: the pair lines never block, so the ablation is observed in the
                # gate's output: floor not checked, naming the removed path. Never a score.
                target = built / name; saved = target.read_bytes(); mode = target.stat().st_mode
                target.unlink()
                try:
                    actual = pair(gate)
                    lines = [l for l in actual.splitlines()
                             if l.startswith('model-record: stage=Review floor not checked:')]
                    require(lines and any(name in l for l in lines),
                            f'{name}: ablation did not print floor not checked naming it: {actual!r}')
                finally:
                    target.write_bytes(saved); target.chmod(mode)
                continue
            if name in LINK2_FILES:
                target = built / name; saved = target.read_bytes(); mode = target.stat().st_mode
                target.unlink()
                try:
                    actual = link2(guard)
                    require(actual[0] == 0, f'{name}: ablation left the link-2 refusal unchanged: {actual!r}')
                finally:
                    target.write_bytes(saved); target.chmod(mode)
                continue
            target = built / name; saved = target.read_bytes(); mode = target.stat().st_mode
            target.unlink()
            try:
                if name == 'lib/model-record-epic.py':
                    # The legacy fixture reads PR detail without the helper (fallback), so only
                    # a release-shaped head observes its removal: the block must degrade.
                    actual = epic_arm(gate)
                    require(actual != full and 'role-played' not in actual,
                            f'{name}: ablation left epic release block unchanged: {actual!r}')
                    continue
                if name == 'hooks/git-guardrails':
                    require(not target.exists(), 'guard ablation did not remove entry point')
                    # Shell reports the missing entry point, rather than Python failing to exec.
                    actual = invoke(shlex.quote(str(target)) + ' --merge-only', installed=True)
                else:
                    actual = invoke(built / 'hooks/git-guardrails')
                require(actual[0] != 2, f'{name}: ablation left role-play block unchanged')
            finally:
                target.write_bytes(saved); target.chmod(mode)
    names = list_files()
    require(set(names) == {str(p.relative_to(built)) for p in built.rglob('*') if p.is_file()},
            'list-only build differs from declared closure')
elif SCENARIO == 408:
    names = FILES  # validate real closure and mutation controls before the missing-list assertion
    def tripwire():
        unknown = []
        for name in names:
            text = (WF / name).read_text()
            refs = re.findall(r'\$\{?own_dir\}?/([\w./-]+)', text)
            # Literal script-relative dependencies; do not execute shell text.
            script = r'(?:\$0|\$BASH_SOURCE(?:\[0\])?|\$\{BASH_SOURCE(?:\[0\])?\})'
            refs += re.findall(r'\$\(dirname\s+["\']?' + script + r'["\']?\)/([\w./-]+)', text)
            refs += re.findall(r'\$\{BASH_SOURCE(?:\[0\])?%{1,2}/\*\}/([\w./-]+)', text)
            for ref in refs:
                resolved = os.path.normpath(str(Path(name).parent / ref))
                if resolved not in names: unknown.append((name, resolved))
        return unknown
    # D858-5 (A88 addendum): the one declared SDG-only pair. A test-side constant,
    # never in the bundle list; it must still be found, so it fails once stale.
    SDG_ONLY = ('hooks/git-guardrails', 'local-macos-evidence.sh')
    def closure_problems():
        found = tripwire()
        problems = [f'unlisted source dependency: {pair}' for pair in found if pair != SDG_ONLY]
        if SDG_ONLY not in found:
            problems.append(f'stale SDG-only exception, no longer found: {SDG_ONLY}')
        return problems
    require(not closure_problems(), f'closure tripwire: {closure_problems()}')
    anchors = ('$own_dir', '${own_dir}', '$(dirname "${BASH_SOURCE[0]}")',
               '$(dirname "$0")', '$(dirname "$BASH_SOURCE")',
               '$(dirname "${BASH_SOURCE}")', '$(dirname "$BASH_SOURCE[0]")',
               '${BASH_SOURCE%/*}', '${BASH_SOURCE[0]%/*}')
    for anchor in anchors:
        for directive in ('.', 'source'):
            target = WF / 'hooks/git-guardrails'; original = target.read_text()
            try:
                target.write_text(original + '\n' + directive + ' "' + anchor + '/../lib/not-in-bundle.sh"\n')
                found = tripwire()
                require(('hooks/git-guardrails', 'lib/not-in-bundle.sh') in found,
                        f'tripwire mutation survived: {directive} {anchor}: lib/not-in-bundle.sh')
                require(any('lib/not-in-bundle.sh' in p for p in closure_problems()),
                        f'declared exception swallowed an undeclared dependency: {directive} {anchor}')
                print(f'S408: rejected {directive} {anchor}: {found}')
            finally:
                target.write_text(original)
    # The exception is exactly one pair: the same literal from another file still fails.
    other = WF / 'lib/markdown.sh'; original = other.read_text()
    try:
        other.write_text(original + '\n. "${BASH_SOURCE[0]%/*}/../local-macos-evidence.sh"\n')
        require(any('lib/markdown.sh' in p for p in closure_problems()),
                'declared exception covered another file than hooks/git-guardrails')
    finally:
        other.write_text(original)
    # Stale exception: the hook no longer names the verifier, so the pair is not found.
    target = WF / 'hooks/git-guardrails'; original = target.read_text()
    try:
        require('$own_dir/../local-macos-evidence.sh' in original, 'hook no longer names the verifier literal')
        target.write_text(original.replace('$own_dir/../local-macos-evidence.sh', '$verifier_path'))
        require(any('stale' in p for p in closure_problems()), 'stale SDG-only exception was not reported')
    finally:
        target.write_text(original)
    names = list_files()
    # Fail-closed arm: the list-only build lacks the verifier. In an SDG-origin
    # fixture its hook must refuse an eligible merge, and gh must see no verify read.
    built = TMP / 'list-only-bundle'
    for name in names:
        target = built / name; target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(WF / name, target)
    require(not (built / 'local-macos-evidence.sh').exists(), 'list-only build carries the verifier')
    invoke = guard_fixture()
    config = PROJECT / '.git/config'
    config.write_text(config.read_text().replace('https://github.com/Example-Owner/Guard-Fixture.git',
                                                  'https://github.com/TiesL/spec-driven-guardrails.git'))
    actual = invoke(built / 'hooks/git-guardrails', 'eligible', 'gh pr merge 41')
    require(actual[0] == 2 and 'guard.verifier-missing' in actual[2],
            f'bundled hook in an SDG fixture did not fail closed with guard.verifier-missing: {actual}')
    calls = [json.loads(l) for l in (TMP / 'calls').read_text().splitlines()]
    require(not any('verify' in ' '.join(c['argv']) for c in calls),
            f'fake gh saw a verify read: {calls}')
    print('S408: bundled hook fails closed in an SDG fixture:', actual[0])
elif SCENARIO == 409:
    adopt('--hooks')
    ignore = (PROJECT / '.gitignore').read_text()
    block = ignore.split('# spec-driven-guardrails: begin', 1)[1].split('# spec-driven-guardrails: end', 1)[0]
    require(re.search(r'^/\.codex/sdg-guard/?$', block, re.M), 'managed .gitignore omits /.codex/sdg-guard')
    rec = json.loads((PROJECT / '.guardrails/installation.json').read_text())
    require(rec['version'] > 2, 'bundle provenance version was not bumped beyond 2')
    text = json.dumps(rec)
    require('.codex/sdg-guard' in text, 'provenance omits owned bundle path')
    require(hashlib.sha256((bundle() / 'MANIFEST').read_bytes()).hexdigest() in text,
            'provenance omits MANIFEST digest')
    ignored = run('git', '-C', PROJECT, 'check-ignore', '.codex/sdg-guard/hooks/git-guardrails')
    require(ignored.returncode == 0, 'Git does not ignore installed bundle')
elif SCENARIO == 410:
    text = (WF / 'adapters/codex/permission-baseline.md').read_text()
    require('.codex/sdg-guard' in text, 'baseline omits installed .codex/sdg-guard bundle')
    for name in FILES:
        require(name in text, f'baseline warning omits {name}')
    require(re.search(r'\bthirteen files\b', text), 'baseline does not say the bundle has thirteen files')
    require(not re.search(r'\bten files\b', text), 'baseline still says the bundle has ten files')
    require(not re.search(r'\beight files\b', text), 'baseline still says the bundle has eight files')
    require(re.search(r'traceability-link-2[\s\S]{0,200}needs `lib/link2\.py`', text),
            'baseline does not state that the bundled gate needs lib/link2.py for traceability-link-2 yes')
    require(re.search(r'bundled[\s\S]{0,300}policy/MODEL-SCORES\.md', text, re.I),
            'baseline does not name the bundled score table policy/MODEL-SCORES.md')
    for token in ('merge hook optional and off', '[A]', 'quality-review-before-merge',
                  'WORKFLOW-ADOPTION.md', 'PATH', 'CLAUDE_WORKFLOW_GUARDRAILS_OFF',
                  'CLAUDE_WORKFLOW_MERGE_GUARD_OFF'):
        require(token.lower() in text.lower(), f'baseline omits {token}')
    for pattern, message in (
        (r'outside[^.\n]*sandbox', 'refresh outside sandbox'),
        (r'(?:not re-prompted|not reprompted|without a (?:new |fresh )?prompt)', 'content refresh trust limit'),
        (r'(?:negative|fails?)[\s\S]{0,1000}(?:content hash|untrusted)', 'live negative fallback'),
        (r'(?:positive|observed)[\s\S]{0,1000}(?:default|optional and off)', 'positive-live default condition')):
        require(re.search(pattern, text, re.I), f'baseline omits {message}')
elif SCENARIO == 411:
    adopt('--hooks')
    invoke = guard_fixture()
    baseline = invoke(command(), kind='missing', installed=True)
    require(baseline[0] == 2 and 'without a review marker for the current commit' in baseline[2],
            f'missing-review control did not reach policy refusal: {baseline}')
    backup = TMP / 'installed-before-refresh'
    shutil.copytree(PROJECT, backup, symlinks=True)
    for name in FILES:
        path = WF / name
        path.write_bytes(path.read_bytes() + b'\n# interrupted refresh fixture\n')
    (WF / '.git/HEAD').write_text(NEW_REV + '\n')
    # Inject only in the disposable adoption interpreter, never product code.
    # A partial write models interruption after opening/truncating a bundle file.
    injection = TMP / 'write-failure'
    injection.mkdir()
    (injection / 'sitecustomize.py').write_text("""
import os
from pathlib import Path
original = Path.write_bytes
project = Path(os.environ['FAIL_PROJECT'])
name = os.environ['FAIL_BUNDLE_FILE']
def interrupted(self, data):
    if self.is_relative_to(project / '.codex') and str(self).endswith('/' + name):
        original(self, b'')
        Path(os.environ['FAIL_RECEIPT']).write_text(name)
        raise OSError('injected bundle write interruption: ' + name)
    return original(self, data)
Path.write_bytes = interrupted
""")
    failures = []
    for name in FILES:
        shutil.rmtree(PROJECT)
        shutil.copytree(backup, PROJECT, symlinks=True)
        receipt = TMP / 'interruption-receipt'
        if receipt.exists(): receipt.unlink()
        env = dict(ENV, PYTHONPATH=str(injection), FAIL_PROJECT=str(PROJECT),
                   FAIL_BUNDLE_FILE=name, FAIL_RECEIPT=str(receipt))
        result = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT, env=env)
        require(receipt.exists() and receipt.read_text() == name,
                f'{name}: injection did not reach bundle write: {result.stdout}{result.stderr}')
        require(result.returncode != 0 and 'injected bundle write interruption' in result.stdout + result.stderr,
                f'{name}: injection did not report failed refresh: {result.stdout}{result.stderr}')
        actual = invoke(command(), kind='missing', installed=True)
        if actual != baseline:
            failures.append(f'{name}: interrupted refresh changed missing-review verdict: {actual} != {baseline}')
        recovery = run(WF / 'adopt.sh', '--runtime', 'codex', '--hooks', PROJECT)
        if recovery.returncode != 0:
            failures.append(f'{name}: explicit recovery refused (exit {recovery.returncode}): '
                            + recovery.stdout + recovery.stderr)
        else:
            status(0, 'current')
            recovered = invoke(command(), kind='missing', installed=True)
            require(recovered == baseline, f'{name}: recovered bundle changed policy: {recovered}')
        print(f'S411: exercised interrupted write and recovery for {name}')
    require(not failures, '\n'.join(failures))
    # Broaden existing recovery evidence to both refused native exchanges.
    refused_exchange()
else:
    raise AssertionError(f'unknown scenario {SCENARIO}')
print(f'S{SCENARIO}: passed')
