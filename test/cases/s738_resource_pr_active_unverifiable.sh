#!/usr/bin/env bash
# S738 — role-resources.sh open-pr, active-session evidence (lsof cwd, lock, foreign owner) and unverifiable checks: positive and negative cases; a check that cannot run, an lsof that exits non-zero or an agent without a returned size keeps and makes the result incomplete (#726 AC2; A68 checks 4, 6, 7; D9; A68 Addendum 1 #779; A68 Addendum 2 #787 AC2, AC4)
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
rr_record 821 clone "$foreign" item S-other a-77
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
# #787 AC2: a listing that is printed but ends in a non-zero exit is as unreadable as no listing
RR_LSOF_MODE=partial; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
check_incomplete "lsof prints a listing and exits 1" unverifiable:lsof "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=other; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
expect_result complete "S738 lsof exits 0 with a listing: the same world is complete again (green counterpart)"
expect_due "$quiet" "S738 lsof exits 0 with a listing: the quiet clone is due again (green counterpart)"
expect_due "$scratch_quiet" "S738 lsof exits 0 with a listing: the quiet scratch directory is due again (green counterpart)"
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
expect_keep "$quiet" unverifiable:run "S738 F: a verified resource in the same run is held, never due, while the run is incomplete"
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
rr_forge 822 "$(rr_dispatch a-88)"
real_ret="$(rr_clone real-return)"; rr_record 822 clone "$real_ret" item S-other a-89
rr_log 822 "$(rr_dispatch a-89)"
RR_LSOF_MODE=other; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 822
expect_result complete "S738 forged dispatch: world readable"
expect_keep "$forged_ret" active "S738 a dispatch: line by a foreign login does not verify the owner"
grep -q 'owner-unverified' <<< "$line" || fail "S738 — forged dispatch: no owner-unverified reason: $line"
expect_due "$real_ret" "S738 green counterpart: the same dispatch: line from the gh api user login verifies the owner"

# --- "returned" needs the reported size, not a line written at dispatch (A68 Addendum 2, #787 AC4) ---------
# OR22: one line per dispatch, written at dispatch; the size (tokens=, tools=) is the dispatch result and exists
# only after the agent returned. A dispatch line without both size words leaves the owner unverified.
rr_issue 823 open; rr_pr 23 closed yes feature/823-x release/742-process-hygiene
mkagent() { # name agent [kind] -> record for a foreign session's resource in $p
  if [ "${3:-clone}" = scratch ]; then p="$W/own-$1"; mkdir -p "$p"; rr_record 823 scratch "$p" item S-other "$2"
  else p="$(rr_clone "own-$1")"; rr_record 823 clone "$p" item S-other "$2"; fi
}
mkagent atdispatch a-90;   a90="$p"
mkagent full a-91;         a91="$p"
mkagent tokonly a-92;      a92="$p"
mkagent toolsonly a-93;    a93="$p"
mkagent badsize a-94;      a94="$p"
mkagent substring a-95;    a95="$p"
mkagent scratch-at a-96 scratch; a96="$p"
mkagent scratch-full a-97 scratch; a97="$p"
rr_log 823 "dispatch: role=Developer agent=a-90 continued=no"
rr_log 823 "$(rr_dispatch a-91)"
rr_log 823 "dispatch: agent=a-92 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k"
rr_log 823 "dispatch: agent=a-93 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tools=12"
rr_log 823 "dispatch: agent=a-94 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=lots tools=x"
rr_log 823 "dispatch: xagent=a-95 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k tools=12"
rr_log 823 "dispatch: role=Developer agent=a-96 continued=no"
rr_log 823 "$(rr_dispatch a-97)"
# the control that agent=<regex> must not match any dispatch line: the record is rejected, the full line of another agent does not count
rr_issue 1823 open; mkdir -p "$W/own-regex"; rr_record 1823 scratch "$W/own-regex" item S-other '.*'   # F (amendment 4): the rejected record sits in its own issue, so the due controls run complete
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 823
expect_rc 0 "S738 AC4"
expect_result complete "S738 AC4 run"
expect_keep "$a90" active "S738 AC4 red pair: a dispatch line without tokens= and tools= does not prove the agent returned"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — at-dispatch line: no owner-unverified reason: $line"
expect_due "$a91" "S738 AC4 green pair: the full OR22 line with tokens=40k tools=12 verifies the owner"
expect_keep "$a92" active "S738 AC4 tokens= without tools= is not the reported size"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — tokens only: no owner-unverified reason: $line"
expect_keep "$a93" active "S738 AC4 tools= without tokens= is not the reported size"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — tools only: no owner-unverified reason: $line"
expect_keep "$a94" active "S738 AC4 tokens= and tools= with non-numeric values are not the reported size"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — non-numeric size: no owner-unverified reason: $line"
expect_keep "$a95" active "S738 AC4 xagent=a-95 is not the word agent=a-95, even with the size words"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — substring agent: no owner-unverified reason: $line"
expect_keep "$a96" active "S738 AC4 scratch directory: a dispatch line without the size does not prove the return"
grep -q 'owner-unverified' <<< "$line" || fail "S738 AC4 — scratch at-dispatch: no owner-unverified reason: $line"
expect_due "$a97" "S738 AC4 scratch directory: the full OR22 line verifies the owner"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 823 1823
expect_rejected "$W/own-regex" "S738 AC4 control: agent=.* is no agent id and matches no dispatch line"

