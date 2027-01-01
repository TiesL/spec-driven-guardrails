#!/usr/bin/env python3
"""Scenario driver for S1431, S1432 and S1433 (#1219; A174; D246; D247): what a failed epic worker says in public,
and where the text that the gate drops goes.

Usage: python3 epic-error-1219.py <scenario> <repo root> <sandbox>

Seam: Check.copied_tree of test/fixtures/epic-651.py, as in A171 addendum 1. The copied helper gets a plant at its
`elif mode == 'collect':` and `elif mode == 'manifest':` lines. The plant reads the JSON file that S1219_PLANT names:
the mode it acts in, the bytes it writes to stderr and how it then ends. No planted token is in the environment of
this case. Each arm is one gate run, judged by its stdout, stderr and exit status and by the files it leaves. The
expected lines are A174's; the gate and helper of BASE, the merge base, show that the cause lines are today's.
"""
import calendar
import datetime
import hashlib
import importlib.util
import json
import os
import re
import stat
import subprocess
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True

BASE = '262527fb63423319c9195fc68f2de48b37edf59b'  # the merge base of #1219
FOLDER = 'SDG_EPIC_ERROR_DIR'
CAUSE = 'epic traversal incomplete: '
BARE = CAUSE + 'worker failed'  # today's last line, which the summary replaces
REASON = 'epic inheritance incomplete (retrieval, reader, cap, snapshot or timeout)'
WARNING = 'warning: model-record-gate ' + REASON + '; skipping the incomplete check.'
INCOMPLETE = 'role-play-unchecked: ' + REASON + '\n'
WORDS = 'amber lantern harbour'
NAME = re.compile(r'epic-worker-[0-9]{4}[0-9T:._-]*Z?-[0-9]+\.log')
STAMP = re.compile(r'([0-9]{4})-?([0-9]{2})-?([0-9]{2})[T ]([0-9]{2}):?([0-9]{2}):?([0-9]{2})')

IMPORT = 'from urllib.parse import quote\n'
SUPERVISE = "    elif mode == 'supervise':\n"
# The gate's worker block, before its first step.
WORKER = '  epic_tmp="$2"; number="$3"; remaining="$4"\n'
PLANT = '''

def _s1219_plant(mode):
    spec = os.environ.get('S1219_PLANT')
    if not spec:
        return
    plan = json.loads(Path(spec).read_bytes())
    if plan['mode'] != mode:
        return
    os.write(2, bytes.fromhex(plan['stderr']))
    act = plan['act']
    if act == 'exit':
        os._exit(plan['code'])
    if act == 'kill-self':
        os.kill(os.getpid(), plan['signal'])
        os._exit(98)
    if act == 'kill-worker':
        # The worker leads the process group that its steps run in.
        if os.getppid() != os.getpgrp():
            os._exit(99)
        os.kill(os.getppid(), plan['signal'])
        os._exit(0)
    if act == 'unknown-row':
        os.write(1, b's1219-unknown\\trow\\n')
        os._exit(0)
    raise {'incomplete': Incomplete, 'fetch': FetchError, 'value': ValueError}[act](plan['message'])


def _s1219_leak():
    """The control's leaking copy: the dropped lines also go out with the public prefix."""
    real = Runner.process

    def leaking(self, args, *rest, **kwargs):
        rc, raw, err = real(self, args, *rest, **kwargs)
        if rc and '--epic-worker' in args:
            err += ''.join('epic traversal incomplete: ' + line + '\\n' for line in err.split('\\n')
                           if line and not line.startswith('epic traversal incomplete: '))
        return rc, raw, err
    Runner.process = leaking

'''


def plan(mode, act, stderr=b'', **more):
    return dict(more, mode=mode, act=act, stderr=stderr.hex())


def step(name, status, note=''):
    return f'{BARE}: step {name}, exit status {status}{note}'


def ended(number, name):
    return f'{BARE}: ended by signal {number} ({name}), no failed step known'


def files(*folders):
    """Every file below the folders, apart from the bytecode caches that an interpreter may write."""
    return {p for folder in folders for p in folder.rglob('*') if p.is_file() and p.suffix != '.pyc'}


