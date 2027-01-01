#!/usr/bin/env bash
# S1456 — every launched or resumed role is told that its report is its last message, that it starts no background job or watch, and that it writes nothing after it (#1236; AC6)
# Covers: F75
#
# Seam: `role-process.sh launch` for the five roles on both runtimes, and
# `resume` on Claude; the stub child's recorded stdin, which is the prompt it
# received. The three instructions are matched in this case's own words; S753
# compares the block byte for byte.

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

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init

# instructed <tag> <prompt-file>: the prompt holds each of the three instructions.
instructed() {
  local tag="$1" f="$2"
  [ -f "$f" ] || { fail "S1456/$tag — no prompt recorded"; return 0; }
  grep -Eiq 'report[^.]*last message' "$f" || fail "S1456/$tag-last-message — the prompt does not say the report is the last message"
  grep -Eiq 'no background (job|task) or watch' "$f" || fail "S1456/$tag-no-background — the prompt does not forbid starting a background job or watch"
  grep -Eiq 'nothing after (the|your) report' "$f" || fail "S1456/$tag-nothing-after — the prompt does not forbid writing after the report"
}

for runtime in claude codex; do
  model="$RP_CLAUDE_MODEL"
  [ "$runtime" = codex ] && model="$RP_CODEX_MODEL"
  for role in Product Architect QA Developer Reviewer; do
    target="issue:$RP_WORK_ITEM"
    [ "$role" != Reviewer ] || target='pr:42'
    rp_reset_logs
    rp_env_set "STUB_RESULT=$(rp_report "$role" "$model")"
    rp_launch "$role" "$runtime" "$target"
    [ "$rp_st" = 0 ] || { fail "S1456/launch-$runtime-$role-exit — launch exited $rp_st: $rp_all"; continue; }
    rp_until 20 test -e "$RP_RUN/exit"
    grep -Eiq 'background|last message|after the report' "$RP_PROMPT" && fail "S1456/launch-$runtime-$role-brief-control — the brief itself holds an instruction, so the check would prove nothing"
    instructed "launch-$runtime-$role" "$RP/stub/$runtime.1.stdin"
  done
done

printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
for role in Product Developer; do
  rp_reset_logs
  rp_env_set "STUB_RESULT=$(rp_report "$role" "$RP_CLAUDE_MODEL")"
  rp_launch "$role" claude "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_run resume "$RP_RUN" "$RP/prompts/cont.md"
  [ "$rp_st" = 0 ] || { fail "S1456/resume-$role-exit — resume exited $rp_st: $rp_all"; continue; }
  rp_until 10 rp_have_claude_call 2 || { fail "S1456/resume-$role-child — no resumed child"; continue; }
  instructed "resume-$role" "$RP/stub/claude.2.stdin"
done

test_done
