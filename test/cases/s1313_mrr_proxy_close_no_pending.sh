#!/usr/bin/env bash
# S1313 — the egress proxy's `close()` does not wait on a connection that is gone, and its join is bounded
# (#1148 AC11, AC12; A136 D11)
# Covers: F74
#
# Seam: `EgressProxy` of test/behavior/eval-run-containment.py on the loopback
# interface, with that module's `select` replaced for the accept thread, driven
# by test/fixtures/merge-risk-run-1035/safety_1148.py s1313.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1313)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1313 — the fixture exited $status without naming a problem"
test_done
