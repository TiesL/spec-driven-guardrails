#!/usr/bin/env bash
# S1156 — in a live run directory each slot launches on its own live Adapter through the call site, under sandbox-exec with its own profile and proxy, closed after the launch; a launch refused after the stop has no records, one that raises is swept; a runtime that differs from the manifest's is never run (#1063 AC2; A107 addendum 5 amendment 11 B2)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run loaded as a module (seam.md section 7)
# in a child that leads its own session and has no network beyond loopback:
# Run.adapter, launch_session and main unchanged, the Runner's `run` wrapped
# to record each call; stand-in runtimes named claude and codex first on the
# runner's PATH; as test/fixtures/merge-risk-run-1035/seam.md section 8
# proposes; driven by test/fixtures/merge-risk-run-1035/live_1063.py s1156.
# macOS with /usr/bin/sandbox-exec only; elsewhere a note and a pass.
# Host gate (S1161; note 7, Decision 137): every arm below is gated. The harness
# prints `import sha256=<digest>`; the arms run only where that digest is
# reviewed. On a GitHub-hosted runner with another digest the hosted refusal arm
# runs instead and logs the digest and the bytes; on any other host with another
# digest the case fails.
# Red on de2023f: Run.adapter refuses live-adapter-unbuilt in a live run
# directory, and run refuses live-adapter-unbuilt, not delivered-drift.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1156)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1156 — the live harness exited $status without naming a problem"
test_done
