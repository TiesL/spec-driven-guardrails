#!/usr/bin/env bash
# S870 — A82's exact OR41 replacement and independent deletion controls.
# Covers: F79
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
expected = "- OR41 Naming, numbering: existing convention, next free number on target line (grep); never rename ID a project answered. Parallel IDs: at first dispatch assigning a kind, size per-kind range from brief; next free across open `origin/*` and other open items' Pipeline-log ranges. Log `S820-S827 #813` (other item's log too if its orchestrator is active), re-read ledgers once. On overlap higher issue moves before dispatch. Brief carries range; roles never claim/coordinate IDs. Shortfall: extend range by same log/re-read/overlap step before further IDs. Duplicate detection/renumbering backstop. Log: decision-by-rule record."
lines = (root / 'skills/role-contracts/ORCHESTRATOR.md').read_text().splitlines()
actual = [line for line in lines if line.startswith('- OR41 ')]
assert len(actual) == 1, 'S870: OR41 item must occur once'
def accepts(value):
    return value == expected
clauses = {
    'kind and sizing': 'at first dispatch assigning a kind, size per-kind range from brief;',
    'open branches': 'next free across open `origin/*`',
    'other ledgers': "and other open items' Pipeline-log ranges.",
    'numeric ledger': 'Log `S820-S827 #813`',
    'second active line': "(other item's log too if its orchestrator is active)",
    're-read': 're-read ledgers once.',
    'higher issue moves': 'On overlap higher issue moves before dispatch.',
    'brief': 'Brief carries range;',
    'no role claim': 'roles never claim/coordinate IDs.',
    'shortfall': 'Shortfall: extend range by same log/re-read/overlap step before further IDs.',
    'backstop': 'Duplicate detection/renumbering backstop.',
}
for name, clause in clauses.items():
    assert expected.count(clause) == 1, 'S870 fixture clause not unique: ' + name
    mutant = expected.replace(clause, '', 1)
    assert not accepts(mutant), 'S870 deletion survived: ' + name
    print('KILLED: S870/' + name)
assert accepts(actual[0]), 'S870: OR41 differs from A82 exact replacement'
print('PASS: S870 A82 OR41 text and deletion mutants')
PY
