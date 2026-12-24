#!/usr/bin/env bash
# S1151 — the Runner ends a session's whole process tree at a natural end, a deadline and a stop, waits for the child and not for its pipes, every session-launching operation leads a process group it created and never ends a process of its caller, and a failed exit sweep is reported without replacing the operation's outcome (#1096 AC1; #1098 AC1, AC2, AC4; A107 addendum 5 amendment 11 B5, note 1 C2, C5, note 2 D1, D2, note 3 E1, E2, E4)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (fetch, preflight, author, plan, run,
# seal, push, grade) with the offline Adapter, its observation records
# (`pgid`), the offline session's descendant records (`descendant`,
# `ignore_term`), a git and a scan stub on the lab's PATH, (g)'s
# job-control launcher with its owned-only cleanup, (g1)'s recorders and
# stalled operation, (g2)'s wrapper of os.fork, os.killpg, os.kill,
# signal.sigwait and CORE.emit, and (g3)'s launcher reader mode and wrapper
# of os.fork, os.read, os.write, os.setpgid, os.kill and os.killpg; and the
# Runner's Interface in-process
# (runner_tree_1096.py, with `on_start` and `ADP._snapshot` as the note 2 D1
# seams, and `R.HANDLERS` with `R.main` as note 3 E2's), as
# test/fixtures/merge-risk-run-1035/seam.md sections 2, 3, 7.1, 7.1.3 and
# 7.1.4 propose; driven by test/fixtures/merge-risk-run-1035/matrix.py s1151.
# Every process an arm starts is bounded by its own limit and ended only by a
# pid or a process group the test started (MG9).
# Red on 3e9098d: the Runner waits for its child's pipes (communicate), so a
# descendant that holds them turns a natural end into a deadline and outlives
# its session; preflight, author and grade print no process-group line.
# Red on ee51207 (65f9db0's runner), note 2 D1: (t6)-(t9) — two ends of one
# Runner run at once and count one orphan twice, and an end with closed pipes
# leaves the strays it found instead of waiting for the other exited session.
# Red on 6af1cc7's runner, note 3 (#1098): (g) — a runner started as a group
# leader keeps that group and ends its caller's reader as a stray; (t10) — a
# failed process-table read in the exit sweep becomes `internal-error
# type=OSError`; (t11) — a stray left alive by the exit sweep is not reported.
# Red on c7e1f6e's runner (Review round 1 on PR #1099): (g2) — one terminal
# SIGINT between the fork and its group assignment reaches the operation
# twice, so the second escapes its stop handling. (g1) checks the test's own
# cleanup and is green by design.
# Red on 96f8fe5's runner (Review round 2 on PR #1099, note 4 F1): (g3)
# before-fork and relay — a start-up SIGINT pending in the relay alone is
# forwarded only after the fork has unblocked and run, so `preflight` ends
# `refused reason=not-fetched` with status 2; (g3) gone — a fork whose
# hand-over channel closed without done still runs the operation. (g3) group
# and fork are green there; (g1) (2)'s record half (note 4 F2) checks the
# test's own teardown and is green by design.
# Red on 9c3642b's offline session (#1123, A125 D4-D6): (t12) — `descendant.hold_file`
# is not honored, so no temporary record is held (a setup problem, never a pass);
# (t14) — a session whose descendant ended before its record existed goes on and
# exits 0 with its final event; (t13) — the guard's line does not say what pair 3
# left (what the lab planted, its stderr, its attempt records, its temporary
# records). (t12) and (t14) run in runner_tree_1096.py (`s1151-1123` runs them
# alone), (t13) in matrix.py (`guard_message`, no lab and no process).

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
