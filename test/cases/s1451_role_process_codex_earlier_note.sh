#!/usr/bin/env bash
# S1451 — `wait` names an earlier marker-first `agent_message` of a Codex run (#1236; AC1)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` on runs made by `launch --runtime codex`
# with a stub `codex` that writes the final message to its -o file and prints
# the events of STUB_EVENTS. The event shape is inferred, not observed on a
# Codex CLI (A187 D4).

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
MARK="$(rp_marker_line QA "$RP_CODEX_MODEL")"
printf '%s\n## QA report\n\nEARLIER-TOKEN-D, caf\303\251 stays.\n' "$MARK" >"$P/report-a.md"
printf '%s\n## QA report\n\nEARLIER-TOKEN-E, the later of the two.\n' "$MARK" >"$P/report-b.md"
printf 'My background watch stopped at its time limit; nothing else to report.\n' >"$P/note.md"
rp_env_set "STUB_RESULT=$P/note.md"

arm() { # <name> <expected-candidate-file>
  local name="$1" want="$2" line
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  rp_launch QA codex "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  grep -q 'EARLIER-TOKEN' "$RP_RUN/stream.jsonl" || fail "S1451/$name-fixture — the planted report is not in the stream"
  [ "$rp_l1" = "failed reason=marker" ] || fail "S1451/$name-state — line 1 is '$rp_l1', expected 'failed reason=marker'"
  line="$(rp_note_line "$RP_RUN" "$want")"
  grep -qxF -- "$line" <<<"$rp_rest" || fail "S1451/$name-note — wait does not print the note '$line': $rp_out"
  [ "$(rp_notes)" = 1 ] || fail "S1451/$name-one-note — expected exactly one line about an earlier text, got $(rp_notes): $rp_out"
  grep -q 'EARLIER-TOKEN' <<<"$rp_out" && fail "S1451/$name-never-quoted — wait prints the earlier text"
  cmp -s "$RP_RUN/report.md" "$P/note.md" || fail "S1451/$name-report-unchanged — report.md is not the -o file"
}

: >"$P/one.jsonl"
rp_ev "$P/one.jsonl" codex item.completed agent_message "$P/report-a.md"
rp_ev "$P/one.jsonl" codex item.completed agent_message "$P/note.md"
arm one "$P/report-a.md"

: >"$P/two.jsonl"
rp_ev "$P/two.jsonl" codex item.completed agent_message "$P/report-a.md"
rp_ev "$P/two.jsonl" codex item.completed agent_message "$P/report-b.md"
rp_ev "$P/two.jsonl" codex item.completed agent_message "$P/note.md"
arm two "$P/report-b.md"

test_done
