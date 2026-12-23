#!/usr/bin/env bash
# S738 — role-resources.sh: no activity evidence but the session list decides (no lsof cwd, lock or owner read), a local branch with an open PR is no reason, a recorded clone is not read by Git, and a PR read that cannot be made is unverifiable:pulls and keeps everything (#726 AC2; A68 checks 4, 6, 7; D9; #1065 addendum 10, Decision 143)
# Covers: F78
#
# A108 addendum 10 (#1065, Decision 143, the simple bar; the handoff has the older S736-S742 consumers updated where they assert superseded behavior): the due
# facts are the PR state and the session list alone. So the checks that this case held for the old bar are retired and the arms below say what replaced
# them: an open PR on a local branch of the clone, a process working directory (lsof), an index.lock, an owner that is not this session (with or without a
# logged return of its agent), an unreadable lsof, an unreadable clone and an unreachable origin decide nothing (each is due, red where the current build
# still keeps it for that reason); a PR read that fails or an association that is not exactly one PR still keeps every resource of the item and makes the
# run incomplete; the session list is the one activity evidence (a control per world). The owner and return-size rules of A68 Addendum 1 and Addendum 2
# (AC4, C3), the failing awk and for-each-ref arms and the foreign dispatch line arms are retired with the owner check they exercised: no owner is read.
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
expect_kept() { # path desc -> a keep line (the reason words are not pinned)
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *) ;; *) fail "$2 — expected a keep, got: ${line//"$W"/…}" ;; esac
}

# --- an open PR on a local branch of the clone is no reason (A108 addendum 10: no local open-branch check) -------------------------
rr_issue 811 open; rr_issue 812 open; rr_issue 813 open
rr_pr 11 closed yes feature/811-x release/742-process-hygiene
rr_pr 12 closed yes feature/812-x release/742-process-hygiene
rr_pr 13 closed yes feature/813-x release/742-process-hygiene
rr_pr 14 open no topic/extra main                 # open PR on a local branch of clone "branch-pr": not the item's PR (its head is not feature/812-* or fix/812-*)
rr_pr 15 open no fix/811-again main               # a second PR of item 811 (open): the association with the item is no longer exactly one PR
rr_pr 16 closed no topic/old main                 # closed PR on a local branch: nothing
branch_pr="$(rr_clone branch-pr)"; "$G" -C "$branch_pr" branch topic/extra
issue_pr="$(rr_clone issue-pr)"
branch_closed="$(rr_clone branch-closed)"; "$G" -C "$branch_closed" branch topic/old
branch_none="$(rr_clone branch-none)"
rr_record 812 clone "$branch_pr" item
rr_record 811 clone "$issue_pr" item
rr_record 812 clone "$branch_closed" item
rr_record 813 clone "$branch_none" item

# --- old activity evidence decides nothing; the session list is the one evidence ----------------------------------------------------
rr_issue 821 open; rr_pr 21 closed yes feature/821-x release/742-process-hygiene
cwd_hit="$(rr_clone act-two)"            # lsof will say a process works inside it
cwd_prefix="$(rr_clone act)"             # path is a string prefix of cwd_hit's path, but cwd_hit is not inside it
locked="$(rr_clone locked)"; : > "$locked/.git/index.lock"
foreign="$(rr_clone foreign)"            # recorded by another session whose agent never returned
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
expect_result complete "S738 every read could be made"
expect_no_unsupported "S738"

expect_due "$branch_pr" "S738 (Decision 143) a local branch of the clone with an open PR is no reason: the item's own PR merged, so the clone is due (red now: open-pr)"
expect_kept "$issue_pr" "S738 an open second PR of the item leaves the association not exactly one PR: the clone is kept"
expect_keep_not "$issue_pr" open-pr "S738 (Decision 143) the keep of that clone is not a local open-branch check (red now: open-pr)"
expect_due "$branch_closed" "S738 control, green now: the only PR on the local branch is closed"
expect_due "$branch_none" "S738 control, green now: no open PR for the clone or its issue"

