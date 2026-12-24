#!/usr/bin/env bash
# S1281 — the run's supervisor is killed by its recorded id, and a bystander that looks like it is not (#1141; A131).
# Covers: F7
# Seam: rp_kill_supervisor <run> <n> of test/fixtures/role-process-helpers.sh on a held run made by `launch`;
# a bystander whose command line holds `_supervise` and the run directory.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

# alive <pid>: the process exists and is not a zombie.
alive() {
  local s
  s="$(ps -o stat= -p "$1" 2>/dev/null)"
  case "$s" in "" | *Z*) return 1 ;; esac
  return 0
}

bystander=""
sandbox_create
trap '[ -z "$bystander" ] || kill "$bystander" 2>/dev/null; rp_cleanup; sandbox_destroy' EXIT
rp_init

# AC1: neither the fixture nor S745 selects a process id by name or command line
for f in test/fixtures/role-process-helpers.sh test/cases/s745_role_process_wait_states.sh; do
  hits="$(grep -v '^[[:space:]]*#' "$TEST_REPO_ROOT/$f" | grep -E 'pgrep|rp_supervisor_pids|ps .*(command|args|comm)=?.*\|')"
  [ -z "$hits" ] || fail "S1281/ids-not-found-by-name — $f selects by name: $(printf '%s' "$hits" | head -n 1)"
done

rp_env_set "STUB_HOLD=$RP/hold-release"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call 1 || fail "S1281/fixture — the stub never started: $rp_err"
supervisor="$(sed -n 's/^supervisor=//p' "$RP_RUN/meta" 2>/dev/null | head -n 1)"
alive "$supervisor" || fail "S1281/fixture — the recorded supervisor '$supervisor' is not running"

python3 -I -c 'import time; time.sleep(120)' _supervise "$RP_RUN" </dev/null >/dev/null 2>&1 &
bystander=$!

why="$(rp_kill_supervisor "$RP_RUN" 1 2>&1)"
st=$?
[ "$st" = 0 ] || fail "S1281/kill-status — rp_kill_supervisor returned $st: $why"
alive "$supervisor" && fail "S1281/supervisor-ends — the supervisor $supervisor is alive after rp_kill_supervisor returned"
sleep 0.5
alive "$bystander" || fail "S1281/bystander-spared — the bystander that holds '_supervise' and the run directory was signalled"
rp_env_set "SDG_RUN_WAIT_SECONDS=3"
rp_wait "$RP_RUN"
case "$rp_l1" in failed*supervisor-gone*) ;; *) fail "S1281/wait-supervisor-gone — line 1 is '$rp_l1'" ;; esac

test_done
