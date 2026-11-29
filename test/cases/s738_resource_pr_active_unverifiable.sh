#!/usr/bin/env bash
# S738 — role-resources.sh open-pr, active-session evidence (lsof cwd, lock, foreign owner) and unverifiable checks: positive and negative cases; a check that cannot run keeps and makes the result incomplete (#726 AC2; A68 checks 4, 6, 7; D9; A68 Addendum 1 #779)
# Covers: F78
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
[ -x "$RR_SCRIPT" ] || fail "S738 — role-resources.sh is missing or not executable at the repository root"

# --- open-pr (check 4) -----------------------------------------------------------
rr_issue 811 open; rr_issue 812 open; rr_issue 813 open
rr_pr 11 closed yes feature/811-x release/742-process-hygiene
rr_pr 12 closed yes feature/812-x release/742-process-hygiene
rr_pr 13 closed yes feature/813-x release/742-process-hygiene
rr_pr 14 open no topic/extra main                 # open PR on a local branch of clone "branch-pr"
rr_pr 15 open no fix/811-again main               # open PR for the same issue, any clone of #811
rr_pr 16 closed no topic/old main                 # closed PR on a local branch: no open-pr
branch_pr="$(rr_clone branch-pr)"; "$G" -C "$branch_pr" branch topic/extra
issue_pr="$(rr_clone issue-pr)"
branch_closed="$(rr_clone branch-closed)"; "$G" -C "$branch_closed" branch topic/old
branch_none="$(rr_clone branch-none)"
rr_record 812 clone "$branch_pr" item
rr_record 811 clone "$issue_pr" item
rr_record 812 clone "$branch_closed" item
rr_record 813 clone "$branch_none" item

# --- active (check 6) -------------------------------------------------------------
rr_issue 821 open; rr_pr 21 closed yes feature/821-x release/742-process-hygiene
cwd_hit="$(rr_clone act-two)"            # a process works inside it
cwd_prefix="$(rr_clone act)"             # path is a string prefix of cwd_hit's path, but cwd_hit is not inside it
locked="$(rr_clone locked)"; : > "$locked/.git/index.lock"
foreign="$(rr_clone foreign)"
quiet="$(rr_clone quiet)"
scratch_hit="$W/notes-scratch"; mkdir -p "$scratch_hit"; echo n > "$scratch_hit/n.txt"
scratch_quiet="$W/notes-quiet"; mkdir -p "$scratch_quiet"; echo n > "$scratch_quiet/n.txt"
for p in "$cwd_hit" "$cwd_prefix" "$locked" "$quiet"; do rr_record 821 clone "$p" item; done
rr_record 821 clone "$foreign" item S-other agent=a-77
rr_record 821 scratch "$scratch_hit" item
rr_record 821 scratch "$scratch_quiet" item

RR_LSOF_MODE=hit; export RR_LSOF_MODE
RR_LSOF_HIT="$cwd_hit/sub"; export RR_LSOF_HIT
RR_LSOF_DECOY="$scratch_hit/inner"; export RR_LSOF_DECOY
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 811 812 813 821
expect_rc 0 "S738"
expect_result complete "S738 all checks could run"
expect_no_unsupported "S738"

expect_keep "$branch_pr" open-pr "S738 open-pr positive: open PR whose head is a local branch of the clone"
expect_keep "$issue_pr" open-pr "S738 open-pr positive: open fix/<issue>-* PR for the item"
expect_due "$branch_closed" "S738 open-pr negative: the only PR on the local branch is closed"
expect_due "$branch_none" "S738 open-pr negative: no open PR for the clone or its issue"

expect_keep "$cwd_hit" active "S738 active positive: process working directory below the path (lsof)"
expect_due "$cwd_prefix" "S738 active negative: a working directory under a sibling that shares the path prefix is not evidence"
expect_keep "$locked" active "S738 active positive: index.lock under the git directory"
expect_keep "$foreign" active "S738 active positive: owner session is not the current one and no return of its agent is logged (D9)"
grep -q 'owner-unverified' <<< "$(rr_reasons "$line")" || grep -q 'owner-unverified' <<< "$line" || fail "S738 — foreign owner keep names no owner-unverified reason: $line"
expect_due "$quiet" "S738 active negative: no process, no lock, owner is the current session"
expect_keep "$scratch_hit" active "S738 active positive: lsof cwd inside a scratch directory"
expect_due "$scratch_quiet" "S738 active negative: scratch directory with no evidence"
grep -q 'cwd' "$FIX/lsof-calls.txt" || fail "S738 — lsof was not asked for working directories (-d cwd)"
grep -Eq -- '-a' "$FIX/lsof-calls.txt" || fail "S738 — lsof was not called with -a (AND the selections)"

# --- unverifiable (check 7): every case keeps, never due, result=incomplete -------------
unset RR_LSOF_HIT RR_LSOF_DECOY; RR_LSOF_MODE=other; export RR_LSOF_MODE
check_incomplete() { # desc token paths...
  local d="$1" tok="$2" p; shift 2
  expect_rc 0 "S738 $d: exit 0 (advisory)"
  expect_result incomplete "S738 $d"
  expect_no_due "S738 $d"
  for p in "$@"; do expect_keep "$p" "$tok" "S738 $d: $p"; done
}
rr_run --path "$(rr_path_without lsof)" --session "$RR_SESSION" --scan "$SCRATCH" 821
check_incomplete "lsof absent" unverifiable "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=fail; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
check_incomplete "lsof fails" unverifiable "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=other; export RR_LSOF_MODE
RR_FAILURE=pulls
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
check_incomplete "PR read fails (log readable)" unverifiable "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_FAILURE=""
# a recorded clone whose repository cannot be read by git
broken="$(rr_clone broken)"; rr_record 821 clone "$broken" item
printf 'garbage\n' > "$broken/.git/HEAD"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
expect_keep "$broken" unverifiable "S738 unverifiable positive: git cannot read the recorded clone"
expect_result incomplete "S738 unreadable clone makes the result incomplete"
expect_due "$quiet" "S738 unverifiable negative: one unreadable resource does not hide a verified one"
rm -rf "$broken"; : > "$FIX/lines.821"
for p in "$cwd_hit" "$cwd_prefix" "$locked" "$quiet"; do rr_record 821 clone "$p" item; done
# origin unreachable: ls-remote cannot run
mv "$ORIGIN" "$W/origin.gone"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
mv "$W/origin.gone" "$ORIGIN"
check_incomplete "origin unreachable" unverifiable "$quiet" "$cwd_prefix"

# --- owner evidence only from the authenticated account's dispatch: line (A68 Addendum 1, #779) ----
rr_issue 822 open; rr_pr 22 closed yes feature/822-x release/742-process-hygiene
forged_ret="$(rr_clone forged-return)"; rr_record 822 clone "$forged_ret" item S-other a-88
rr_forge 822 "dispatch: role=Developer agent=a-88 continued=no"
real_ret="$(rr_clone real-return)"; rr_record 822 clone "$real_ret" item S-other a-89
rr_log 822 "dispatch: role=Developer agent=a-89 continued=no"
RR_LSOF_MODE=other; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 822
expect_result complete "S738 forged dispatch: world readable"
expect_keep "$forged_ret" active "S738 a dispatch: line by a foreign login does not verify the owner"
grep -q 'owner-unverified' <<< "$line" || fail "S738 — forged dispatch: no owner-unverified reason: $line"
expect_due "$real_ret" "S738 green counterpart: the same dispatch: line from the gh api user login verifies the owner"

test_done
