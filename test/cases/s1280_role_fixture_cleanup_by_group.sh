#!/usr/bin/env bash
# S1280 — rp_cleanup ends every process the case started, and signals no other (#1073; A130).
# Covers: F7
# Seam: rp_run and rp_cleanup of test/fixtures/role-process-helpers.sh, on real processes. A wrapper around
# the claude stub records its own id, starts a child whose command line does not hold the sandbox path, and
# records that child's id. The stubs are held on a path rp_cleanup does not create, so only a signal ends
# them. Every id is one this case recorded or started; none is found by name.

# shellcheck disable=SC2154,SC2034,SC2329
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

OWN=""
OTHERS=""
own_gone() {
  local p
  for p in $OWN; do alive "$p" && return 1; done
  return 0
}
end_own() {
  local p
  : >"$RP/other-hold" 2>/dev/null
  for p in $OWN $OTHERS; do alive "$p" && kill -9 "$p" 2>/dev/null; done
  return 0
}

sandbox_create
trap 'end_own; rp_cleanup; sandbox_destroy' EXIT
rp_init

mv "$RP/bin/claude" "$RP/bin/claude.real"
cat >"$RP/bin/claude" <<'WRAP'
#!/usr/bin/env bash
d="${STUB_DIR:?}"
echo "$$" >>"$d/own.stubs"
sleep 300 </dev/null >/dev/null 2>&1 &
echo "$!" >>"$d/own.children"
yes 2>/dev/null | head -n 1 >/dev/null
echo "${PIPESTATUS[0]}" >>"$d/own.sigpipe"
exec "$(dirname "$0")/claude.real" "$@"
WRAP
chmod +x "$RP/bin/claude"
yes 2>/dev/null | head -n 1 >/dev/null
sigpipe_here="${PIPESTATUS[0]}"

rp_env_set "STUB_HOLD=$RP/other-hold"
rp_launch QA claude "issue:$RP_WORK_ITEM"
run1="$RP_RUN"
rp_until 10 rp_have_claude_call 1 || fail "S1280/fixture — the first stub never started: $rp_err"
rp_launch Developer claude "issue:$RP_WORK_ITEM"
run2="$RP_RUN"
rp_until 10 rp_have_claude_call 2 || fail "S1280/fixture — the second stub never started: $rp_err"

for r in "$run1" "$run2"; do
  OWN="$OWN $(sed -n 's/^supervisor=//p' "$r/meta" 2>/dev/null | head -n 1)"
done
OWN="$OWN $(cat "$RP/stub/own.stubs" "$RP/stub/own.children" 2>/dev/null | tr '\n' ' ')"
[ "$(printf '%s' "$OWN" | wc -w | tr -d ' ')" -ge 6 ] || fail "S1280/fixture — fewer than 6 own processes recorded: $OWN"
for p in $OWN; do alive "$p" || fail "S1280/fixture — own process $p is not running before the cleanup"; done

[ -s "$RP/stub/own.sigpipe" ] || fail "S1280/fixture — no SIGPIPE probe recorded"
while IFS= read -r line; do
  [ "$line" = "$sigpipe_here" ] \
    || fail "S1280/signal-dispositions — a descendant's writer on a closed pipe ended $line, in the case shell $sigpipe_here (SIGPIPE inherited as ignored)"
done <"$RP/stub/own.sigpipe"

# The same through rp_run with BOTH dispositions, each set here, so the result does not rest on the host's
# shell. A bash that starts with SIGPIPE ignored cannot reset it, so each arm is a new bash started by a
# python step that sets the disposition. The child of rp_run is a probe in place of the launcher.
arm="$SANDBOX/sigpipe-arm"
mkdir -p "$arm"
cat >"$arm/probe.sh" <<'PROBE'
#!/usr/bin/env bash
yes 2>/dev/null | head -n 1 >/dev/null
echo "${PIPESTATUS[0]}"
PROBE
chmod +x "$arm/probe.sh"
cat >"$arm/driver.sh" <<'DRIVER'
. "$1/test/fixtures/role-process-helpers.sh"
RP="$2" RP_CWD="$2" RP_SCRIPT="$2/probe.sh" RP_GROUP=""
RP_ENV=(PATH=/usr/bin:/bin)
trap rp_cleanup EXIT
yes 2>/dev/null | head -n 1 >/dev/null
here="${PIPESTATUS[0]}"
rp_run
echo "$here $rp_st $rp_out"
DRIVER
for disposition in ignored default; do
  read -r here probe_st there <<<"$(python3 -I -c '
