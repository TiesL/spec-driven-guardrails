#!/usr/bin/env bash
# S1452 — no false note: a note, nothing, another stage's or a quoted marker, a subagent or an id-less message, and a done or exit run, give none (#1236; AC2, AC3)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` and `post <run>` on runs made by `launch`
# with stub children whose stream holds the events of STUB_EVENTS. Each arm
# plants a token, checked in the stream, so no arm passes because the event
# never arrived. Green before #1236 by nature; they fail a looser check.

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

P="$RP/prompts"
MARK="$(rp_marker_line QA "$RP_CLAUDE_MODEL")"
OTHER="$(rp_marker_line Architect "$RP_CLAUDE_MODEL")"
# a marker with its model field removed: not one well-formed row
BROKEN="${MARK%% model=*} -->"
printf '%s\n## QA report\n\nPLANT-report\n' "$MARK" >"$P/report.md"
printf '%s\n## Architect report\n\nPLANT-other-stage\n' "$OTHER" >"$P/other.md"
printf '%s\n## QA report\n\nPLANT-broken\n' "$BROKEN" >"$P/broken.md"
printf 'PLANT-mid, the line I was given:\n%s\n' "$MARK" >"$P/mid.md"
printf '\n%s\n## QA report\n\nPLANT-blank-first-line\n' "$MARK" >"$P/blank.md"
printf 'PLANT-note: my background watch stopped.\n' >"$P/note.md"
printf '%s\n## QA report\n\nPLANT-final\n' "$MARK" >"$P/final.md"
[ "$BROKEN" != "$MARK" ] || fail "S1452/fixture-broken-marker — the broken marker equals the real one"

# neg <runtime> <name> <state> <token> : with $P/<name>.jsonl and the current STUB_* variables.
neg() {
  local runtime="$1" name="$2" state="$3" token="$4"
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  [ -f "$P/$name.jsonl" ] || : >"$P/$name.jsonl"
  rp_launch QA "$runtime" "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  [ -z "$token" ] || grep -q "$token" "$RP_RUN/stream.jsonl" || fail "S1452/$name-fixture — '$token' is not in the stream"
  [ "$rp_l1" = "$state" ] || fail "S1452/$name-state — line 1 is '$rp_l1', expected '$state'"
  [ "$(rp_notes)" = 0 ] || fail "S1452/$name-no-note — wait reports an earlier text: $rp_out"
  [ "$state" != "done" ] || return 0
  : >"$RP/log/gh.log"
  rp_run post "$RP_RUN"
  [ "$rp_st" = 1 ] || fail "S1452/$name-post-refuses — post exited $rp_st: $rp_all"
  [ ! -s "$RP/log/gh.log" ] || fail "S1452/$name-post-no-gh — post called gh: $(head -n 1 "$RP/log/gh.log")"
  [ "$(rp_notes)" = 0 ] || fail "S1452/$name-post-no-note — post reports an earlier text: $rp_all"
}

MARKER='failed reason=marker'
NOREPORT='failed reason=no-report'

# --- Claude ------------------------------------------------------------------------------------------
rp_env_set "STUB_RESULT=$P/note.md"
neg claude c-only-note "$MARKER" PLANT-note

rp_env_set "STUB_NOSTREAM=1"
neg claude c-nothing "$NOREPORT" ""
rp_env_del STUB_NOSTREAM

rp_ev "$P/c-other-stage.jsonl" result "$P/other.md"
rp_ev "$P/c-other-stage.jsonl" assistant msg_1 "$P/other.md"
neg claude c-other-stage "$MARKER" PLANT-other-stage

rp_ev "$P/c-broken.jsonl" assistant msg_1 "$P/broken.md"
neg claude c-broken "$MARKER" PLANT-broken

rp_ev "$P/c-tool-result.jsonl" tool-result "$P/report.md"
neg claude c-tool-result "$MARKER" PLANT-report

rp_ev "$P/c-brief.jsonl" user "$P/report.md"
neg claude c-brief "$MARKER" PLANT-report

rp_ev "$P/c-mid.jsonl" assistant msg_1 "$P/mid.md"
rp_ev "$P/c-mid.jsonl" result "$P/mid.md"
neg claude c-mid "$MARKER" PLANT-mid

rp_ev "$P/c-blank.jsonl" assistant msg_1 "$P/blank.md"
neg claude c-blank "$MARKER" PLANT-blank-first-line

rp_ev "$P/c-subagent.jsonl" subagent msg_1 "$P/report.md"
neg claude c-subagent "$MARKER" PLANT-report

rp_ev "$P/c-no-id.jsonl" assistant - "$P/report.md"
neg claude c-no-id "$MARKER" PLANT-report

# controls: the grammar refuses the broken marker as a final message too
rp_env_set "STUB_RESULT=$P/broken.md"
neg claude c-control-broken-final "$MARKER" PLANT-broken

# a done run with an earlier report is no case for a note
rp_env_set "STUB_RESULT=$P/final.md"
rp_ev "$P/c-done.jsonl" assistant msg_1 "$P/report.md"
neg claude c-done "done" PLANT-report

# a run that ends with another state is not read (A187 D4, "Not seen")
rp_env_set "STUB_RESULT=$P/note.md"
rp_env_set "STUB_EXIT=1"
rp_ev "$P/c-exit.jsonl" assistant msg_1 "$P/report.md"
neg claude c-exit "failed reason=exit" PLANT-report
rp_env_del STUB_EXIT

# --- Codex -------------------------------------------------------------------------------------------
rp_ev "$P/x-only-note.jsonl" codex item.completed agent_message "$P/note.md"
neg codex x-only-note "$MARKER" PLANT-note

rp_env_set "STUB_NOREPORT=1"
neg codex x-nothing "$NOREPORT" ""
rp_env_del STUB_NOREPORT

rp_ev "$P/x-other-stage.jsonl" codex item.completed agent_message "$P/other.md"
rp_ev "$P/x-other-stage.jsonl" codex item.completed agent_message "$P/note.md"
neg codex x-other-stage "$MARKER" PLANT-other-stage

rp_ev "$P/x-tool-output.jsonl" codex item.completed command_execution "$P/report.md"
neg codex x-tool-output "$MARKER" PLANT-report

rp_ev "$P/x-reasoning.jsonl" codex item.completed reasoning "$P/report.md"
neg codex x-reasoning "$MARKER" PLANT-report

rp_ev "$P/x-unfinished.jsonl" codex item.started agent_message "$P/report.md"
rp_ev "$P/x-unfinished.jsonl" codex item.updated agent_message "$P/report.md"
neg codex x-unfinished "$MARKER" PLANT-report

rp_ev "$P/x-mid.jsonl" codex item.completed agent_message "$P/mid.md"
neg codex x-mid "$MARKER" PLANT-mid

test_done
