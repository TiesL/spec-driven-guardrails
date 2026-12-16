#!/usr/bin/env bash
# S1151 — the Runner ends a session's whole process tree at a natural end, a deadline and a stop, waits for the child and not for its pipes, and every session-launching operation leads its own process group (#1096 AC1; A107 addendum 5 amendment 11 B5, note 1 C2, C5, note 2 D1, D2)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (fetch, preflight, author, plan, run,
# seal, push, grade) with the offline Adapter, its observation records
# (`pgid`), the offline session's descendant records (`descendant`,
# `ignore_term`) and a git and a scan stub on the lab's PATH; and the Runner's
# Interface in-process (runner_tree_1096.py, with `on_start` and
# `ADP._snapshot` as the note 2 D1 seams), as
# test/fixtures/merge-risk-run-1035/seam.md sections 2, 3 and 7.1 propose;
# driven by test/fixtures/merge-risk-run-1035/matrix.py s1151.
# Every process an arm starts is bounded by its own limit and ended only by a
# pid or a process group the test started (MG9).
# Red on 3e9098d: the Runner waits for its child's pipes (communicate), so a
# descendant that holds them turns a natural end into a deadline and outlives
# its session; preflight, author and grade print no process-group line.
# Red on ee51207 (65f9db0's runner), note 2 D1: (t6)-(t9) — two ends of one
# Runner run at once and count one orphan twice, and an end with closed pipes
# leaves the strays it found instead of waiting for the other exited session.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1151)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1151 — the matrix exited $status without naming a problem"
test_done
