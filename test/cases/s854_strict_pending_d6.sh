#!/usr/bin/env bash
# S854 — strict D6 check refuses a covered pending marker whatever the environment holds; commit time still accepts it. Covers: F13, F32, F38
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
# (a) an inherited value must not relax the D6 command.
out="$(TRACEABILITY_ALLOW_PENDING=1 env -u CI "$repo/check" --no-tests "$repo" 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S854/(a) — D6 command accepted a pending marker under an inherited TRACEABILITY_ALLOW_PENDING=1'
assert_contains 'S854/(a) — marker issue' '#695' "$out"
assert_contains 'S854/(a) — marker ID' 'F13' "$out"
# (b) commit time still works.
out="$(env -u CI "$repo/check-commit" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S854/(b) — check-commit rejected a valid pending marker outside CI: $out"
assert_contains 'S854/(b-warn) — warning ID' 'F13' "$out"
assert_contains 'S854/(b-warn) — warning issue' '#695' "$out"
# (c) CI stays strict, even for check-commit.
out="$(CI=true "$repo/check-commit" 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S854/(c) — check-commit accepted a pending marker with CI set'
assert_contains 'S854/(c) — marker issue' '#695' "$out"
assert_contains 'S854/(c) — marker ID' 'F13' "$out"
# (e) the argument is valid only directly after --no-tests: alone it is a missing directory, not a pending run.
out="$(env -u CI "$repo/check" --allow-pending 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S854/(e) — check --allow-pending (without --no-tests) exited 0'
assert_contains 'S854/(e) — not a pending run' 'directory does not exist' "$out"
python3 - "$repo/PRD.md" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text(); marker='**Covered by:** pending (#695)\n'; assert s.count(marker)==1; p.write_text(s.replace(marker,'',1))
PY
out="$(env -u CI -u TRACEABILITY_ALLOW_PENDING "$repo/check" --no-tests "$repo" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S854 — strict check stayed red after marker removal: $out"
test_done
