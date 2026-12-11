#!/usr/bin/env bash
# S1069 — test/run.sh waits only for the workers it forked: a look-alike process is neither waited for nor signalled, a process a case leaves running does not delay it, and the success path and an ordinary failure are as before (#985, #986 AC11, AC12; finding started-marker-fork-window).
# Covers: F1, F80
# Seam: the runner's CLI (output, exit status, wall time and its output pipe) on an isolated copy (test/fixtures/runner829.sh); every started process is observed or ended by its pid.
# SAFETY: nothing is signalled by name or pattern. The runner copy signals nobody; the test ends the look-alike and the leftover by pid, after checking their command lines. The one TERM to a xargs is S1068's, to this copy's own.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/runner829.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
LOOKALIKE=""
LEFTOVER=""
cleanup() {
  # Children first (the look-alike's `sleep 30`), then the look-alike itself, by pid and only
  # while the command line is still the one this case started.
  local child
  if [ -n "$LOOKALIKE" ] && runner829_alive "$LOOKALIKE"; then
    case "$(ps -o command= -p "$LOOKALIKE" 2>/dev/null)" in
      *' _ c04')
        for child in $(ps -ax -o pid= -o ppid= | awk -v p="$LOOKALIKE" '$2 == p { print $1 }'); do
          case "$(ps -o command= -p "$child" 2>/dev/null)" in 'sleep 30') kill -TERM "$child" 2>/dev/null ;; esac
        done
        runner829_wait_gone "$LOOKALIKE" 5 ' _ c04' ;;
    esac
  fi
  if [ -n "$LEFTOVER" ]; then runner829_wait_gone "$LEFTOVER" 0 'sleep 30'; fi
  sandbox_destroy
}
trap cleanup EXIT
runner829_fixture
D="$RUNNER829_DIR"

# --- S1069 (AC11): S1068's setup (hold 1 s) plus a look-alike started outside the runner,
# whose command line ends in ` _ c04` and contains run_one. It must be neither waited for
# (the runner exits well before its 30 s) nor signalled, and c04, for which this run forked
# no worker, is never started.
label=lookalike
env -u BASH_ENV /bin/bash -c 'run_one() { sleep 30; }; run_one "$@"' _ c04 >/dev/null 2>&1 &
LOOKALIKE=$!
sleep 0.3
lookalike_cmd="$(ps -o command= -p "$LOOKALIKE" 2>/dev/null)"
case "$lookalike_cmd" in
  *'run_one'*' _ c04') ;;
  *) fail "S1069 — fixture: the look-alike (pid $LOOKALIKE) does not have the command line to test: '$lookalike_cmd'"; LOOKALIKE="" ;;
esac
if [ -n "$LOOKALIKE" ]; then
  runner829_window_cases "$label" 1
  runner829_window_run "$label"
  if runner829_window_setup_ok S1069 "$label"; then
    snap="$D/$label.snapshot"
    [ "$WIN_ELAPSED" -lt 15 ] || fail "S1069/AC11 — the runner took ${WIN_ELAPSED} s although the only thing left was a look-alike that sleeps 30 s: it waited for it"
    if ! runner829_alive "$LOOKALIKE"; then
      fail "S1069/AC11 — the look-alike (pid $LOOKALIKE) is no longer running: the runner signalled it, or it ended on its own"
    elif [ "$(ps -o command= -p "$LOOKALIKE" 2>/dev/null)" != "$lookalike_cmd" ]; then
      fail "S1069/AC11 — the look-alike's command line changed"
    fi
    grep -Eq '^  c04$|^  ok    c04$|^  FAIL  c04$' "$snap" && fail "S1069/AC11 — c04 is reported as a started case, but no worker of this run was forked for it"
    grep -Ei 'without (a |an )?(exit )?status' "$snap" >/dev/null && fail "S1069/AC11 — a case is reported as ended without a status: $(grep -Ei 'without (a |an )?(exit )?status' "$snap")"
    grep -q 'never started' "$snap" || fail "S1069/AC11 — no line says that a selected case never started"
  fi
fi

# --- S1069 (AC12): a process a case leaves running does not delay the runner or hold its
# output pipe, and nothing signals it. c01 leaves `sleep 30` (pid recorded); the runner's
# stdout is a pipe that this case reads to its end.
runner829_case() { # restated here only to keep the leftover body readable
  local name="$1" body="$2"
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$D/test/cases/$name.sh"
}
/bin/rm -f "$D"/test/cases/*.sh "$D"/stub.* "$D"/hold.* "$D"/leftover.*
runner829_case c01 "sleep 30 >/dev/null 2>&1 &
echo \$! > '$D/leftover.pid'
exit 0"
runner829_case c02 'exit 0'
start=$SECONDS
env -u TEST_SHARD -u BASH_ENV PATH="$D/bin:$PATH" TEST_JOBS=2 /bin/bash "$D/test/run.sh" 2>&1 | cat > "$D/leftover.out"
runner_status="${PIPESTATUS[0]}"
elapsed=$((SECONDS - start))
LEFTOVER="$(cat "$D/leftover.pid" 2>/dev/null)"
if [ "$elapsed" -ge 15 ]; then
  fail "S1069/AC12 — the runner, or its output pipe, was held for ${elapsed} s by a process a case left running (it sleeps 30 s)"
elif [ -z "$LEFTOVER" ] || ! runner829_alive "$LEFTOVER" || [ "$(ps -o command= -p "$LEFTOVER" 2>/dev/null)" != 'sleep 30' ]; then
  fail "S1069/AC12 — the left-over 'sleep 30' (pid '$LEFTOVER') is not running after the runner exited: the runner signalled it, or the fixture did not start it; output: $(head -5 "$D/leftover.out")"
fi
[ "$runner_status" = 0 ] || fail "S1069/AC12 — the run with a left-over process exited $runner_status, not 0"
grep -Fxq 'Tests: 2 passed.' "$D/leftover.out" || fail "S1069/AC12 — the summary is not 'Tests: 2 passed.': $(grep '^Tests:' "$D/leftover.out")"
grep -Fxq 'Cases run: 2' "$D/leftover.out" || fail "S1069/AC12 — the run line is not 'Cases run: 2'"
grep -Eiq 'never started|pipeline' "$D/leftover.out" && fail "S1069/AC12 — a clean run reports an ended pipeline: $(grep -Ei 'never started|pipeline' "$D/leftover.out")"
test_done
