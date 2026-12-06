#!/usr/bin/env bash
# S750 — `wait` prints the Pipeline log fields, and pipeline-log-fields.sh accepts the completed line (#716; AC9)
# Covers: F75
#
# Seam: line 2 of `role-process.sh wait <run>` for finished Claude and Codex
# runs (stub children with set token usage and tool counts), then the real
# pipeline-log-fields.sh reading a Pipeline log comment served by the stub gh
# that holds the completed line. Controls: the same line without `tokens=`,
# and with `continued=maybe`, must make pipeline-log-fields.sh report a
# problem, so "accepts" is not vacuous. Red on this head: role-process.sh
# does not exist.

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

keys="agent model continued rule tokens tools runtime route"
has_all() { # <name> <line2>
  local k
  for k in $keys; do
    [ -n "$(rp_field "$2" "$k")" ] || fail "S750/$1-field-$k — line 2 has no $k=: '$2'"
  done
}
plog() { # <fragment> -> runs pipeline-log-fields.sh on a log holding it; sets plog_out
  printf '## Pipeline log\n\n- 2026-11-28 QA Test, %s\n' "$1" >"$RP/state/pipeline-body"
  plog_out="$( (cd "$RP_PROJ" && env -i "${RP_ENV[@]}" "$RP_SDG/pipeline-log-fields.sh" "$RP_WORK_ITEM") 2>&1)"
}

# --- Claude: tokens are the last model call, tools the tool_use blocks ----------------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_USAGE=10,90000,0,0;10,40000,1000,500"
rp_env_set "STUB_TOOLS=3"
rp_env_set "STUB_HOLD=$RP/hold-release"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call 1
rp_env_set "SDG_RUN_WAIT_SECONDS=1"
rp_wait "$RP_RUN"
[ "$rp_l1" = running ] || fail "S750/setup-running — the held run is '$rp_l1'"
[ "$(rp_field "$rp_l2" tokens)" = "n/a" ] && [ "$(rp_field "$rp_l2" tools)" = "n/a" ] || fail "S750/unknown-values-print-na — before the end tokens and tools are not n/a: '$rp_l2'"
: >"$RP/hold-release"
rp_env_del STUB_HOLD
rp_env_set "SDG_RUN_WAIT_SECONDS=30"
rp_until 20 test -e "$RP_RUN/exit"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S750/claude-done — the run is '$rp_l1'"
has_all claude "$rp_l2"
[ "$(rp_field "$rp_l2" agent)" = "$RP_SESSION" ] && [ -n "$RP_SESSION" ] || fail "S750/claude-agent-is-session-id — agent= is not the assigned session id"
[ "$(rp_field "$rp_l2" model)" = "$RP_CLAUDE_MODEL" ] || fail "S750/claude-model — model= is not the --model argument"
[ "$(rp_field "$rp_l2" continued)" = no ] || fail "S750/claude-continued-no — continued= is not no"
[ "$(rp_field "$rp_l2" rule)" = OR13 ] || fail "S750/claude-rule — rule= is not OR13"
[ "$(rp_field "$rp_l2" tokens)" = 42k ] || fail "S750/claude-tokens-last-call — tokens= is '$(rp_field "$rp_l2" tokens)', expected 42k (10+40000+1000+500 at the last call, rounded up)"
[ "$(rp_field "$rp_l2" tools)" = 3 ] || fail "S750/claude-tools — tools= is '$(rp_field "$rp_l2" tools)', expected 3"
[ "$(rp_field "$rp_l2" runtime)" = claude ] || fail "S750/claude-runtime — runtime= is not claude"
[ "$(rp_field "$rp_l2" route)" = off ] || fail "S750/claude-route-off — route= is not off for a project without the answer"
plog "$rp_l2"
[ -z "$plog_out" ] || fail "S750/claude-line-accepted — pipeline-log-fields.sh reports: $plog_out"
# controls on a literal line, independent of the launcher: accepted as is, flagged when broken
lit="agent=a1 model=m1 continued=no rule=OR13 tokens=42k tools=3 runtime=claude route=off"
plog "$lit"
[ -z "$plog_out" ] || fail "S750/control-literal-line-accepted — pipeline-log-fields.sh flags the literal baseline line: $plog_out"
plog "$(printf '%s' "$lit" | sed 's/ tokens=[^ ]*//')"
grep -q 'missing' <<<"$plog_out" || fail "S750/control-no-tokens-flagged — pipeline-log-fields.sh accepted a line without tokens= ($plog_out)"
plog "$(printf '%s' "$lit" | sed 's/continued=no/continued=maybe/')"
grep -q 'continued must be' <<<"$plog_out" || fail "S750/control-bad-continued-flagged — pipeline-log-fields.sh accepted continued=maybe ($plog_out)"
rp_env_del STUB_USAGE
rp_env_del STUB_TOOLS

# --- Claude, routed ------------------------------------------------------------------------------------------------------------------
rc_answer yes
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
rp_wait "$RP_RUN"
[ "$(rp_field "$rp_l2" route)" = routed ] || fail "S750/claude-route-routed — route= is not routed for a yes answer: '$rp_l2'"
rp_launch QA claude "issue:$RP_WORK_ITEM" --route-off 'a human said so'
rp_until 20 test -e "$RP_RUN/exit"
rp_wait "$RP_RUN"
[ "$(rp_field "$rp_l2" route)" = off ] || fail "S750/claude-route-off-flag — route= is not off after --route-off: '$rp_l2'"
rc_answer absent

# --- Codex ----------------------------------------------------------------------------------------------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_env_set "STUB_TOOLS=2"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S750/codex-done — the run is '$rp_l1'"
has_all codex "$rp_l2"
[ "$(rp_field "$rp_l2" runtime)" = codex ] || fail "S750/codex-runtime — runtime= is not codex"
[ "$(rp_field "$rp_l2" model)" = "$RP_CODEX_MODEL" ] || fail "S750/codex-model — model= is not the --model argument"
[ "$(rp_field "$rp_l2" continued)" = "no" ] && [ "$(rp_field "$rp_l2" rule)" = "OR13" ] || fail "S750/codex-continued-no — a Codex run is never continued, so continued=no rule=OR13: '$rp_l2'"
[ "$(rp_field "$rp_l2" tokens)" = "n/a" ] || fail "S750/codex-tokens-na — tokens= is not n/a for a Codex child (A69, until probe P4)"
case "$(rp_field "$rp_l2" tools)" in n/a | [0-9]*) ;; *) fail "S750/codex-tools — tools= is neither a number nor n/a: '$rp_l2'" ;; esac
[ -n "$(rp_field "$rp_l2" agent)" ] && [ "$(rp_field "$rp_l2" agent)" != "n/a" ] || fail "S750/codex-agent — agent= is empty or n/a after the run ended (the id of the first --json event)"
plog "$rp_l2"
[ -z "$plog_out" ] || fail "S750/codex-line-accepted — pipeline-log-fields.sh reports: $plog_out"

test_done
