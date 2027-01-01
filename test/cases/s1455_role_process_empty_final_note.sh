#!/usr/bin/env bash
# S1455 — an empty or absent final message keeps `failed reason=no-report` and still names the earlier report (#1236; AC1, AC2)
# Covers: F75
#
# Seam: `role-process.sh wait <run>` and `post <run>` on runs whose stream
# holds a marker-first text and whose final message is empty (Claude: an empty
# or no `result`; Codex: an empty -o file).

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
printf '%s\n## QA report\n\nEARLIER-TOKEN-F\n' "$(rp_marker_line QA "$RP_CLAUDE_MODEL")" >"$P/report.md"
: >"$P/empty.md"

arm() { # <runtime> <name> <final-message-file or empty for none>: with $P/<name>.jsonl
  local runtime="$1" name="$2" final="$3" line
  rp_env_set "STUB_EVENTS=$P/$name.jsonl"
  rp_env_del STUB_RESULT
  [ -z "$final" ] || rp_env_set "STUB_RESULT=$final"
  rp_launch QA "$runtime" "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  rp_wait "$RP_RUN"
  grep -q 'EARLIER-TOKEN-F' "$RP_RUN/stream.jsonl" || fail "S1455/$name-fixture — the planted report is not in the stream"
  [ ! -s "$RP_RUN/report.md" ] || fail "S1455/$name-report-empty — report.md is not empty or absent"
  [ "$rp_l1" = "failed reason=no-report" ] || fail "S1455/$name-state — line 1 is '$rp_l1', expected 'failed reason=no-report'"
  line="$(rp_note_line "$RP_RUN" "$P/report.md")"
  grep -qxF -- "$line" <<<"$rp_rest" || fail "S1455/$name-note — wait does not print the note '$line': $rp_out"
  [ "$(rp_notes)" = 1 ] || fail "S1455/$name-one-note — expected exactly one line about an earlier text, got $(rp_notes): $rp_out"
  : >"$RP/log/gh.log"
  rp_run post "$RP_RUN"
  [ "$rp_st" = 1 ] || fail "S1455/$name-post-refuses — post exited $rp_st: $rp_all"
  [ ! -s "$RP/log/gh.log" ] || fail "S1455/$name-post-no-gh — post called gh: $(head -n 1 "$RP/log/gh.log")"
}

: >"$P/c-empty-result.jsonl"
rp_ev "$P/c-empty-result.jsonl" assistant msg_1 "$P/report.md"
arm claude c-empty-result "$P/empty.md"

: >"$P/c-no-result.jsonl"
rp_ev "$P/c-no-result.jsonl" assistant msg_1 "$P/report.md"
arm claude c-no-result ""

: >"$P/c-report-then-empty-result.jsonl"
rp_ev "$P/c-report-then-empty-result.jsonl" result "$P/report.md"
arm claude c-report-then-empty-result "$P/empty.md"

: >"$P/x-empty-o.jsonl"
rp_ev "$P/x-empty-o.jsonl" codex item.completed agent_message "$P/report.md"
arm codex x-empty-o "$P/empty.md"

test_done
