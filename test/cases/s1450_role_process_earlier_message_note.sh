#!/usr/bin/env bash
# S1450 — `wait` names a marker-first report that only an assistant message holds, its text blocks joined per message id (#1236; AC1)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` on runs made by `launch` with a stub
# `claude` whose stream holds assistant events (STUB_EVENTS) before the one
# closing `result`, which is the note. The stub shows what the launcher does
# with a given stream, not what the CLI emits (A187 D4).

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
printf '%s\n## QA report\n\n' "$MARK" >"$P/head.md"
printf 'EARLIER-TOKEN-C, caf\303\251 stays.\n' >"$P/tail.md"
cat "$P/head.md" "$P/tail.md" >"$P/report.md"
printf 'My background watch stopped at its time limit; nothing else to report.\n' >"$P/note.md"
rp_env_set "STUB_RESULT=$P/note.md"

arm() { # <name>: launches with $P/<name>.jsonl; the candidate is report.md
  local name="$1" line
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  grep -q 'EARLIER-TOKEN' "$RP_RUN/stream.jsonl" || fail "S1450/$name-fixture — the planted report is not in the stream"
  [ "$rp_l1" = "failed reason=marker" ] || fail "S1450/$name-state — line 1 is '$rp_l1', expected 'failed reason=marker'"
  line="$(rp_note_line "$RP_RUN" "$P/report.md")"
  grep -qxF -- "$line" <<<"$rp_rest" || fail "S1450/$name-note — wait does not print the note '$line': $rp_out"
  [ "$(rp_notes)" = 1 ] || fail "S1450/$name-one-note — expected exactly one line about an earlier text, got $(rp_notes): $rp_out"
  grep -q 'EARLIER-TOKEN' <<<"$rp_out" && fail "S1450/$name-never-quoted — wait prints the earlier text"
  cmp -s "$RP_RUN/report.md" "$P/note.md" || fail "S1450/$name-report-unchanged — report.md is not the final message"
}

# one text block, then the note as its own assistant message
: >"$P/one-block.jsonl"
rp_ev "$P/one-block.jsonl" assistant msg_1 "$P/report.md"
rp_ev "$P/one-block.jsonl" assistant msg_2 "$P/note.md"
arm one-block

# two events of one message id: joined in stream order with nothing between
: >"$P/two-events.jsonl"
rp_ev "$P/two-events.jsonl" assistant msg_1 "$P/head.md"
rp_ev "$P/two-events.jsonl" assistant msg_1 "$P/tail.md"
rp_ev "$P/two-events.jsonl" assistant msg_2 "$P/note.md"
arm two-events

# two text blocks in one event
: >"$P/two-blocks.jsonl"
rp_ev "$P/two-blocks.jsonl" assistant msg_1 "$P/head.md" "$P/tail.md"
arm two-blocks

test_done
