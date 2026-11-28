#!/usr/bin/env bash
# S736 — role-resources.sh: the ownership record is read from the Pipeline log (paginated), an unrecorded resource is reported and never due, usage and exit codes (#726 AC1, AC2, AC6; A68)
# Covers: F78
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init

[ -x "$RR_SCRIPT" ] || fail "S736 — role-resources.sh is missing or not executable at the repository root"

# --- recorded vs unrecorded ----------------------------------------------------
rec="$(rr_clone rec)"; unrec="$(rr_clone unrec)"; decoy="$(rr_clone decoy-comment)"
wt="$W/wts/wt-unrec"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wt" -b wip/726-wt-unrec origin/main 2>/dev/null
rr_record 726 clone "$rec" item
rr_issue 726 open
rr_pr 7 closed yes feature/726-x release/742-process-hygiene   # item merged into the release branch
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 a normal run is advisory (exit 0)"
expect_result complete "S736 a readable world is complete"
expect_due "$rec" "S736 the recorded clone (record on page 2 of a paginated log) is read"
printf '%s' "$line" | grep -q 'item=#726' || fail "S736 — verdict line lacks item=#726: $line"
expect_unrecorded "$unrec" "S736 a clone without a resource: line is unrecorded"
expect_unrecorded "$wt" "S736 a worktree without a resource: line is unrecorded"
expect_unrecorded "$decoy" "S736 a resource: line in a comment that is not the Pipeline log is no record"
expect_no_line "$MAIN" "S736 the main checkout is not a temporary resource"
for p in "$unrec" "$wt" "$decoy"; do
  printf '%s\n' "$out" | grep -E "^due $p( |\$)" >/dev/null && fail "S736 — an unrecorded resource is never due: $p"
done
[ -d "$unrec" ] && [ -d "$wt" ] || fail "S736 — the reporter removed an unrecorded resource"
expect_no_unsupported "S736"

# --- usage errors: exit 2, no verdicts ------------------------------------------
check_usage() { # desc args...
  local d="$1"; shift
  rr_run "$@"
  expect_rc 2 "S736 usage error: $d"
  printf '%s\n' "$out" | grep -Eq '^(due|keep|unrecorded) ' && fail "S736 usage error: $d printed a verdict"
  printf '%s' "$err" | grep -qi 'usage' || fail "S736 usage error: $d — stderr has no usage line"
}
check_usage "no arguments"
check_usage "no --session" 726
check_usage "no issue" --session "$RR_SESSION"
check_usage "non-numeric issue" --session "$RR_SESSION" abc
check_usage "unknown flag" --session "$RR_SESSION" --frobnicate 726
check_usage "--scan without a directory" --session "$RR_SESSION" 726 --scan

# --- internal error: exit 1 (QA proposal: the working directory is no git checkout) ----
mkdir -p "$W/not-a-repo"
rr_run --cwd "$W/not-a-repo" --session "$RR_SESSION" 726
expect_rc 1 "S736 internal error: not run inside a git checkout"
printf '%s\n' "$out" | grep -q '^due ' && fail "S736 internal error printed a due line"

# --- exit 0 stays advisory when it keeps and when it is incomplete -------------------
RR_FAILURE=all; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 gh failure is still exit 0 (advisory)"
expect_result incomplete "S736 gh failure: result=incomplete"
expect_no_due "S736 gh failure"
RR_FAILURE=""
gh_less="$(rr_path_without gh)"
rr_run --path "$gh_less" --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 gh absent is exit 0"
expect_result incomplete "S736 gh absent: result=incomplete"
expect_no_due "S736 gh absent"

test_done
