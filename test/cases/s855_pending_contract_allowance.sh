#!/usr/bin/env bash
# S855 — QA scope and exact #695 freeze allowance. Covers: F13, F32
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import json,runpy,sys
r=Path(sys.argv[1]); role=(r/'skills/role-contracts/SKILL.md').read_text()
needle='In that commit QA also deletes the `**Covered by:** pending (#<issue>)` line under each `PRD.md` heading its scenarios now cover, and nothing else in `PRD.md`.'
assert role.count(needle)==1, 'S855: QA scope sentence absent or duplicated'
pins=runpy.run_path(str(r/'test/fixtures/oracle-contract-pins.py'))
assert not pins['check'](465), 'S855: QA scope pin failed'
loader=(r/'test/fixtures/wip-706-substitutions.py').read_text()
assert 'AMENDMENTS_695' in loader, 'S855: #695 not loaded into exact allowance chain'
table=json.loads((r/'test/fixtures/backlog-695-substitutions.json').read_text())
pairs=table['changes']['skills/role-contracts/SKILL.md']
assert len(pairs)==1 and needle in pairs[0][1] and needle not in pairs[0][0], 'S855: #695 pair not exact'
assert role.count(pairs[0][1])==1, 'S855: #695 replacement does not occur once'
table_pairs=runpy.run_path(str(r/'test/fixtures/wip-706-substitutions.py'))['TABLE']['skills/role-contracts/SKILL.md']
assert sum(needle in new for old,new in table_pairs)==1, 'S855: #695 pair did not fold once into the historical allowance'
PY
[ "$?" -eq 0 ] || fail 'S855 — contract/freeze allowance failed'
test_done
