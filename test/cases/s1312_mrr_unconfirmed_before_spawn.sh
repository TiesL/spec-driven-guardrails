#!/usr/bin/env bash
# S1312 — a child is unconfirmed from before it exists, so a second interrupt cannot turn that into "ended"
# (#1148 AC10; A136 D10)
# Covers: F74
#
# Seam: `Runner.run` of test/behavior/eval-run-adapters.py and `launch_session`
# of test/behavior/merge-risk-run, with faults injected in this process and a
# Python child as the stand-in runtime, driven by
# test/fixtures/merge-risk-run-1035/safety_1148.py s1312.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1312)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1312 — the fixture exited $status without naming a problem"
test_done