class Arms:
    def __init__(self, epic, root, sandbox):
        self.epic, self.root, self.sandbox = epic, root, sandbox
        self.t = epic.Check(root, sandbox)
        self.t.env.pop(FOLDER, None)  # every arm sets or clears the folder itself
        self.plant_file = sandbox / 's1219-plant.json'
        self.gate = self.tree(self.t, 's1219-planted')

    def tree(self, check, name, gate=(), leak=False):
        # A 60 s read limit, as in S571: no arm may end on a timeout instead of the planted end.
        helper = [(self.epic.READ_PIN, 'READ_SECONDS = 60\n'), (IMPORT, IMPORT + PLANT)]
        for mode in ('collect', 'manifest'):
            line = f"    elif mode == '{mode}':\n"
            helper.append((line, line + f"        _s1219_plant('{mode}')\n"))
        if leak:
            helper.append((SUPERVISE, SUPERVISE + '        _s1219_leak()\n'))
        return check.copied_tree(name, gate=gate, helper=tuple(helper))

    def base_gate(self):
        source = self.sandbox / 's1219-base'
        (source / 'skills/pre-merge-review').mkdir(parents=True)
        (source / 'lib').mkdir()
        for lib in (self.root / 'lib').glob('*.sh'):
            (source / 'lib' / lib.name).symlink_to(lib)
        for rel in (self.epic.GATE, self.epic.HELPER):
            (source / rel).write_bytes(subprocess.run(['git', 'show', BASE + ':' + rel], cwd=self.root,
                                                      capture_output=True, check=True).stdout)
        base = self.epic.Check(source, self.sandbox)
        gate = self.tree(base, 's1219-base-planted')
        self.t.failures += base.failures
        return gate

    def run(self, label, planted, folder=None, gate=None, kind='unchecked', world=None):
        env = self.t.env
        env.pop(FOLDER, None)
        env.pop('S1219_PLANT', None)
        if folder is not None:
            env[FOLDER] = str(folder)
        if planted is not None:
            self.plant_file.write_text(json.dumps(planted))
            env['S1219_PLANT'] = str(self.plant_file)
        return self.t.run(world or self.epic.world(), kind, label=label, gate=gate or self.gate,
                          exact=INCOMPLETE if kind == 'unchecked' else None)

    def fail(self, message):
        self.t.failures.append(message)

    def stderr_is(self, label, p, lines):
        want = ''.join(line + '\n' for line in lines + [WARNING])
        if p is not None and p.stderr != want:
            self.fail(f'{label}: stderr is {p.stderr[:900]!r}, expected {want!r}')

    def arm_dirs(self, name):
        arm = self.sandbox / name
        for part in ('home', 'tmp'):
            (arm / part).mkdir(parents=True)
        self.t.env.update(HOME=str(arm / 'home'), TMPDIR=str(arm / 'tmp'))
        return arm


