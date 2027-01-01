#!/usr/bin/env python3
"""Scenario driver for S1426 (#1214; A171 addendum 1): no temporary file of the epic traversal outlives the gate run.

Usage: python3 tmp-leftover-1214.py <repo root> <sandbox>

Seam: Check.copied_tree of test/fixtures/epic-651.py. The copied helper gets a hook on tempfile._mkstemp_inner: in the
process that S1426_END selects, after the real function has created the named file, the hook appends its path to the
arm's record and ends its own process, so the unlink never runs. No race, load or repetition. Each arm is one gate run
with a TMPDIR of its own, which this driver lists after the gate has returned; nothing is removed from it first.
"""
import importlib.util
import os
import shutil
import sys
from pathlib import Path

sys.dont_write_bytecode = True

IMPORT = 'from urllib.parse import quote\n'
HOOK = '''
_S1426_CREATE = tempfile._mkstemp_inner


def _s1426_create(*args):
    created = _S1426_CREATE(*args)
    end = os.environ.get('S1426_END', '')
    pooled = threading.current_thread() is not threading.main_thread()
    if ((end in ('exit', 'kill') and sys.argv[1] == 'collect' and pooled)
            or (end == 'supervisor' and sys.argv[1] == 'supervise')):
        with open(os.environ['S1426_RECORD'], 'a') as record:
            record.write(created[1] + '\\n')
        if end == 'exit':
            os._exit(1)
        os.kill(os.getpid(), signal.SIGKILL)
    return created


tempfile._mkstemp_inner = _s1426_create
tempfile._O_TMPFILE_WORKS = False  # Linux takes the named path too
'''
# A child of the collector that leaves a file: only on an endpoint that the traversal alone reads.
GH_LEAVES_A_FILE = '''#!/usr/bin/env bash
case "$2" in
  */issues/608/timeline*)
    left="$TMPDIR/s1426-gh-left.$$"
    : > "$left"
    printf '%s\\n' "$left" >> "$S1426_RECORD" ;;
esac
exec "$S1426_GH" "$@"
'''
# (what ends or leaves the file, S1426_END, the gh wrapper is on PATH, the gate's result)
ARMS = (
    ('a collector pool thread calls os._exit(1)', 'exit', False, 'unchecked'),
    ('a collector pool thread sends SIGKILL to its own process', 'kill', False, 'unchecked'),
    ('the supervisor sends SIGKILL to itself', 'supervisor', False, 'unchecked'),
    ('a gh child leaves a file in TMPDIR', '', True, 'pass'),
)


def main():
    root, sandbox = Path(sys.argv[1]), Path(sys.argv[2])
    spec = importlib.util.spec_from_file_location('epic_651', root / 'test/fixtures/epic-651.py')
    epic = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(epic)
    t = epic.Check(root, sandbox)
    # A 60 s read limit, as in S571: no arm may end on a timeout instead of the injected end.
    gate = t.copied_tree('s1426', helper=((epic.READ_PIN, 'READ_SECONDS = 60\n'), (IMPORT, IMPORT + HOOK)))
    wrapper = sandbox / 's1426-bin'
    wrapper.mkdir()
    (wrapper / 'gh').write_text(GH_LEAVES_A_FILE)
    (wrapper / 'gh').chmod(0o755)
    path = t.env['PATH']
    t.env['S1426_GH'] = shutil.which('gh', path=path)
    for number, (what, end, wrapped, kind) in enumerate(ARMS, 1):
        label = f'arm {number} ({what})'
        tmp = sandbox / f's1426-tmp-{number}'
        tmp.mkdir()
        record = sandbox / f's1426-record-{number}'
        t.env.update(TMPDIR=str(tmp), S1426_END=end, S1426_RECORD=str(record),
                     PATH=str(wrapper) + os.pathsep + path if wrapped else path)
        t.run(epic.world(), kind, label=label, gate=gate, banned=epic.TIMEOUT_CAUSES)
        recorded = record.read_text().splitlines() if record.exists() else []
        if not recorded:
            t.failures.append(f'{label}: injection not reached: no file was recorded')
        kept = sorted(Path(p).name for p in recorded if os.path.lexists(p))
        if kept:
            t.failures.append(f'{label}: recorded file still exists after the gate returned: {kept}')
        left = sorted(str(p.relative_to(tmp)) for p in tmp.rglob('*'))
        if left:
            t.failures.append(f'{label}: left in TMPDIR after the gate returned: {left}')
    for failure in t.failures:
        print(f'FAIL S1426: {failure}')
    print(f'S1426: {t.arms} CLI arms; ' + ('RED' if t.failures else 'GREEN'))
    sys.exit(bool(t.failures))


if __name__ == '__main__':
    main()
