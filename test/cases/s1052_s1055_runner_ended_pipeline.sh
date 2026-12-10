#!/usr/bin/env bash
# S1052-S1055 — test/run.sh reports an ended worker pipeline, reads no file of a never-started case, outlives none of its workers, and keeps its success path (#983 AC4, AC5).
# Covers: F1, F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create

# A stub on the old runner is still running when the runner exits: release it
# and wait (bounded) for its worker before the sandbox goes.
release_stub() {
  local worker i=0
  [ -n "${RUNNER829_DIR:-}" ] && [ -d "$RUNNER829_DIR" ] || return 0
  : > "$RUNNER829_DIR/stub.release"
  worker="$(cat "$RUNNER829_DIR/stub.worker" 2>/dev/null)"
  [ -n "$worker" ] || return 0
  while runner829_alive "$worker" && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
}
trap 'release_stub; sandbox_destroy' EXIT
runner829_fixture
D="$RUNNER829_DIR"

cases_only() {
  /bin/rm -f "$D"/test/cases/*.sh "$D"/stub.*
}
# The one line that says how many selected cases never started.
ended_line() { grep 'never started' "$1"; }
expect_one_ended_line() {
  local id="$1" file="$2" count line
  count="$(grep -c 'never started' "$file")"
  [ "$count" = 1 ] || { fail "$id — expected exactly one line saying how many selected cases never started, found $count"; return 1; }
  line="$(ended_line "$file")"
  grep -Eiq 'pipeline|xargs' <<< "$line" || fail "$id — the never-started line does not name the worker pipeline: $line"
  grep -Eq '(^|[^0-9])4( of [0-9]+)?( selected)?( cases?)? never started|never started[: ]+4([^0-9]|$)' <<< "$line" \
    || fail "$id — the never-started line does not give 4 never-started cases: $line"
}

# --- S1052-S1054: c02 sends TERM to its own pipeline's xargs after c01 ran.
# One worker, so c03-c06 have not started when xargs ends.
cases_only
runner829_case c01 'exit 0'
runner829_case c02 ". '$D/pipeline-stub.sh' term ended"
for name in c03 c04 c05 c06; do runner829_case "$name" 'exit 0'; done
RUNNER829_JOBS=1 runner829_run ended unset
# Observed at the runner's exit, before the stub is released.
cp "$D/ended.out" "$D/ended.snapshot"
worker="$(cat "$D/stub.worker" 2>/dev/null)"
worker_alive=no
if [ -n "$worker" ] && runner829_alive "$worker"; then worker_alive=yes; fi
finished_at_exit=no
[ -e "$D/stub.finished" ] && finished_at_exit=yes
release_stub
if [ ! -e "$D/stub.signalled" ]; then
  fail "S1052 — fixture: stub c02 did not signal its pipeline; output: $(cat "$D/ended.snapshot")"
else
  # S1052
  [ "$(cat "$D/ended.rc")" != 0 ] || fail 'S1052 — a run whose pipeline was ended by TERM exited 0'
  if expect_one_ended_line S1052 "$D/ended.snapshot"; then
    grep -Eq '(^|[^A-Za-z])(SIG)?TERM([^A-Za-z]|$)|status[^0-9]{0,3}143([^0-9]|$)' <<< "$(ended_line "$D/ended.snapshot")" \
      || fail "S1052 — the never-started line names neither signal TERM nor status 143: $(ended_line "$D/ended.snapshot")"
  fi
  # S1053
  if grep -q 'No such file or directory' "$D/ended.snapshot"; then
    fail "S1053 — the runner printed a 'No such file or directory' error: $(grep -m1 'No such file or directory' "$D/ended.snapshot")"
  fi
  # S1054
  [ -e "$D/stub.saw-summary" ] && fail 'S1054 — the runner printed its summary while started case c02 was still running'
  [ "$finished_at_exit" = yes ] || fail 'S1054 — the runner exited before started case c02 finished'
  [ "$worker_alive" = no ] || fail "S1054 — c02's worker (pid $worker) was still running when the runner exited"
fi

# --- S1055 (a): c02 kills its own worker with KILL; xargs then exits
# nonzero without a signal of its own. The expected status is this
# platform's xargs status for that event (1 on BSD, 125 on GNU), probed here.
probe_status="$(
  printf 'a\nb\n' | xargs -P 1 -I{} bash -c 'kill -KILL $$' 2>/dev/null
  echo "${PIPESTATUS[1]}"
)"
case "$probe_status" in
  ''|0|*[!0-9]*) fail "S1055 — fixture: xargs probe gave status '$probe_status' for a KILLed command" ;;
esac
cases_only
runner829_case c01 'exit 0'
runner829_case c02 ". '$D/pipeline-stub.sh' kill killed"
for name in c03 c04 c05 c06; do runner829_case "$name" 'exit 0'; done
RUNNER829_JOBS=1 runner829_run killed unset
if [ ! -e "$D/stub.signalled" ]; then
  fail "S1055 — fixture: stub c02 did not kill its worker; output: $(cat "$D/killed.out")"
else
  [ "$(cat "$D/killed.rc")" != 0 ] || fail 'S1055 — a run whose pipeline ended with a nonzero status exited 0'
  if expect_one_ended_line S1055 "$D/killed.out"; then
    grep -Eq "status[^0-9]{0,3}$probe_status([^0-9]|\$)" <<< "$(ended_line "$D/killed.out")" \
      || fail "S1055 — the never-started line does not give xargs status $probe_status: $(ended_line "$D/killed.out")"
  fi
  grep -Eq 'c02|(^|[^0-9])1 (started )?case' <<< "$(grep -Ei '(without|no) (a |an )?(exit )?status' "$D/killed.out")" \
    || fail 'S1055 — no line reports that started case c02 ended without a status'
  if grep -q 'No such file or directory' "$D/killed.out"; then
    fail "S1055 — the runner printed a 'No such file or directory' error: $(grep -m1 'No such file or directory' "$D/killed.out")"
  fi
fi

# --- S1055 (b): the success path, and a failing case in a run where every
# selected case ran, print no ended-pipeline line.
cases_only
for name in g1 g2 g3; do runner829_case "$name" 'exit 0'; done
runner829_run good unset
[ "$(cat "$D/good.rc")" = 0 ] || fail 'S1055 — successful run no longer exits 0'
grep -Fxq 'Tests: 3 passed.' "$D/good.out" || fail "S1055 — success line is not 'Tests: 3 passed.'"
grep -Fxq 'Cases run: 3' "$D/good.out" || fail "S1055 — success line is not 'Cases run: 3'"
[ "$(grep -c '^Tests: ' "$D/good.out")" = 1 ] || fail 'S1055 — successful run prints other than one Tests: line'
[ "$(grep -c '^Cases run: ' "$D/good.out")" = 1 ] || fail 'S1055 — successful run prints other than one Cases run: line'
grep -Eiq 'never started|pipeline' "$D/good.out" && fail "S1055 — successful run reports an ended pipeline: $(grep -Ei 'never started|pipeline' "$D/good.out")"
cases_only
runner829_case f1 'exit 0'
runner829_case f2 'exit 7'
runner829_case f3 'exit 0'
RUNNER829_JOBS=1 runner829_run failing unset
[ "$(cat "$D/failing.rc")" = 1 ] || fail 'S1055 — a run with one failing case no longer exits 1'
grep -Eiq 'never started|pipeline' "$D/failing.out" && fail "S1055 — a run where every case ran reports an ended pipeline: $(grep -Ei 'never started|pipeline' "$D/failing.out")"
test_done
