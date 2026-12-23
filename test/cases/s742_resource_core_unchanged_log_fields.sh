#!/usr/bin/env bash
# S742 — the always-loaded core does not mention the reporter, no hook, check or session-start run carries the reporter, and a resource: line does not trip pipeline-log-fields.sh (#726 AC6, AC7; D4; amended by #825)
# Covers: F78
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"

# --- ORCHESTRATOR.md does not mention the reporter ------------------------------------------------
# Amended by #825 (maintainer Option 1): the byte/size/sha pin (a PR-scope check, A68) is gone.
ORCH="$R/skills/role-contracts/ORCHESTRATOR.md"
grep -rq 'role-resources' "$ORCH" && fail "S742 — ORCHESTRATOR.md mentions role-resources (the core must not change)"

# --- the reporter is on request only (D4): no hook, session start, check or settings names it ------
[ -x "$R/role-resources.sh" ] || fail "S742 — role-resources.sh is missing or not executable (nothing to be on request)"
for f in session-context.sh check settings/session-hooks.json hooks adapters .github/workflows; do
  [ -e "$R/$f" ] || continue
  if grep -rq 'role-resources' "$R/$f" 2>/dev/null; then fail "S742 — $f wires role-resources.sh (a hook, check or session-start run is out of scope, D4)"; fi
done
printf 'x role-resources.sh y\n' > "$SANDBOX/plant.sh"
grep -rq 'role-resources' "$SANDBOX/plant.sh" || fail "S742 control — the wiring grep misses a planted mention"

# --- pipeline-log-fields.sh ignores resource: lines ----------------------------------------------
PLF="$R/pipeline-log-fields.sh"
fakebin="$(fake_gh_bin 'cat "$RR_COMMENT_BODY"')"
export PATH="$fakebin:$PATH"
log_ok() { # body -> output of pipeline-log-fields.sh 726 in $out, exit in $rc
  printf '%s\n' "$1" > "$SANDBOX/body.txt"; export RR_COMMENT_BODY="$SANDBOX/body.txt"
  out="$("$PLF" 726 2>&1)"; rc=$?
}
RES='resource: kind=clone path=/tmp/x/c726 session=S-1 agent=a-1 item=#726 scope=item base=main head=0123456789012345678901234567890123456789 created=2026-11-28T10:00:00Z'
KEPT='resource-kept: path=/tmp/x/c726 reason=dirty,active'
REMOVED='resource-removed: path=/tmp/x/c726 head=0123456789012345678901234567890123456789 report=due'
DISP='resource-disposition: path=/tmp/x/c726 disposition=discard decision=https://github.com/TiesL/spec-driven-guardrails/issues/726#issuecomment-1'
OK_LINE='dispatch: agent=a-1 role=QA stage=Test model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k tools=12'
log_ok "Pipeline log
$OK_LINE
$RES
$KEPT
$REMOVED
$DISP"
[ "$rc" = 0 ] || fail "S742 — pipeline-log-fields.sh exited $rc on a log with resource lines"
case "$out" in *"missing"*|*"over the limit"*) fail "S742 — resource lines read as dispatch lines: $out" ;; esac
# positive control: the same log with a dispatch line that lacks fields is reported
log_ok "Pipeline log
dispatch: agent=a-2 role=QA stage=Test model=claude-sonnet-5-5
$RES"
case "$out" in *"missing"*) ;; *) fail "S742 control — a dispatch line without continued= was not reported; the checker is not looking: $out" ;; esac
# a resource line that carries model= and agent= WOULD be read as a dispatch line: the record format has no model=
log_ok "Pipeline log
$RES model=claude-sonnet-5-5"
case "$out" in *"missing"*) ;; *) fail "S742 control — a resource line with model= was not read as a dispatch line (premise of A68 broken)" ;; esac
# the record format in the role-contracts text carries no model=
sub="$(awk '/^### Temporary role resources[[:space:]]*$/{f=1;next} f && /^#{1,3} /{exit} f' "$R/skills/role-contracts/SKILL.md")"
[ -n "$sub" ] || fail "S742 — no 'Temporary role resources' subsection to read the record format from"
# the record line is a code line that opens with `resource: kind=` (a code fence before Decision 149, one inline code span after it);
# it must be found, so that a changed layout cannot turn the model= check below into one that reads nothing
recline="$(grep -E '^`?resource: kind=' <<< "$sub")"
[ -n "$recline" ] || fail "S742 — the subsection has no resource: record line to read the format from"
grep -q 'model=' <<< "$recline" && fail "S742 — the documented resource: line carries model="
# the same holds for the accepted text of Decision 149 (the oracle of S1111), so the check is satisfiable on any head
acc="$R/test/fixtures/temporary-role-resources-149.txt"
accline="$([ -f "$acc" ] && grep -E '^`?resource: kind=' "$acc")"
[ -n "$accline" ] || fail "S742 control — the accepted text of Decision 149 has no resource: record line"
grep -q 'model=' <<< "$accline" && fail "S742 control — the accepted resource: line carries model="

test_done
