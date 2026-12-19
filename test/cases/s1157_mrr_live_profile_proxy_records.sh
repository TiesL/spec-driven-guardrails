#!/usr/bin/env bash
# S1157 — a live session runs under the real Seatbelt profile and proxy: only literal execs, metadata only on its literal ancestors, network only to its own proxy, which refuses other hosts; its gh and git are fakes whose closed records reach the runner through that proxy; a runtime layout with gh or git among its files fails closed (#1063 AC3, AC4, AC7 live half; A107 addendum 5 amendment 11 B3, B4, B7)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run loaded as a module in a child without
# network beyond loopback; launch_session through Run.adapter with stand-in
# runtimes that run a fixed list of checks inside the session and report
# each as a stream event, and preflight through main; as
# test/fixtures/merge-risk-run-1035/seam.md section 8 proposes; driven by
# test/fixtures/merge-risk-run-1035/live_1063.py s1157.
# macOS with /usr/bin/sandbox-exec only; elsewhere a note and a pass. The
# profile-text controls of note 6 run on every host.
# Host gate (S1161; note 7, Decision 137): every live arm below is gated, note
# 6's check of the actual import against the reviewed bytes included. The
# harness prints `import sha256=<digest>`; the arms run only where that digest is
# reviewed. On a GitHub-hosted runner with another digest the hosted refusal arm
# runs instead and logs the digest and the bytes; on any other host with another
# digest the case fails.
# Red on de2023f: Run.adapter refuses live-adapter-unbuilt in a live run
# directory, so no session runs under a profile.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1157)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1157 — the live harness exited $status without naming a problem"
test_done
