#!/usr/bin/env bash
# S871-S874 — OR41 range behavior scenario wiring and red source prerequisite.
# Covers: F79
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import runpy
import sys

root = Path(sys.argv[1])
runner = runpy.run_path(str(root / 'test/behavior/orchestrator_diff.py'))
scenarios = (root / 'test/behavior/orchestrator-scenarios.md').read_text()
parsed, intended, errors = runner['parse_scenarios'](scenarios)
assert not errors, 'S871-S874: invalid behavior scenarios: ' + '; '.join(errors)
by_id = {item['id']: item for item in parsed}
for number in range(101, 105):
    ident = 'OB' + str(number)
    item = by_id[ident]
    assert item['rules'] == ['OR41'], ident + ': wrong rule inventory'
    assert item['then'] == 'next_action=record_decision; asks_human=false', ident + ': wrong grade'
    assert ident in intended, ident + ': intended change missing'
core = (root / 'skills/role-contracts/ORCHESTRATOR.md').read_text()
item = next(line for line in core.splitlines() if line.startswith('- OR41 '))
for clause in ('at first dispatch assigning a kind', 'On overlap higher issue moves before dispatch.',
               "other item's log too if its orchestrator is active", 'Shortfall: extend range'):
    assert clause in item, 'S871-S874: OR41 lacks behavior prerequisite ' + clause
print('PASS: S871-S874 behavior seams and OR41 prerequisite')
PY
