#!/usr/bin/env bash
# S855 — QA scope sentence. Covers: F13, F32
# #1028 (A141 D7, A142 D7): the chain arms (the #695 pair file in the loader, its pair and its fold into the
# historical allowance) are gone with that pair file, which the first restart dropped. What stays is the wording block:
# the QA write-scope sentence occurs once in the role contract and its `qa-scope` oracle pin (S465) still matches.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import runpy,sys
r=Path(sys.argv[1]); role=(r/'skills/role-contracts/SKILL.md').read_text()
needle='In that commit QA also deletes the `**Covered by:** pending (#<issue>)` line under each `PRD.md` heading its scenarios now cover, and nothing else in `PRD.md`.'
assert role.count(needle)==1, 'S855: QA scope sentence absent or duplicated'
pins=runpy.run_path(str(r/'test/fixtures/oracle-contract-pins.py'))
assert not pins['check'](465), 'S855: QA scope pin failed'
PY
[ "$?" -eq 0 ] || fail 'S855 — contract wording check failed'
test_done
