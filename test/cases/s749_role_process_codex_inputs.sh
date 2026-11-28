#!/usr/bin/env bash
# S749 — A Codex child gets its inputs as files, from read-only gh calls, and a failed export starts nothing (#716; AC8)
# Covers: F75
#
# Seam: `role-process.sh launch --runtime codex` with the stub `gh` (canned
# issue and PR data with unique tokens, failure modes selected by GH_FAIL) and
# the stub `codex`; the gh call log is the read-only witness (S747's planted
# write proves the witness is not vacuous). A Claude launch makes no gh call.
# Red on this head: role-process.sh does not exist.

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

inputs_text() { # <run>: every file under inputs/ concatenated
  [ -d "$1/inputs" ] && cat "$1"/inputs/* 2>/dev/null
}

# --- issue target ----------------------------------------------------------------------------------------------------
rp_env_set "STUB_HOLD=$RP/hold-release"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S749/issue-launch-exit — launch exited $rp_st: $rp_all"
[ -d "$RP_RUN/inputs" ] || fail "S749/issue-inputs-dir — no inputs/ in the run directory"
t="$(inputs_text "$RP_RUN")"
grep -q "ISSUE-BODY-TOKEN-$RP_WORK_ITEM" <<<"$t" || fail "S749/issue-body-exported — the issue body is not in inputs/"
grep -q "ISSUE-COMMENT-TOKEN-$RP_WORK_ITEM" <<<"$t" || fail "S749/issue-comments-exported — the issue comments are not in inputs/"
rp_until 10 rp_have_codex_call 1
[ -d "$RP_RUN/inputs" ] && [ ! -e "$RP_RUN/exit" ] || fail "S749/export-before-child — inputs/ is not there while the child is still running"
if [ -f "$RP/stub/codex.1.stdin" ]; then
  grep -qF -- "$RP_RUN/inputs" "$RP/stub/codex.1.stdin" || fail "S749/brief-names-the-input-files — the prompt does not name the absolute inputs/ path"
  [ "$(grep -c '^ROLE SESSION:' "$RP/stub/codex.1.stdin")" = 1 ] || fail "S749/appended-block-no-role-line — the appended block adds a ROLE SESSION line"
else
  fail "S749/codex-stdin-recorded — no stdin recorded"
fi
w="$(rp_gh_witness 0)"
[ -z "$w" ] || fail "S749/issue-export-read-only — gh calls outside the read-only set: $w"
grep -q "^issue	view	$RP_WORK_ITEM" "$RP/log/gh.log" || fail "S749/issue-view-called — no 'gh issue view $RP_WORK_ITEM' call"
: >"$RP/hold-release"
rp_until 20 test -e "$RP_RUN/exit"
rp_env_del STUB_HOLD

# --- PR target ---------------------------------------------------------------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CODEX_MODEL")"
rp_launch Reviewer codex "pr:42"
[ "$rp_st" = 0 ] || fail "S749/pr-launch-exit — launch exited $rp_st: $rp_all"
t="$(inputs_text "$RP_RUN")"
for tok in "PR-BODY-TOKEN-42" "PR-COMMENT-TOKEN-42" "PR-DIFF-TOKEN-42" "ISSUE-BODY-TOKEN-$RP_WORK_ITEM"; do
  grep -q "$tok" <<<"$t" || fail "S749/pr-exported-$tok — $tok is not in inputs/"
done
w="$(rp_gh_witness 0)"
[ -z "$w" ] || fail "S749/pr-export-read-only — gh calls outside the read-only set: $w"
grep -q "^pr	diff	42" "$RP/log/gh.log" || fail "S749/pr-diff-called — no 'gh pr diff 42' call"
rp_until 20 test -e "$RP_RUN/exit"

# --- a Claude launch needs none -----------------------------------------------------------------------------------------------
rp_reset_logs
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
[ ! -s "$RP/log/gh.log" ] && [ -f "$RP_RUN/prompt.md" ] || fail "S749/claude-no-gh — a Claude launch made a gh call or no run exists: $(cat "$RP/log/gh.log")"

# --- failures: refuse, name the call, start nothing, leave no run directory ---------------------------------------------------
failing() { # <name> <GH_FAIL value> <target> <call words>
  local name="$1" mode="$2" target="$3" words="$4" before_codex
  rp_reset_logs
  rm -rf "$RP_PROJ/.git/sdg-runs"
  rp_env_set "GH_FAIL=$mode"
  before_codex="$(rp_codex_calls)"
  rp_launch Reviewer codex "$target"
  rp_env_del GH_FAIL
  [ "$rp_st" = 1 ] || fail "S749/$name-exit — a failed export must refuse with exit 1, got $rp_st ($rp_all)"
  grep -qiF -- "$words" <<<"$rp_all" || fail "S749/$name-names-the-call — the message does not name '$words': $rp_all"
  [ "$(rp_codex_calls)" = "$before_codex" ] || fail "S749/$name-nothing-started — the Codex child started after a failed export"
  [ "$(rp_run_dirs)" = 0 ] || fail "S749/$name-no-run-dir — a run directory remains after a failed export"
}
failing issue-view-fails issue-view "pr:42" "issue view"
failing pr-view-fails pr-view "pr:42" "pr view"
failing pr-diff-fails pr-diff "pr:42" "pr diff"
rp_env_set "GH_FAIL=issue-view"
rp_reset_logs
rm -rf "$RP_PROJ/.git/sdg-runs"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_env_del GH_FAIL
[ "$rp_st" = 1 ] && [ "$(rp_run_dirs)" = 0 ] || fail "S749/issue-target-export-fails — a failed issue export for an issue target did not refuse cleanly (exit $rp_st)"

test_done
