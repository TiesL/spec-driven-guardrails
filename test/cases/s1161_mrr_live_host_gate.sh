#!/usr/bin/env bash
# S1161 — the live arms of S1156-S1160 run only where the system profile import is reviewed: the harness reads Apple's dyld-support.sb itself and prints its digest on every such host; on a GitHub-hosted runner (both variables, exactly) with an unreviewed import the hosted refusal arm replaces the live arms and the case logs the digest and the bytes; on any other host with an unreviewed import the case fails; the runner's refusal and the harness's list must agree (#1063; A107 addendum 5 amendment 11 note 7, Decision 137)
# Covers: F74
#
# Seam: test/fixtures/merge-risk-run-1035/live_1063.py s1161: `host_gate`, the one
# function every gated case calls, and `import_refusal_arm`, the hosted refusal
# arm; the controls run live_1063.py itself as a child with GITHUB_ACTIONS and
# RUNNER_ENVIRONMENT set on that child alone (as s229_platform_identity_in_suite.sh
# sets its platform variables), so the real classification answers; where a
# control needs an unreviewed digest, the changed_profile_import patch gives the
# harness's read and the runner's read the same changed bytes (Apple's file plus a
# comment line); the runner's refusal is forced or removed in the control's child.
# macOS with /usr/bin/sandbox-exec only; elsewhere a note and a pass. This case is
# itself gated: on a reviewed host it runs the controls, on a GitHub-hosted runner
# with an unreviewed import it runs the hosted refusal arm, elsewhere it fails.
#
# Controls (a) and (b) guard against a permissive gate. At 4f61ccd (no gate) the
# forced refusal (a) and the changed bytes (b) already fail the case, so their
# outcome lines are green there by design (note 7 T4); their message lines, which
# name the skew, the digest and the host class, need the gate. Control (c) is red
# at 4f61ccd: no refusal arm exists, so no case passes through one.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1161)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1161 — the live harness exited $status without naming a problem"
test_done
