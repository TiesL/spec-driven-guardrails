#!/usr/bin/env bash
# S1197 — An end of one Runner waits only for a child that had exited at the process table it decides from: a child launched after that table is never waited for, whether it still runs or has exited, and a child that had exited at it, listed as a zombie or reaped and so not listed, is still waited for (#1109 AC1, AC2, AC3, AC5, AC6; A117 D2, D5; A107 addendum 5 amendment 11 note 2 D1 rule 3, note 3 E3)
# Covers: F74
#
# Seam: the Runner's Interface in-process (runner_tree_1096.py s1197), as
# test/fixtures/merge-risk-run-1035/seam.md section 7.1.5 proposes, driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1197: two sessions of one
# Runner, each `Runner.run` in a thread of its own, `on_start` holding a
# session, and `ADP._snapshot` wrapped so that, on session A's first read of
# the process table, the wrapper (in A's own thread) starts session B, lets
# B's child exit, or both, before or after the real read. No sleep places the
# race; each wait is a bound on an event. Every process an arm starts is
# bounded by its own limit and ended only by a pid or a process group the test
# started (MG9).
# Red on 9cd382b (A117 D1, H1c): (l1) and (l2) — A's end reads "not listed" as
# "exited" for a session launched after its table read and waits for it, so
# `Runner.run` of A returns about DRAIN_SECONDS (10 s) after its end began, not
# within 5 s. (l3) and (l4) are preservation arms, green there: (l3) fails a
# fix that reads every unlisted child as not exited, (l4) a fix that reads the
# Runner's children only before the table read.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1197)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1197 — the matrix exited $status without naming a problem"
test_done
