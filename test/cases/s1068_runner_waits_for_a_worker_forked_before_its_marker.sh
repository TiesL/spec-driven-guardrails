#!/usr/bin/env bash
# S1068 — test/run.sh waits for and counts a worker that xargs forked before the worker could record its start, and the wait does not depend on a fixed time (#985, #986 AC9, AC10; finding started-marker-fork-window).
# Covers: F1, F80
# Seam: the runner's CLI (output and exit status) on an isolated copy (test/fixtures/runner829.sh); the held worker and its watcher are observed by pid from outside the runner.
# SAFETY: the one signal is TERM, by pid, to the xargs of this copy, only after the stub checks that its parent runs this copy's test/run.sh. Nothing is signalled by name or pattern.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/runner829.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap 'sandbox_destroy' EXIT
runner829_fixture
D="$RUNNER829_DIR"

# window_run <id> <hold seconds>: TEST_JOBS=1, cases c01-c04. c02 leaves a watcher that
# sends TERM to this copy's xargs as soon as c03's worker is forked; a BASH_ENV file keeps
# that worker from running run_one (so from writing any start marker) for <hold> seconds.
window_run() {
  local id="$1" hold="$2" label="held$2" snap
  runner829_window_cases "$label" "$hold"
  runner829_window_run "$label"
  runner829_window_setup_ok "$id" "$label" || return
  snap="$D/$label.snapshot"
  # (a) no summary while c03's worker runs, no exit while it runs, and it is gone at exit.
  [ ! -e "$D/stub.saw-summary" ] || fail "$id/(a) — the runner printed its summary while c03's worker was still running"
  [ "$WIN_HELD_ALIVE" = no ] || fail "$id/(a) — c03's worker (pid $WIN_HELD) was still running when the runner exited"
  [ "$WIN_C03_DONE" = yes ] || fail "$id/(a) — the runner exited before c03 had finished"
  # (b) exactly one never-started line, naming the pipeline and the signal, with the count 1 (c04).
  runner829_never_started_line "$id/(b)" "$snap" 1
  # (c) c03 is a started case with its own result, and its output is shown.
  grep -Eq '^Tests: 3 passed' "$snap" || fail "$id/(c) — c03 is not counted as a passed started case: $(grep '^Tests:' "$snap")"
  grep -Fq "c03-output-$label" "$snap" || fail "$id/(c) — c03's own output is not shown"
  if grep -Ei 'without (a |an )?(exit )?status' "$snap" >/dev/null; then
    fail "$id/(c) — a case is reported as ended without a status: $(grep -Ei 'without (a |an )?(exit )?status' "$snap")"
  fi
  # (d) no file-read error, and nothing printed after the runner's exit.
  if grep -q 'No such file or directory' "$snap"; then
    fail "$id/(d) — the runner printed a 'No such file or directory' error: $(grep -m1 'No such file or directory' "$snap")"
  fi
  if ! cmp -s "$snap" "$D/$label.out"; then
    fail "$id/(d) — something was printed after the runner exited: $(diff "$snap" "$D/$label.out" | head -3 | tr '\n' ' ')"
  fi
  # (e) a non-zero exit status.
  [ "$(cat "$D/$label.rc")" != 0 ] || fail "$id/(e) — the runner exited 0 although its worker pipeline was ended by TERM"
  [ "$(grep -c '^Tests:' "$snap")" = 1 ] || fail "$id/(a) — the runner did not print exactly one Tests: line"
}

# S1068 (AC9): hold 1 s. S1068 (AC10): hold 5 s; a runner that pauses a fixed grace period instead of
# waiting for the worker prints its summary inside the 5 s hold and fails (a).
window_run S1068 1
window_run S1068/hold5 5
test_done
