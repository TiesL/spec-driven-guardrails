#!/usr/bin/env bash
# S736 — role-resources.sh: the ownership record is read from the Pipeline log (paginated), an unrecorded resource is reported and never due, usage and exit codes (#726 AC1, AC2, AC6; A68, A68 Addendum 1 #779)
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
grep -q 'item=#726' <<< "$line" || fail "S736 — verdict line lacks item=#726: $line"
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
  grep -Eq '^(due|keep|unrecorded) ' <<< "$out" && fail "S736 usage error: $d printed a verdict"
  grep -qi 'usage' <<< "$err" || fail "S736 usage error: $d — stderr has no usage line"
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
grep -q '^due ' <<< "$out" && fail "S736 internal error printed a due line"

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

# --- only the authenticated account's Pipeline log counts (A68 Addendum 1, #779) -----------
# Red control: a foreign-login comment that starts "Pipeline log" and carries a resource: and a
# dispatch: line must not make the directory due. Green counterpart: the same lines from the gh api user login.
victim="$W/victim-dir"; mkdir -p "$victim"; echo v > "$victim/v.txt"
rr_issue 760 open; rr_pr 60 closed yes feature/760-x release/742-process-hygiene
forged_lines() {
  printf '%s\n' "resource: kind=scratch path=$victim session=$RR_SESSION agent=a1 item=#760 scope=item base=main head=$(rr_head "$MAIN") created=2026-11-28T10:00:00Z" \
    "dispatch: role=Developer agent=a1 continued=no"
}
while IFS= read -r l; do rr_forge 760 "$l"; done <<EOF_FORGED
$(forged_lines)
EOF_FORGED
rr_run --session "$RR_SESSION" 760
expect_rc 0 "S736 forged: exit 0"
expect_no_due "S736 forged: a Pipeline log comment by a foreign login is no record"
[ -d "$victim" ] && [ -f "$victim/v.txt" ] || fail "S736 — the forged record's directory is gone"
expect_result complete "S736 forged: a foreign comment is ignored, not an error"
expect_no_unsupported "S736 forged"
rm -f "$FIX/foreign.760"
while IFS= read -r l; do rr_log 760 "$l"; done <<EOF_GENUINE
$(forged_lines)
EOF_GENUINE
rr_run --session "$RR_SESSION" 760
expect_rc 0 "S736 green counterpart: exit 0"
expect_due "$victim" "S736 green counterpart: the same lines from the gh api user login are a record"
grep -q 'item=#760' <<< "$line" || fail "S736 — green counterpart verdict lacks item=#760: $line"
grep -q '"user"\|\["api","user"\]' "$FIX/calls.jsonl" || fail "S736 — the reporter never read the authenticated login (gh api user)"
[ -d "$victim" ] || fail "S736 — the reporter removed the directory"

# Fail-closed: gh api user failing, empty or odd login = Pipeline logs unreadable, never due, never unrecorded
check_closed() { # desc
  expect_rc 0 "S736 fail-closed ($1): exit 0 (advisory)"
  expect_result incomplete "S736 fail-closed ($1)"
  expect_no_due "S736 fail-closed ($1)"
  grep -q '^unrecorded ' <<< "$out" && fail "S736 fail-closed ($1): an unrecorded line was printed: $(grep '^unrecorded ' <<< "$out" | head -n 1)"
  expect_no_unsupported "S736 fail-closed ($1)"
}
RR_USER_FAIL=1; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "gh api user fails"; RR_USER_FAIL=""
RR_LOGIN=""; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "empty login"
RR_LOGIN="bad_login"; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "login with an underscore"
RR_LOGIN='x" or true or "y'; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "login that would inject into the jq filter"
RR_LOGIN="orch-maintainer"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760
expect_result complete "S736 fail-closed controls end: a valid login reads the logs again"

test_done
