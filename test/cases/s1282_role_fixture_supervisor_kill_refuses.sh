#!/usr/bin/env bash
# S1282 — a recorded id that is not the parent of the run's held stub is not signalled (#1141; A131).
# Covers: F7
# Seam: rp_kill_supervisor <run> <n> of test/fixtures/role-process-helpers.sh; the run's `meta` is rewritten so
# that its supervisor= line holds another process's id, as a reused id would, or no usable id at all. No id
# of 0 or below is ever written: `kill` reads those as groups.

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

rp_env_set "STUB_HOLD=$RP/hold-release"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call 1 || fail "S1282/fixture — the stub never started: $rp_err"
supervisor="$(sed -n 's/^supervisor=//p' "$RP_RUN/meta" 2>/dev/null | head -n 1)"
alive "$supervisor" || fail "S1282/fixture — the recorded supervisor '$supervisor' is not running"

python3 -I -c 'import time; time.sleep(120)' _supervise "$RP_RUN" </dev/null >/dev/null 2>&1 &
bystander=$!
cp "$RP_RUN/meta" "$SANDBOX/meta.orig"

for row in "reused:$bystander" "one:1" "text:abc" "empty:"; do
  name="${row%%:*}"
  value="${row#*:}"
  sed "s/^supervisor=.*/supervisor=$value/" "$SANDBOX/meta.orig" >"$RP_RUN/meta"
  why="$(rp_kill_supervisor "$RP_RUN" 1 2>&1)"
  st=$?
  [ "$st" = 1 ] || fail "S1282/$name-status — rp_kill_supervisor returned $st, not 1: $why"
  [ -n "$why" ] || fail "S1282/$name-says-why — it printed no line"
  sleep 0.3
  alive "$bystander" || fail "S1282/$name-bystander-spared — the bystander was signalled"
  alive "$supervisor" || fail "S1282/$name-supervisor-untouched — the real supervisor was signalled"
done

# control: with the record restored the same call ends the supervisor
cp "$SANDBOX/meta.orig" "$RP_RUN/meta"
why="$(rp_kill_supervisor "$RP_RUN" 1 2>&1)" || fail "S1282/control-kill — $why"
alive "$supervisor" && fail "S1282/control-ends — the supervisor is alive after a confirmed kill"

test_done