expect_due "$cwd_hit" "S738 (Decision 143) a process working directory below the clone (lsof) is no evidence: only the session list names a session (red now: active)"
expect_due "$cwd_prefix" "S738 control, green now: a working directory under a sibling that shares the path prefix is not evidence"
expect_due "$locked" "S738 (Decision 143) an index.lock under the git directory is no evidence (red now: active)"
expect_due "$foreign" "S738 (Decision 143) the owner is not read: a clone recorded by a session whose agent never returned is due (red now: active:owner-unverified)"
expect_due "$quiet" "S738 control, green now: no process, no lock, owner is the current session"
expect_due "$scratch_hit" "S738 (Decision 143) lsof inside a scratch directory is no evidence (red now: active)"
expect_due "$scratch_quiet" "S738 control, green now: scratch directory with no evidence"
[ ! -s "$FIX/lsof-calls.txt" ] || fail "S738 (Decision 143) — lsof was asked something ($(head -n 1 "$FIX/lsof-calls.txt")): no process is read, the session list is the one activity evidence (red now: lsof is asked for working directories)"

# the session list is the evidence (a control per world): the same folder with a session below it is kept active:session and nothing else changes
mkdir -p "$cwd_hit/sub"   # an empty directory: nothing for Git, but a session's working directory must exist to be matched
rr_session_add "$cwd_hit/sub"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
expect_keep "$cwd_hit" active:session "S738 (Decision 143) a session whose working directory is below the clone keeps it active:session (red now: no session list is read)"
expect_due "$quiet" "S738 control: a clone with no session below it stays due next to the active one"
expect_due "$cwd_prefix" "S738 control: a session below a sibling with the same path prefix does not name this clone"
rr_session_clear

# --- a read that cannot be made keeps everything and makes the run incomplete; an unused read does not ----------------------------------
unset RR_LSOF_HIT RR_LSOF_DECOY; RR_LSOF_MODE=other; export RR_LSOF_MODE
check_complete() { # desc paths... -> the run is complete and each path is due (the unread tool cannot keep anything)
  local d="$1" p; shift
  expect_rc 0 "S738 $d: exit 0 (advisory)"
  expect_result complete "S738 $d (red now: the lsof or remote-tip read that the old bar needed makes the run incomplete)"
  for p in "$@"; do expect_due "$p" "S738 $d: $p"; done
}
rr_run --path "$(rr_path_without lsof)" --session "$RR_SESSION" --scan "$SCRATCH" 821
check_complete "lsof absent" "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=fail; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
check_complete "lsof fails" "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=partial; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
check_complete "lsof prints a listing and exits 1" "$quiet" "$scratch_quiet" "$cwd_prefix"
RR_LSOF_MODE=other; export RR_LSOF_MODE

# a PR read that fails is unverifiable:pulls for every resource of the item, and the run is incomplete with no due line
RR_FAILURE=pulls
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
RR_FAILURE=""
expect_rc 0 "S738 PR read fails: exit 0 (advisory)"
expect_result incomplete "S738 PR read fails: the state of the PR is unknown"
expect_no_due "S738 PR read fails"
for p in "$quiet" "$scratch_quiet" "$cwd_prefix"; do expect_keep "$p" unverifiable:pulls "S738 PR read fails: $p is kept unverifiable:pulls, never due"; done
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
expect_result complete "S738 green counterpart: with the PR read working the same world is complete again"
expect_due "$quiet" "S738 green counterpart: the quiet clone is due again"

# a recorded clone that Git cannot read is not read by Git: garbage in its HEAD changes nothing (no Git runs in a candidate folder)
broken="$(rr_clone broken)"; rr_record 821 clone "$broken" item
printf 'garbage\n' > "$broken/.git/HEAD"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
expect_due "$broken" "S738 (Decision 143) a recorded clone whose HEAD no Git can read is due: no Git runs in it (red now: unverifiable:git)"
expect_result complete "S738 an unreadable clone is not an unreadable world (red now: incomplete)"
expect_due "$quiet" "S738 the other resources of the run are due beside it (red now: held unverifiable:run)"
rm -rf "$broken"; : > "$FIX/lines.821"
for p in "$cwd_hit" "$cwd_prefix" "$locked" "$quiet"; do rr_record 821 clone "$p" item; done

# an origin that cannot be reached is no unreadable world either: no remote tip is read
mv "$ORIGIN" "$W/origin.gone"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 821
mv "$W/origin.gone" "$ORIGIN"
check_complete "origin unreachable" "$quiet" "$cwd_prefix"

test_done