import os, signal, sys
signal.signal(signal.SIGPIPE, signal.SIG_IGN if sys.argv[1] == "ignored" else signal.SIG_DFL)
os.execvp("bash", ["bash"] + sys.argv[2:])
' "$disposition" "$arm/driver.sh" "$TEST_REPO_ROOT" "$arm")"
  # 141 is death by SIGPIPE; with the signal ignored the writer ends with its own error status
  case "$disposition:$here" in
    default:141) ;;
    ignored:141 | default:* | *:) fail "S1280/fixture — SIGPIPE $disposition was not set in the arm's shell (writer on a closed pipe ended '$here')" ;;
  esac
  [ "$probe_st" = 0 ] || fail "S1280/fixture — SIGPIPE $disposition: rp_run of the probe returned '$probe_st'"
  [ "$there" = "$here" ] \
    || fail "S1280/signal-dispositions — SIGPIPE $disposition in the case shell (writer on a closed pipe ends $here), but in a descendant of rp_run it ends $there: the disposition is not inherited"
done

# a bystander the case did not start through rp_run, with the sandbox path in its command line
python3 -I -c 'import time; time.sleep(120)' "$SANDBOX/bystander" </dev/null >/dev/null 2>&1 &
bystander=$!
OTHERS="$bystander"

rp_cleanup
st=$?
rp_until 10 own_gone || {
  for p in $OWN; do
    alive "$p" && fail "S1280/own-processes-end — process $p of the case is alive after rp_cleanup: $(ps -o command= -p "$p")"
  done
}
[ "$st" = 0 ] || fail "S1280/cleanup-status — rp_cleanup returned $st"
sleep 0.5
alive "$bystander" || fail "S1280/bystander-spared — a process the case did not start, with the sandbox path in its command line, was signalled"

# a second call with nothing left
python3 -I -c 'import time; time.sleep(120)' "$SANDBOX/bystander-2" </dev/null >/dev/null 2>&1 &
bystander2=$!
OTHERS="$OTHERS $bystander2"
rp_cleanup
st=$?
[ "$st" = 0 ] || fail "S1280/second-call-status — the second rp_cleanup returned $st"
sleep 0.5
alive "$bystander2" || fail "S1280/second-call-spares — the second rp_cleanup signalled a process the case did not start"

# a recorded group id that now belongs to a process that is no child of this shell (A130 point 5)
(
  python3 -I -c 'import os,time; os.setpgid(0, 0); time.sleep(120)' </dev/null >/dev/null 2>&1 &
  echo "$!" >"$SANDBOX/foreign.pid"
)
foreign="$(cat "$SANDBOX/foreign.pid")"
OTHERS="$OTHERS $foreign"
leads_group() { [ "$(ps -o pgid= -p "$foreign" | tr -d ' ')" = "$foreign" ]; }
rp_until 10 leads_group || fail "S1280/fixture — the foreign process never led its own group"
RP_GROUP="$foreign"
rp_cleanup >/dev/null 2>&1
st=$?
sleep 0.5
alive "$foreign" || fail "S1280/reused-group-id — rp_cleanup signalled a group it does not hold through a running child of this shell"
[ "$st" = 0 ] || fail "S1280/reused-group-id-status — rp_cleanup returned $st, the recorded id belongs to another process"

# a recorded leader that something else killed (A130 point 5): a job of this shell that leads its own group
start_leader() {
  set -m
  sleep 100 </dev/null >/dev/null 2>&1 &
  RP_GROUP=$!
  set +m
  leader=$RP_GROUP
  OTHERS="$OTHERS $leader"
}
leader_gone() { ! alive "$leader"; }
kill_leader() {
  kill -9 "$leader"
  rp_until 10 leader_gone || fail "S1280/fixture — the leader $leader did not end"
  sleep 0.5
}

start_leader
kill_leader
rp_cleanup >/dev/null 2>&1
st=$?
[ "$st" = 0 ] || fail "S1280/leader-killed-empty-group-status — rp_cleanup returned $st with no member left"

start_leader
python3 -I -c 'import os,sys,time; os.setpgid(0, int(sys.argv[1])); time.sleep(100)' "$leader" </dev/null >/dev/null 2>&1 &
member=$!
OTHERS="$OTHERS $member"
member_joined() { [ "$(ps -o pgid= -p "$member" | tr -d ' ')" = "$leader" ]; }
rp_until 10 member_joined || fail "S1280/fixture — the member never joined the leader's group"
kill_leader
rp_cleanup >/dev/null 2>"$RP/cleanup.err"
st=$?
sleep 0.5
alive "$member" || fail "S1280/leader-killed-members-spared — rp_cleanup signalled the group of a leader that ended without it"
[ "$st" = 1 ] || fail "S1280/leader-killed-members-status — rp_cleanup returned $st with a member left, expected 1"
[ -s "$RP/cleanup.err" ] || fail "S1280/leader-killed-members-report — rp_cleanup said nothing on stderr"

# AC1: no pattern kill in the fixture's code
hits="$(grep -v '^[[:space:]]*#' "$TEST_REPO_ROOT/test/fixtures/role-process-helpers.sh" | grep -E '(^|[^[:alnum:]_-])(pkill|killall)([^[:alnum:]_-]|$)')"
[ -z "$hits" ] || fail "S1280/no-pattern-kill — the fixture still holds: $hits"

test_done