# --- A68 Addendum 2, amendment 1 (#787 C2): a failing open-PR lookup is unverifiable, not "no open PR" -------------------
# The fake awk exits 2 with no output for the program that tests $2=="open" and runs the real awk otherwise.
# At 091c329 the failure reads as "no open PR" and the clone is due.
rr_issue 824 open; rr_pr 24 closed yes feature/824-x release/742-process-hygiene; rr_pr 25 open no feature/824-y release/742-process-hygiene
pr_open="$(rr_clone pr-open-awk)"; rr_record 824 clone "$pr_open" item
RR_LSOF_MODE=other; export RR_LSOF_MODE
RR_AWK_MODE=open-pr; export RR_AWK_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 824
unset RR_AWK_MODE
expect_rc 0 "S738 C2 open_pr_for"
expect_keep "$pr_open" unverifiable:pulls "S738 C2 the open-PR lookup fails: the clone is kept as unverifiable:pulls, never due"
expect_result incomplete "S738 C2 the open-PR lookup fails: the result is incomplete"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 824
expect_keep "$pr_open" open-pr "S738 C2 green counterpart: with a working awk the same clone is kept for its open PR"
rr_has_reason "$line" unverifiable:pulls && fail "S738 C2 green counterpart: unverifiable:pulls must be absent: $line"

# --- A68 Addendum 2, amendment 1 (#787 C3): one trailing CR on a dispatch line (the size edited in the browser) ----------
# OR22 has the orchestrator edit tokens= and tools= into the dispatch line after return; a log edited in the browser
# ends its lines in CR. At 091c329 `tools=12<CR>` is not a size word, so the owner stays unverified.
CR=$'\r'
rr_issue 825 open; rr_pr 26 closed yes feature/825-x release/742-process-hygiene
mkagent2() { p="$(rr_clone "cr-$1")"; rr_record 825 clone "$p" item S-other "$2"; }
mkagent2 one a-100;   c1="$p"
mkagent2 two a-101;   c2="$p"
mkagent2 mid a-102;   c3="$p"
mkagent2 plain a-103; c4="$p"
rr_log 825 "$(rr_dispatch a-100)$CR"
rr_log 825 "$(rr_dispatch a-101)$CR$CR"
rr_log 825 "dispatch: agent=a-102 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k${CR} tools=12"
rr_log 825 "$(rr_dispatch a-103)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 825
expect_rc 0 "S738 C3"
expect_due "$c1" "S738 C3 a dispatch line ending in one CR proves the return like the same line without it"
expect_due "$c4" "S738 C3 green counterpart: the same dispatch line without CR verifies the owner"
expect_keep "$c2" active "S738 C3 control: a dispatch line ending in two CRs is still not a reported size"
grep -q 'owner-unverified' <<< "$line" || fail "S738 C3 — two CRs: no owner-unverified reason: $line"
expect_keep "$c3" active "S738 C3 control: a CR in the middle of a dispatch line is still not a reported size"
grep -q 'owner-unverified' <<< "$line" || fail "S738 C3 — mid-line CR: no owner-unverified reason: $line"

# --- A68 Addendum 2, amendment 2 (#787 E3): a failing `for-each-ref` is unverifiable, not "no branches" ----------------------
# The fake git exits 1 for `for-each-ref`. At 0120097 the clone has no branches to match, so it is due although its branch
# has an open PR; green: kept as unverifiable:git, with a working git kept for open-pr.
rr_issue 826 open; rr_pr 27 closed yes feature/826-x release/742-process-hygiene; rr_pr 28 open no wip/826-y main
fer="$(rr_clone fer-open-pr)"; "$G" -C "$fer" branch wip/826-y
rr_record 826 clone "$fer" item
RR_LSOF_MODE=other; export RR_LSOF_MODE
RR_GIT_MODE=reffail; export RR_GIT_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 826
unset RR_GIT_MODE
expect_rc 0 "S738 E3 for-each-ref"
expect_keep "$fer" unverifiable:git "S738 E3 the branch listing fails: the clone is kept as unverifiable:git, never due"
expect_result incomplete "S738 E3 the branch listing fails: the result is incomplete"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 826
expect_keep "$fer" open-pr "S738 E3 green counterpart: with a working git the same clone is kept for its open PR"
rr_has_reason "$line" unverifiable:git && fail "S738 E3 green counterpart: unverifiable:git must be absent: $line"

test_done
