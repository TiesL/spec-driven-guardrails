#!/usr/bin/env bash
# S1454 — text in front of the marker stays refused and gives no note, also when the preamble is its own text block (#1236; AC4)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` and `post <run>` on runs of stub children
# whose message holds a line before the marker, in one text block, in two
# blocks of one message id, or in one event after another. Green before #1236
# by nature; a check that does not join the blocks of one message id fails it.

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
printf 'PLANT-preamble: here is my report.\n' >"$P/pre.md"
printf '%s\n## QA report\n\nPLANT-body\n' "$MARK" >"$P/body.md"
cat "$P/pre.md" "$P/body.md" >"$P/joined.md"
printf 'My background watch stopped.\n' >"$P/note.md"

arm() { # <runtime> <name> <final-message-file>: with $P/<name>.jsonl
  local runtime="$1" name="$2" final="$3"
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  rp_env_set "STUB_RESULT=$final"
  rp_launch QA "$runtime" "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  grep -q 'PLANT-body' "$RP_RUN/stream.jsonl" || fail "S1454/$name-fixture — the planted message is not in the stream"
  [ "$rp_l1" = "failed reason=marker" ] || fail "S1454/$name-state — line 1 is '$rp_l1', expected 'failed reason=marker'"
  [ "$(rp_notes)" = 0 ] || fail "S1454/$name-no-note — wait offers the marker-onward part: $rp_out"
  : >"$RP/log/gh.log"
  rp_run post "$RP_RUN"
  [ "$rp_st" = 1 ] || fail "S1454/$name-post-refuses — post exited $rp_st: $rp_all"
  [ ! -s "$RP/log/gh.log" ] || fail "S1454/$name-post-no-gh — post called gh: $(head -n 1 "$RP/log/gh.log")"
  cmp -s "$RP_RUN/report.md" "$final" || fail "S1454/$name-report-unchanged — report.md is not the final message"
}

: >"$P/c-one-block.jsonl"
rp_ev "$P/c-one-block.jsonl" assistant msg_1 "$P/joined.md"
arm claude c-one-block "$P/joined.md"

: >"$P/c-two-blocks.jsonl"
rp_ev "$P/c-two-blocks.jsonl" assistant msg_1 "$P/pre.md" "$P/body.md"
arm claude c-two-blocks "$P/joined.md"

: >"$P/c-two-events.jsonl"
rp_ev "$P/c-two-events.jsonl" assistant msg_1 "$P/pre.md"
rp_ev "$P/c-two-events.jsonl" assistant msg_1 "$P/body.md"
arm claude c-two-events "$P/joined.md"

# the preamble message is an earlier one, and the note is the final message
: >"$P/c-earlier-preamble.jsonl"
rp_ev "$P/c-earlier-preamble.jsonl" assistant msg_1 "$P/pre.md"
rp_ev "$P/c-earlier-preamble.jsonl" assistant msg_1 "$P/body.md"
arm claude c-earlier-preamble "$P/note.md"

: >"$P/x-one-message.jsonl"
rp_ev "$P/x-one-message.jsonl" codex item.completed agent_message "$P/joined.md"
arm codex x-one-message "$P/joined.md"

test_done
