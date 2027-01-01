#!/usr/bin/env bash
# S1453 — with the note, `post` before and after `wait` still refuses without a `gh` call, `report.md` stays the final message, and the earlier text stays in the stream only (#1236; AC3)
# Covers: F75
#
# Seam: `role-process.sh post <run>` and `wait <run>` on runs of a stub
# `claude` and a stub `codex` whose stream holds an earlier marker-first text
# before the final note; the stub `gh` log and the run directory's files.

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
printf 'My background watch stopped at its time limit; nothing else to report.\n' >"$P/note.md"

refused() { # <tag>: post refuses the marker state and makes no gh call, and report.md is the note
  local tag="$1"
  : >"$RP/log/gh.log"
  rp_run post "$RP_RUN"
  [ "$rp_st" = 1 ] || fail "S1453/$tag-exit — post exited $rp_st, expected 1: $rp_all"
  grep -q "failed reason=marker" <<<"$rp_all" || fail "S1453/$tag-reason — the refusal does not name the state: $rp_all"
  [ ! -s "$RP/log/gh.log" ] || fail "S1453/$tag-no-gh — post called gh: $(head -n 1 "$RP/log/gh.log")"
  [ ! -e "$RP/state/comments.log" ] || fail "S1453/$tag-no-comment — a comment was posted"
  [ ! -e "$RP_RUN/posted" ] || fail "S1453/$tag-not-posted — the run carries a posted/ entry"
  cmp -s "$RP_RUN/report.md" "$P/note.md" || fail "S1453/$tag-report-unchanged — report.md is not the final message"
}

for runtime in claude codex; do
  model="$RP_CLAUDE_MODEL"
  [ "$runtime" = codex ] && model="$RP_CODEX_MODEL"
  printf '%s\n## QA report\n\nEARLIER-TOKEN-%s\n' "$(rp_marker_line QA "$model")" "$runtime" >"$P/report-$runtime.md"
  : >"$P/$runtime.jsonl"
  if [ "$runtime" = codex ]; then
    rp_ev "$P/$runtime.jsonl" codex item.completed agent_message "$P/report-$runtime.md"
    rp_ev "$P/$runtime.jsonl" codex item.completed agent_message "$P/note.md"
  else
    rp_ev "$P/$runtime.jsonl" result "$P/report-$runtime.md"
  fi
  rp_env_set "STUB_EVENTS=$P/$runtime.jsonl"
  rp_env_set "STUB_RESULT=$P/note.md"
  rp_launch QA "$runtime" "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"

  refused "$runtime-before-wait"
  before="$(rp_snap "$RP_RUN")"
  rp_wait "$RP_RUN"
  [ "$rp_l1" = "failed reason=marker" ] || fail "S1453/$runtime-state — line 1 is '$rp_l1', expected 'failed reason=marker'"
  line="$(rp_note_line "$RP_RUN" "$P/report-$runtime.md")"
  grep -qxF -- "$line" <<<"$rp_rest" || fail "S1453/$runtime-note — wait does not print the note '$line': $rp_out"
  [ "$(rp_snap "$RP_RUN")" = "$before" ] || fail "S1453/$runtime-wait-writes-nothing — wait changed files in the run directory"
  holders="$(cd "$RP_RUN" && grep -rl "EARLIER-TOKEN-$runtime" . | tr '\n' ' ')"
  [ "$holders" = "./stream.jsonl " ] || fail "S1453/$runtime-earlier-text-only-in-stream — the earlier text is in: ${holders:-nothing}"
  refused "$runtime-after-wait"
done

test_done
