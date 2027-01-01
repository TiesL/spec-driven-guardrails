#!/usr/bin/env bash
# S1449 — `wait` names an earlier marker-first `result` of a Claude run, and the last one when several pass (#1236; AC1)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` on runs made by `launch` with a stub
# `claude` whose stream holds the events of STUB_EVENTS before its closing
# `result` (STUB_RESULT, the final message). The stub shows what the launcher
# does with a given stream, not what the CLI emits (A187 D4). The expected
# line is A187 D1's, built in the fixture from the event's bytes.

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
printf '%s\n## QA report\n\nEARLIER-TOKEN-A, caf\303\251 and \342\200\224 stay.\n' "$MARK" >"$P/report-a.md"
printf '%s\n## QA report\n\nEARLIER-TOKEN-B, the later of the two.\n' "$MARK" >"$P/report-b.md"
printf 'My background watch stopped at its time limit; nothing else to report.\n' >"$P/note.md"
rp_env_set "STUB_RESULT=$P/note.md"

# arm <name> <expected-candidate-file> : launches with $P/<name>.jsonl and checks state, line and report.md.
arm() {
  local name="$1" want="$2" line
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  grep -q 'EARLIER-TOKEN' "$RP_RUN/stream.jsonl" || fail "S1449/$name-fixture — the planted report is not in the stream"
  [ "$rp_l1" = "failed reason=marker" ] || fail "S1449/$name-state — line 1 is '$rp_l1', expected 'failed reason=marker'"
  line="$(rp_note_line "$RP_RUN" "$want")"
  grep -qxF -- "$line" <<<"$rp_rest" || fail "S1449/$name-note — wait does not print the note '$line': $rp_out"
  [ "$(rp_notes)" = 1 ] || fail "S1449/$name-one-note — expected exactly one line about an earlier text, got $(rp_notes): $rp_out"
  grep -q 'EARLIER-TOKEN' <<<"$rp_out" && fail "S1449/$name-never-quoted — wait prints the earlier text"
  cmp -s "$RP_RUN/report.md" "$P/note.md" || fail "S1449/$name-report-unchanged — report.md is not the final message"
}

# two `result` events: the earlier one holds the report
: >"$P/two-results.jsonl"
rp_ev "$P/two-results.jsonl" result "$P/report-a.md"
arm two-results "$P/report-a.md"

# several candidates: the last one in stream order is named, whichever shape it has
: >"$P/last-is-assistant.jsonl"
rp_ev "$P/last-is-assistant.jsonl" result "$P/report-a.md"
rp_ev "$P/last-is-assistant.jsonl" assistant msg_b "$P/report-b.md"
arm last-is-assistant "$P/report-b.md"

: >"$P/last-is-result.jsonl"
rp_ev "$P/last-is-result.jsonl" assistant msg_a "$P/report-a.md"
rp_ev "$P/last-is-result.jsonl" result "$P/report-b.md"
arm last-is-result "$P/report-b.md"

test_done
