#!/usr/bin/env bash
# S854 — strict D6 check refuses a covered pending marker. Covers: F13, F32, F38
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
repo="$(sandbox_copy_repo)"
python3 - "$repo/PRD.md" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text(); heading='### F13 — Traceability, redesigned around reality\n'; assert s.count(heading)==1
p.write_text(s.replace(heading,heading+'**Covered by:** pending (#695)\n',1))
PY
out="$(env -u CI -u TRACEABILITY_ALLOW_PENDING "$repo/check" --no-tests "$repo" 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S854 — strict check accepted a pending marker'
assert_contains 'S854 — marker issue' '#695' "$out"
assert_contains 'S854 — marker ID' 'F13' "$out"
python3 - "$repo/PRD.md" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text(); marker='**Covered by:** pending (#695)\n'; assert s.count(marker)==1; p.write_text(s.replace(marker,'',1))
PY
out="$(env -u CI -u TRACEABILITY_ALLOW_PENDING "$repo/check" --no-tests "$repo" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S854 — strict check stayed red after marker removal: $out"
test_done