def s1431(a):
    base = a.base_gate()
    fetch = 'gh: s1219 injected failure (HTTP 502)'
    # (label, plant, the cause lines, the summary, the merge base runs the same plant)
    arms = (
        ('collect exits 7', plan('collect', 'exit', code=7), [], step('collect', 7), True),
        ('manifest exits 7', plan('manifest', 'exit', code=7), [], step('manifest', 7), True),
        ('an unknown row', plan('manifest', 'unknown-row'), [], step('rows', 1), True),
        ('collect ends itself by SIGTERM', plan('collect', 'kill-self', signal=15), [],
         step('collect', 143, ' (128+15, as for SIGTERM)'), True),
        ('collect ends the worker by SIGKILL', plan('collect', 'kill-worker', signal=9), [], ended(9, 'SIGKILL'), True),
        ('text without a last line end, then exit 7',
         plan('collect', 'exit', b'amber lantern with no line end', code=7), [], step('collect', 7), False),
        ('NUL, escape and non-UTF-8 bytes, then Incomplete(deadline)',
         plan('collect', 'incomplete', b'amber\x00lantern\n\x1b[31mharbour\x1b[0m\n\xff\xfe quay\n', message='deadline'),
         ['deadline'], step('collect', 1), False),
        ('a FetchError with an HTTP status', plan('collect', 'fetch', message=fetch), [fetch], step('collect', 1), True),
        ('an exception outside Incomplete', plan('collect', 'value', message='s1219 plain value error'),
         ['s1219 plain value error'], step('collect', 1), True),
    )
    for label, planted, causes, summary, compare in arms:
        causes = [CAUSE + cause for cause in causes]
        a.stderr_is(label, a.run(label, planted), causes + [summary])
        if compare:
            label += ' (merge base)'
            a.stderr_is(label, a.run(label, planted, gate=base), causes + [BARE])
    # The worker ends outside its three steps.
    label = 'the worker exits 5 before its first step'
    gate = a.tree(a.t, 's1219-worker-exit', gate=((WORKER, WORKER + '  exit 5\n'),))
    a.stderr_is(label, a.run(label, None, gate=gate), [f'{BARE}: exit status 5, no failed step known'])
    a.run('no plant: passes with an empty stderr', None, kind='pass')
    # AC4: the S571 arm that failed expects a pass, so its own FAIL text is the run log.
    label = 'timeline-only candidate HTTP 404'
    world = a.epic.world()
    a.epic.mention(world, 4400)
    world['_fault'] = {'key': 'issues/4400', 'status': 404}
    before = len(a.t.failures)
    a.run(label, plan('collect', 'incomplete', (WORDS + '\n').encode(), message='s1219 planted cause'),
          kind='pass', world=world)
    recorded = a.t.failures[before:]
    del a.t.failures[before:]
    if len(recorded) != 1 or not recorded[0].startswith(label + ': expected pass'):
        a.fail(f'{label}: the planted failure did not make the arm fail once: {recorded}')
        return
    for wanted in (step('collect', 1), CAUSE + 's1219 planted cause'):
        if wanted not in recorded[0]:
            a.fail(f'{label}: the recorded FAIL text lacks {wanted!r}: {recorded[0]}')
    if WORDS in recorded[0]:
        a.fail(f'{label}: the recorded FAIL text shows the dropped text: {recorded[0]}')


def s1432(a):
    def digest(tag):
        return hashlib.sha256(('s1219-' + tag).encode()).hexdigest()

    # Built here, so that no scanner finds a token in this file.
    secrets = {'classic token': 'gh' + 'p_' + digest('classic')[:36],
               'fine-grained token': 'github' + '_pat_' + digest('fine')[:22] + '_' + digest('grained')[:59],
               'environment value': 's1219-env-' + digest('env')[:30]}

    def leaked(p, planted):
        return sorted(name for name, value in planted.items() if value in p.stdout + p.stderr)

    control = None
    for number, form in enumerate(("a step's stderr", 'the later lines of an exception'), 1):
        arm = a.arm_dirs(f's1432-{number}')
        home = str(arm / 'home')
        a.t.env['S1219_SECRET'] = secrets['environment value']
        path = home + '/s1219-notes.txt'
        lines = '\n'.join([WORDS] + list(secrets.values()) + [path]) + '\n'
        planted = dict(secrets, **{'path under HOME': path, 'HOME': home, 'plain words': WORDS})
        if number == 1:
            made, causes, summary = plan('collect', 'exit', lines.encode(), code=7), [], step('collect', 7)
            control = (made, planted)
        else:
            made = plan('collect', 'incomplete', message='s1219 harmless first line\n' + lines)
            causes, summary = [CAUSE + 's1219 harmless first line'], step('collect', 1)
        runs = []
        for folder in (None, arm / 'errors'):
            label = f'{form}, ' + ('without the folder' if folder is None else 'with the folder')
            before = files(arm, a.sandbox / 'project')
            p = a.run(label, made, folder=folder)
            a.stderr_is(label, p, causes + [summary])
            if p is None:
                continue
            runs.append((p.returncode, p.stdout, p.stderr))
            if leaked(p, planted):
                a.fail(f'{label}: the report holds planted text: {leaked(p, planted)}')
            new = files(arm, a.sandbox / 'project') - before
            if folder is None and new:
                a.fail(f'{label}: a file was made without the folder: {sorted(map(str, new))}')
        if len(runs) == 2 and runs[0] != runs[1]:
            a.fail(f'{form}: the output differs with the folder: {runs}')
    # Control: the same leak check must fail on a copy that leaks the dropped lines.
    made, planted = control
    label ='control: a copy that also writes the dropped lines with the prefix'
    p = a.run(label, made, gate=a.tree(a.t, 's1219-leak', leak=True))
    missed = sorted(set(planted) - set(leaked(p, planted) if p is not None else ()))
    if missed:
        a.fail(f'{label}: the leak check passed a leaking copy for {missed}')


