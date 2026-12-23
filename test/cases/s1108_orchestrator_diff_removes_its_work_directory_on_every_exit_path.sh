#!/usr/bin/env bash
# S1108 — the differential runner removes its own work directory on every exit path it can handle: a completed run (exit 0 and 1), a baseline and a calibration run, a budget stop (exit 3), a usage error after the directory exists (exit 2), an uncaught exception, SIGINT and SIGTERM (#1065 AC8; A108 addendum 1 D6)
# Covers: F90
#
# Seam: test/behavior/orchestrator_diff.py run, as S315 runs it, with a stub `claude` named by CLAUDE_BIN. Every run
# gets its own empty TMPDIR. A wrapper stub lists TMPDIR while the model call is in flight, so each run proves that its
# orch-diff-* work directory existed before the emptiness afterwards means anything. The two signal runs go through
# test/fixtures/orch-diff-signal-1065.py, which sends the signal while a stub blocks inside the model call. Not
# asserted: the exit code after a signal, and SIGKILL (cannot be handled; a stated residual of AC8). Preserved
# behavior, green at the base commit: the exit statuses of every path, and that a run refused before any work
# (an unknown base) leaves nothing.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/behavior-runner-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/behavior-runner-helpers.sh"

PY="$TEST_REPO_ROOT/test/behavior/orchestrator_diff.py"
DRIVER="$TEST_REPO_ROOT/test/fixtures/orch-diff-signal-1065.py"
[ -f "$PY" ] || { fail "S1108 — test/behavior/orchestrator_diff.py is missing"; test_done; }
[ -f "$DRIVER" ] || { fail "S1108 — test/fixtures/orch-diff-signal-1065.py is missing"; test_done; }
command -v python3 >/dev/null 2>&1 || { fail "S1108 — python3 is needed"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
bf_init "$SANDBOX/bf"

# the wrapper lists TMPDIR while the model call runs, then acts as REAL_STUB; BLOCK waits inside the call
REAL_STUB="$BF_STUB"; export REAL_STUB
WRAP="$SANDBOX/during-claude"
cat >"$WRAP" <<'STUB'
#!/usr/bin/env bash
d="${STUB_DIR:?}"
n=$(( $(cat "$d/during.n" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$d/during.n"
ls -A "${TMPDIR:?}" >"$d/during.$n"
exec "${REAL_STUB:?}" "$@"
STUB
CRASH="$SANDBOX/crash-claude"
cat >"$CRASH" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
printf '%s\n' '{"type":"result","is_error":false,"structured_output":{"next_action":"stop","reason":"x"},"total_cost_usd":[1],"modelUsage":{"claude-stub-1":{"costUSD":0.01}}}'
STUB
BLOCK="$SANDBOX/block-claude"
cat >"$BLOCK" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
ls -A "${TMPDIR:?}" >"${STUB_DIR:?}/during.block"
echo $$ >"${PIDFILE:?}"
exec sleep 30
STUB
chmod +x "$WRAP" "$CRASH" "$BLOCK"
BF_STUB="$WRAP"

# fresh <name>: a new empty TMPDIR for the next run, and no earlier listing
fresh() {
  T="$SANDBOX/tmp-$1"; mkdir -p "$T"; export TMPDIR="$T"
  rm -f "$STUB_DIR"/during.*
}
# cleaned <name>: the model call saw an orch-diff-* directory, and nothing is left in TMPDIR now
cleaned() {
  local f seen=0 left
  for f in "$STUB_DIR"/during.[0-9]* "$STUB_DIR"/during.block; do
    [ -e "$f" ] || continue
    if grep -q '^orch-diff-' "$f"; then seen=1; fi
  done
  [ "$seen" = 1 ] || fail "S1108/$1 — control: the model call saw no orch-diff-* directory in TMPDIR, so an empty TMPDIR afterwards proves nothing"
  left="$(ls -A "$T" | tr '\n' ' ')"
  [ -z "$left" ] || fail "S1108/$1 — the runner left '$left' in TMPDIR"
}
exit_is() { [ "$bf_status" = "$2" ] || fail "S1108/$1 — exit $bf_status, expected $2: $bf_err"; }

# --- a completed run that passes: exit 0, the stamp is written, the directory is removed ----------------------------------
fresh pass
bf_reset
bf_case 1 a dispatch 1 stop,stop,stop dispatch,dispatch,dispatch
bf_case 2 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
bf_run --runs 3
exit_is pass 0
rm -f "$BF_REPO/$BF_STAMP_REL"
cleaned pass

# --- a completed run with a verdict that is not good: exit 1 -----------------------------------------------------------------
fresh verdict
bf_reset
bf_case 1 a dispatch 0 stop,stop,stop dispatch,dispatch,dispatch
bf_build
bf_run --runs 3
exit_is verdict 1
cleaned verdict

# --- a baseline run (old against old): exit 0 ----------------------------------------------------------------------------------
fresh baseline
bf_reset
bf_case 1 a dispatch 1 stop,stop,stop stop,stop,stop
bf_case 2 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
bf_run --runs 3 --baseline
exit_is baseline 0
cleaned baseline

# --- calibration: a detected mutant exits 0, an undetected one exits 1 ----------------------------------------------------------
fresh calibrate-detected
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch stop,stop,stop
bf_build
bf_run --runs 3 --calibrate --mutant-rule OR40
exit_is calibrate-detected 0
cleaned calibrate-detected

fresh calibrate-undetected
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
bf_run --runs 3 --calibrate --mutant-rule OR40
exit_is calibrate-undetected 1
cleaned calibrate-undetected

# --- the budget stop: exit 3, no stamp -------------------------------------------------------------------------------------------
fresh budget
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_case 2 h dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
STUB_COST=0.50 bf_run --runs 3 --max-budget-usd 1.2
exit_is budget 3
grep -qi 'budget' <<<"$bf_err" || fail "S1108/budget — no budget message: $bf_err"
cleaned budget

# --- a usage error after the work directory exists: exit 2 (a rule that is not in the text, found after the A/A run) --------------
fresh usage-after
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
bf_run --runs 3 --calibrate --mutant-rule OR99
exit_is usage-after 2
grep -q 'OR99' <<<"$bf_err" || fail "S1108/usage-after — the error does not name the rule: $bf_err"
cleaned usage-after

# --- an uncaught exception: the traceback, exit 1 -----------------------------------------------------------------------------------
fresh crash
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
REAL_STUB="$CRASH" bf_run --runs 3
exit_is crash 1
grep -q 'TypeError' <<<"$bf_err" || fail "S1108/crash — the stub did not cause an uncaught TypeError (the control for this path is void): $bf_err"
cleaned crash

# --- a run refused before any work: nothing is created (a control, green at the base commit) -----------------------------------------
fresh refused
bf_reset
bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
bf_build
bf_run --runs 3 --base no-such-ref
exit_is refused 2
[ -z "$(ls -A "$T")" ] || fail "S1108/refused — a run refused before any work left '$(ls -A "$T" | tr '\n' ' ')' in TMPDIR"

# --- a signal while the model call is in flight: SIGINT, SIGTERM ----------------------------------------------------------------------
for sig in SIGINT SIGTERM; do
  fresh "$sig"
  bf_reset
  bf_case 1 c dispatch 0 dispatch,dispatch,dispatch dispatch,dispatch,dispatch
  bf_build
  rm -f "$SANDBOX/pid-$sig" "$SANDBOX/result-$sig"
  CLAUDE_BIN="$BLOCK" STUB_DIR="$STUB_DIR" PIDFILE="$SANDBOX/pid-$sig" \
    python3 -I "$DRIVER" "$sig" "$SANDBOX/pid-$sig" "$SANDBOX/result-$sig" -- \
    python3 -I "$PY" run --repo "$BF_REPO" --base HEAD --runs 1
  res="$(cat "$SANDBOX/result-$sig" 2>/dev/null)"
  case "$res" in
    "state=running rc=hung") fail "S1108/$sig — the runner was still alive 20 seconds after the signal" ;;
    "state=running "*) ;;
    *) fail "S1108/$sig — the signal case did not run as designed (result '$res')" ;;
  esac
  cleaned "$sig"
done

test_done
