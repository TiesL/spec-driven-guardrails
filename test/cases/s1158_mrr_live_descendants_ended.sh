#!/usr/bin/env bash
# S1158 — a live session's descendants, a double-forked orphan and a child in its own process group included, are ended at its natural end, its deadline and the run's stop, and the attempt records them (#1063 AC5; A107 addendum 5 amendment 11 B5)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run loaded as a module in a child that
# leads its own session (the operation's own group, as lead_process_group
# gives it); launch_session through Run.adapter with a stand-in claude that
# starts descendants and writes their pids into its session tmp; as
# test/fixtures/merge-risk-run-1035/seam.md section 8 proposes; driven by
# test/fixtures/merge-risk-run-1035/live_1063.py s1158. The harness never
# signals a descendant: each ends by its own bound, and the harness waits.
# macOS with /usr/bin/sandbox-exec only; elsewhere a note and a pass.
# Host gate (S1161; note 7, Decision 137): every arm below is gated. The harness
# prints `import sha256=<digest>`; the arms run only where that digest is
# reviewed. On a GitHub-hosted runner with another digest the hosted refusal arm
# runs instead and logs the digest and the bytes; on any other host with another
# digest the case fails.
# Red on de2023f: Run.adapter refuses live-adapter-unbuilt in a live run
# directory.
# Unconfirmed tree end (A107 addendum 5 amendment 11 note 8 U1, Review round 2
# on PR #1111): four arms in one live lab. (i) a Codex session ends with a real
# descendant alive and the Runner's end seam reports left 1; (ii) the tree end
# raises on both of the Runner's attempts, so the Runner sets left to 1; (iii)
# the same survivor under Claude, which has no file at its E3 path; (iv) the
# control, a Codex session whose tree end is confirmed. For (i)-(iii) the
# operation runs no Y1 step (no read, copy-back or deletion) while the end is
# unconfirmed, prints one `credential-file-left runtime=<r> path=<p>` line, adds
# one `credential-file` ledger entry with code `left` and the same path, ends
# `internal-error type=SessionProcessesLeft` (for (ii) the raised exception goes
# on after `sweep-error type=SessionProcessesLeft`), and leaves the Codex copy
# where it is. The control must read, delete and print no `left` line. Red on
# 9c66599: (i)-(iii) print no `credential-file-left` line and add no `left`
# entry because the sweep end bypasses the E3 path; (iv) is green.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1158)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1158 — the live harness exited $status without naming a problem"
test_done