def s1433(a):
    dropped = b'amber lantern harbour\nraw \x00 \x1b[1m \xff\xfe\r bytes\n\nlast dropped line\n'
    main = plan('collect', 'incomplete', dropped, message='s1219 planted cause')
    arm = a.arm_dirs('s1433')
    project = a.sandbox / 'project'

    def one_file(label, folder):
        names = sorted(os.listdir(folder)) if folder.is_dir() else []
        if len(names) != 1 or not NAME.fullmatch(names[0]):
            a.fail(f'{label}: expected one file named epic-worker-<UTC time>-<process id>.log, got {names}')
        if not names:
            return None, b''
        return names[0], (folder / names[0]).read_bytes()

    # The file: content, modes under umask 0, name, and a UTC time in a zone far from UTC.
    label = 'the private file'
    folder = arm / 'errors'
    a.t.env['TZ'] = 'Etc/GMT-14'
    old = os.umask(0)
    try:
        a.run(label, main, folder=folder)
    finally:
        os.umask(old)
    del a.t.env['TZ']
    real, content = one_file(label, folder)
    if real:
        for what, path, want in (('folder', folder, 0o700), ('file', folder / real, 0o600)):
            mode = stat.S_IMODE(path.stat().st_mode)
            if mode != want:
                a.fail(f'{label}: the {what} has mode {mode:o}, expected {want:o}')
        first, _, body = content.partition(b'\n')
        head = first.decode('utf-8', 'replace')
        if 'step collect, exit status 1' not in head:
            a.fail(f'{label}: the first line lacks the step and status: {head!r}')
        if not re.search(r'(?<![0-9])648(?![0-9])', head):
            a.fail(f'{label}: the first line lacks the PR number 648: {head!r}')
        found = STAMP.search(head)
        stamp = calendar.timegm(datetime.datetime(*map(int, found.groups())).timetuple()) if found else 0
        if abs(time.time() - stamp) > 600:
            a.fail(f'{label}: the first line lacks the current UTC time: {head!r}')
        if body != dropped:
            a.fail(f'{label}: after the first line the file holds {body!r}, expected the dropped bytes {dropped!r}')
    if list((arm / 'tmp').rglob('*')):
        a.fail(f'{label}: left in TMPDIR: {sorted(map(str, (arm / "tmp").rglob("*")))}')

    for label, planted, summary in (
            ('a step that writes nothing', plan('collect', 'exit', code=7), 'step collect, exit status 7'),
            ('a worker ended by a signal, with nothing written', plan('collect', 'kill-worker', signal=9),
             'ended by signal 9 (SIGKILL)')):
        folder = arm / summary.split()[0]
        a.run(label, planted, folder=folder)
        _, content = one_file(label, folder)
        first, _, body = content.partition(b'\n')
        if summary.encode() not in first or body:
            a.fail(f'{label}: expected only a first line with {summary!r}, got {content!r}')

    # Ten files of the name form stay. The older names take the form of the real one.
    label = 'ten files are kept'
    form = (real or 'epic-worker-20261230T000000Z-1.log')[len('epic-worker-'):]
    seeded = [f'epic-worker-{2001 + i}{form[4:]}' for i in range(11)]
    others = ['notes.txt', 'epic-worker-notes.log', 'epic-worker-old.txt', seeded[0] + '.bak']
    folder = arm / 'kept'
    folder.mkdir(mode=0o700)
    for year, name in [(2001 + i, n) for i, n in enumerate(seeded)] + [(2000, n) for n in others]:
        (folder / name).write_text('keep ' + name + '\n')
        when = calendar.timegm((year, 1, 1, 0, 0, 0, 0, 0, 0))
        os.utime(folder / name, (when, when))
    a.run(label, main, folder=folder)
    left = set(os.listdir(folder))
    new = sorted(left - set(seeded) - set(others))
    if len(new) != 1 or not NAME.fullmatch(new[0]):
        a.fail(f'{label}: expected one new file of the name form, got {new}')
    if left & set(seeded) != set(seeded[2:]):
        a.fail(f'{label}: of the 11 older files expected the newest 9 to stay, got {sorted(left & set(seeded))}')
    for name in others:
        if name not in left or (folder / name).read_text() != 'keep ' + name + '\n':
            a.fail(f'{label}: a file of another name was removed or changed: {name}')

    label = 'a passing run'
    folder = arm / 'passing'
    a.run(label, None, folder=folder, kind='pass')
    if folder.exists():
        a.fail(f'{label}: the folder was made')

    # No write, and the same output as without the folder.
    (arm / 'repo/.git').mkdir(parents=True)
    (arm / 'repo/errors').mkdir()
    (arm / 'link').symlink_to(arm / 'repo/errors')
    (arm / 'a-file').write_text('a file\n')
    locked = arm / 'locked'
    locked.mkdir(mode=0o500)
    refused = [('a relative path', 'rel-errors'), ('an empty value', ''),
               ('a missing folder in a repository', arm / 'repo/missing'),
               ('a folder in a repository', arm / 'repo/errors'), ('a link into a repository', arm / 'link'),
               ('a path that is a file', arm / 'a-file')]
    if os.access(locked, os.W_OK):
        print('S1433: this user can write any folder, so the unwritable-folder arm did not run')
    else:
        refused.append(('a folder that cannot be written', locked))
    plain = a.run('no folder', main)
    before = files(arm, project)
    for label, value in refused:
        p = a.run(label, main, folder=value)
        if p is not None and plain is not None and \
                (p.returncode, p.stdout, p.stderr) != (plain.returncode, plain.stdout, plain.stderr):
            a.fail(f'{label}: the output differs from the run without the folder: exit={p.returncode} '
                   f'stdout={p.stdout!r} stderr={p.stderr[:600]!r}')
        new = files(arm, project) - before
        if new:
            a.fail(f'{label}: a file was written: {sorted(map(str, new))}')
            before |= new
    if (arm / 'a-file').read_text() != 'a file\n':
        a.fail('a path that is a file: the file was changed')
    locked.chmod(0o700)

    # Through Check.run, with the folder that the case itself inherited.
    inherited = arm / 'inherited'
    saved = os.environ.get(FOLDER)
    os.environ[FOLDER] = str(inherited)
    try:
        other = a.epic.Check(a.root, a.sandbox)
        a.plant_file.write_text(json.dumps(main))
        other.env['S1219_PLANT'] = str(a.plant_file)
        label = 'inherited folder, an arm that expects unchecked'
        other.run(a.epic.world(), 'unchecked', label=label, gate=a.gate, exact=INCOMPLETE)
        if inherited.is_dir() and any(inherited.iterdir()):
            a.fail(f'{label}: the planted failure filled the inherited folder')
        label = 'inherited folder, an arm that expects a pass and fails'
        before = len(other.failures)
        other.run(a.epic.world(), 'pass', label=label, gate=a.gate)
        recorded = other.failures[before:]
        del other.failures[before:]
        if len(recorded) != 1:
            a.fail(f'{label}: the planted failure did not make the arm fail once: {recorded}')
        if len(list(inherited.glob('epic-worker-*.log'))) != 1:
            a.fail(f'{label}: the inherited folder does not hold the one file of this failure')
    finally:
        if saved is None:
            del os.environ[FOLDER]
        else:
            os.environ[FOLDER] = saved
    a.t.failures += other.failures
    a.t.arms += other.arms


def main():
    scenario, root, sandbox = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
    spec = importlib.util.spec_from_file_location('epic_651', root / 'test/fixtures/epic-651.py')
    epic = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(epic)
    arms = Arms(epic, root, sandbox)
    {'1431': s1431, '1432': s1432, '1433': s1433}[scenario](arms)
    for failure in arms.t.failures:
        print(f'FAIL S{scenario}: {failure}')
    print(f'S{scenario}: {arms.t.arms} CLI arms; ' + ('RED' if arms.t.failures else 'GREEN'))
    sys.exit(bool(arms.t.failures))


if __name__ == '__main__':
    main()
