#!/usr/bin/env bash
# S849 — exact A78 contract allowances, count-one and mutation controls
# Covers: F60
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I "$TEST_REPO_ROOT/test/fixtures/backlog-698-exact.py" || fail 'S849 — A78 exact allowance failed'
python3 -I - "$TEST_REPO_ROOT" <<'PY' || fail 'S849 — non-table-base Git resolution control failed'
import json
from pathlib import Path
import runpy
import subprocess
import sys
from unittest.mock import patch

root = Path(sys.argv[1])
base = json.loads((root / 'test/fixtures/wip-706-substitutions.json').read_text())['base']
seen = []
real_run = subprocess.run


def guard(command):
    if command[:3] == ['git', 'merge-base', '--is-ancestor']:
        commit = command[3]
    elif command[:2] == ['git', 'show']:
        commit = command[2].split(':', 1)[0]
    else:
        raise AssertionError('S849: unexpected Git resolution')
    assert commit == base, 'S849: non-table-base Git resolution'
    seen.append(command[1])


def guarded_run(command, *args, **kwargs):
    guard(command)
    return real_run(command, *args, **kwargs)


with patch.object(subprocess, 'run', guarded_run):
    try:
        runpy.run_path(str(root / 'test/fixtures/backlog-698-exact.py'))
    except AssertionError as error:
        # This control is about which commits Git resolves, and both calls are made before the fixture compares the
        # candidate. The candidate comparison is the line-6 run's business: it is red until the allowance text is
        # written, and a red here for that reason would hide whether the guard held. Any other failure stays a failure.
        assert str(error).startswith('S849: candidate differs from the '), 'S849: the guarded run failed for another reason: ' + str(error)
assert seen == ['merge-base', 'show'], 'S849: table-base resolution calls changed'
try:
    guard(['git', 'show', '7e82af9dccb80f3720b72ca012b0bd29c17e7749:skills/role-contracts/SKILL.md'])
except AssertionError as error:
    assert str(error) == 'S849: non-table-base Git resolution'
else:
    raise AssertionError('S849: release-only commit escaped the resolution guard')
print('S849: only the table base resolves; release-only commit killed')
PY
test_done
