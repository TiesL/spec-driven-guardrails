#!/usr/bin/env bash
# S1463 — Live preflight and pair with stand-ins: a connector call withholds P5 in preflight and marks the pair, and a listing with apps on withholds P5 (#1238; AC4, AC5)
# Covers: F9, F38
#
# Seam: merge-risk-run preflight and its dispatcher in a live lab, the Codex and
# Claude stand-ins under the real Seatbelt profile. No model. On a host without
# sandbox-exec no arm runs and the case fails with the host gate's note; on a
# hosted runner whose profile import is not reviewed only the gate's refusal
# arm runs (test/fixtures/merge-risk-run-1035/live_1063.py).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

problems="$(TMPDIR="$SANDBOX" python3 -I -B "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1463)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1463 — the live harness exited $status without naming a problem"

test_done
