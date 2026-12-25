#!/usr/bin/env bash
# S1077 — no pre-commit message names CHANGES.md (#979 AC3; the check-convention paragraph pin of AC6 was cut by #1022, A134 D6)
# Covers: F17
#
# Seam: the text of hooks/pre-commit, read as a file. The behaviour of the messages is S144's;
# the bytes of the hook are S725's and S593's. This case holds the one AC those do not name:
# AC3 (no message of any state of the hook, printed or not in a given run, names CHANGES.md,
# a file only the guardrails checkout has). The pin of the check-convention paragraph (AC6,
# the one parenthesis of the skill) is not here: it checked words only, and #1022 removed it
# by decision Q9.
# Controls: a hook free of CHANGES.md reports nothing, and a hook that names CHANGES.md in any
# of its three messages is reported. A mutation that applies to nothing fails the case.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])

def hook_problems(text):
    return ['AC3/CHANGES.md: hooks/pre-commit names CHANGES.md'] if 'CHANGES.md' in text else []

hook = (root / 'hooks/pre-commit').read_text()
errors = ['S1077/' + p for p in hook_problems(hook)]

# Controls, on text built here (never on the work tree).
clean = hook if 'CHANGES.md' not in hook else hook.replace('CHANGES.md ', '')
assert not hook_problems(clean), 'S1077/control: clean hook reported'
for label, marker in (('check-only line', 'no check-commit declared'),
                      ('budget warning', 'budget and was stopped'),
                      ('check-commit block', 'check-commit failed')):
    lines = clean.split('\n')
    idx = next((i for i, l in enumerate(lines) if marker in l), None)
    if idx is None:
        errors.append('S1077/control: no hook line holds "' + marker + '"')
        continue
    lines[idx] = lines[idx].replace(marker, marker + ' (see CHANGES.md)', 1)
    mutant = '\n'.join(lines)
    if not hook_problems(mutant):
        errors.append('S1077/control: hook mutant survived: ' + label)
    else:
        print('KILLED: S1077/hook/' + label)
for e in errors:
    print('FAIL: ' + e)
sys.exit(bool(errors))
PY
[ "$?" -eq 0 ] || fail "S1077 — a pre-commit message names CHANGES.md (#979 AC3)"
test_done
