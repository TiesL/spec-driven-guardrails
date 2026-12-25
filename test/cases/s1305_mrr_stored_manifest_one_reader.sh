#!/usr/bin/env bash
# S1305 — every later operation uses the planned manifest bytes or refuses (#1148 AC2; A136 D1)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md, with
# the offline Adapter and the run directory's stored manifest changed on disk,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1305. The live
# calls get a PATH with no `claude` and no `codex` on it.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1305)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1305 — the fixture exited $status without naming a problem"
test_done
