#!/usr/bin/env bash
# S1106 — the autonomous merge route on fixtures: the same reporter verdicts and the same two due facts as a human merge, no cleanup (no report, no comment, no Trash call) before the completion record, cleanup to the Trash once it exists, a session in the folder keeps it under either route, a linked worktree kept, and only read calls (#1065 AC13; Decision 143; A108 addendum 1 M5, M6 item 2, M8; addendum 9 falsifiers 80 and 81; addendum 10)
# Covers: F89
#
# The autonomous executor merges with a `Merge-risk decision:` trailer and then writes a completion record. The reporter reads neither: it reads the hosting service for the merged PR and the session list from its caller, so
# the verdicts must be the same as for a human merge. The manager's one procedural hold is proved here through the harness cleaner (rr_cleaner, inputs CLN_ROUTE=autonomous, CLN_COMPLETION=yes|no): while the completion
# record is absent the manager has not started, so it runs no report, writes no comment and makes no Trash call (A108 addendum 9, falsifier 80). Once it exists, the cleanup uses the same action Interface as every other pass
# (the Trash fake behind /usr/bin/trash -s -v <physical source>, receipts with the path, the registered head and its source, the time, the destination and the identity) and the same two due facts as for a human merge: a
# session that works in the folder or below it keeps the clone active:session under either route, without one it moves; the foreign clone and the manager's scratch directory move, the linked worktree is a keep
# (trash:not-movable-intact: its Git data lies outside its folder) and zero move attempts name it. The executor's stop, incident and global-off records are no eligibility fact of the cleanup any more (Decision 143
# replaces the autonomous-specific cleanup veto; the executor's own governance is unchanged and is not proved here, so the stop arms of the old case are gone). Green now, by construction of the harness: the hold, the
# per-merge scoping and the receipts; red now: the session arms (the reporter reads no session list) and the receipts of the passes after the first move (the report reads no head-source=). Not asserted: the wording of a
# completion record (the hold is an input of the harness; the rule text that makes a real manager apply it is pinned by S1110).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1106 — role-resources.sh is missing or not executable at the repository root"
RR_CASE=S1106
MGR=S-manager; PIPE=S-pipeline
DECISION=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1106

mkc() { p="$(rr_clone "$2")"; rr_record "$1" clone "$p" item "$3"; }                       # issue name owner
mkw() { p="$W/wts/$2"; "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main 2>/dev/null; rr_record "$1" worktree "$p" item "$3"; }
mks() { p="$LEAK/$2"; mkdir -p "$p"; echo n > "$p/n"; rr_record "$1" scratch "$p" item "$3"; }
gone() { [ ! -e "$1" ] || fail "S1106 — $2: still there: $1"; }
there() { [ -e "$1" ] || fail "S1106 — $2: gone: $1"; }
in_removed() { case " $CLN_REMOVED " in *" $1 "*) ;; *) fail "S1106 — $2: not in the cleaner's removed set" ;; esac; }
store_state() { { ls "$FIX" | sort | grep -E '^(comment|lines|foreign)\.' | tr '\n' ' '; wc -l < "$FIX/calls.jsonl" | tr -d ' '; } ; }   # the comment files and the number of gh calls

# --- the world: two merged pipelines, 1602 by the autonomous route, 1603 by a person -----------------------------------
rr_issue 1602 open; rr_pr 192 closed yes feature/1602-x main
mkc 1602 a-clone "$PIPE"; a_clone="$p"; mkw 1602 a-wt "$PIPE"; a_wt="$p"; mks 1602 a-own "$MGR"; a_own="$p"
rr_issue 1603 open; rr_pr 193 closed yes feature/1603-x main
mkc 1603 b-clone "$PIPE"; b_clone="$p"; mks 1603 b-own "$MGR"; b_own="$p"

# --- the same verdicts as a human merge -------------------------------------------------------------------------------
rr_run --session "$MGR" --scan "$SCRATCH" 1602 1603
expect_rc 0 "S1106 the report of the human-merge world"
expect_result complete "S1106 the report of the human-merge world"
human="$out"
expect_due "$a_own" "S1106 a resource of the manager's own session after the merge into main"
expect_due "$b_own" "S1106 a resource of the manager's own session after the merge into main (item 1603)"
rr_log 1602 "Merge-risk decision: $DECISION"                                  # the trailer, as the orchestrator may log it
rr_comment 1602 "Merge-risk completion" "PR 192 merged at 0123456789abcdef0123456789abcdef01234567 (squash); revert: git revert 0123456789abcdef0123456789abcdef01234567"
rr_run --session "$MGR" --scan "$SCRATCH" 1602 1603
expect_rc 0 "S1106 the report with the autonomous route's records"
expect_result complete "S1106 the report with the autonomous route's records"
[ "$out" = "$human" ] || fail "S1106 — the trailer line and the completion record change the report: $(diff <(printf '%s\n' "$human") <(printf '%s\n' "$out") | head -n 4 | tr '\n' '|')"
[ -z "$err" ] || fail "S1106 — the autonomous route's records make the reporter write to stderr: $(printf '%s' "$err" | head -n 2)"
# falsifying control: the comparison is not vacuous, a world with an open PR gives another report
rr_pr_state 192 open no
rr_run --session "$MGR" --scan "$SCRATCH" 1602 1603
[ "$out" != "$human" ] || fail "S1106 — control: an open PR gives the same report as a merged one"
expect_keep "$a_own" not-due "S1106 control: the PR of item 1602 is open"
rr_pr_state 192 closed yes

# --- held: no completion record yet ------------------------------------------------------------------------------------
before="$(store_state)"; n0="$(rr_trash_n)"
CLN_ROUTE=autonomous CLN_COMPLETION=no rr_cleaner "$MGR" 1602
[ "$CLN_HELD" = 1 ] || fail "S1106 — the harness did not hold while the completion record is absent"
[ -z "$CLN_REMOVED" ] || fail "S1106 — moved before the completion record exists: $CLN_REMOVED"
[ "$(store_state)" = "$before" ] || fail "S1106 — the manager started (a report, a comment) before the completion record exists"
rr_zero_since "$n0" "no completion record yet (falsifier 80: an autonomous hold yields zero Trash calls)"
for q in "$a_clone" "$a_wt" "$a_own"; do there "$q" "a held merge's resource"; done

# --- the hold names one merge: the human-merged item is cleaned in its own pass --------------------------------------
rr_cap bo "$b_own" scratch; rr_cap bc "$b_clone" clone
n0="$(rr_trash_n)"
CLN_ROUTE=human CLN_COMPLETION=yes rr_cleaner "$MGR" 1603
in_removed "$b_own" "the manager's own resource of the item that no hold names"
gone "$b_own" "the manager's own resource of the item that no hold names"
for q in "$a_clone" "$a_wt" "$a_own"; do there "$q" "the held merge's resource after a pass for another item"; rr_never_called "$q" "the held merge's resource after a pass for another item"; done
rr_move_ok "$b_own" "$id_bo" "$hd_bo" "$hs_bo" "the manager's own scratch of the item that no hold names (head=none head-source=none)"
rr_move_ok "$b_clone" "$id_bc" "$hd_bc" "$hs_bc" "the pipeline's clone of the human-merged item"
out="$CLN_AFTER"
expect_unrecorded "$a_clone" "S1106 a clone of an issue that the pass does not name is only reported"
case " $CLN_REMOVED " in *" $a_clone "*|*" $a_wt "*|*" $a_own "*) fail "S1106 — a pass for item 1603 moved a resource of the held merge" ;; esac
[ "$(rr_calls_since "$n0" | LC_ALL=C sort)" = "$(printf '%s\n' "-s -v $src_bo" "-s -v $src_bc" | LC_ALL=C sort)" ] || fail "S1106 — the pass for item 1603 made other Trash calls than one -s -v <physical source> for each of its two folders: $(rr_calls_since "$n0" | tr '\n' '|')"

# --- the same two due facts under both routes: a session that works in the clone keeps it, whoever merged ------------------
# 1604 was merged by a person, 1605 by the autonomous executor (its trailer and completion record are logged). A session works in the clone of 1604 and below the clone of 1605: each is kept active:session with
# zero Trash calls and no receipt; with the session list empty each moves once. The route changes nothing about the two facts.
rr_issue 1604 open; rr_pr 194 closed yes feature/1604-x main
mkc 1604 s-human "$PIPE"; s_human="$p"
rr_issue 1605 open; rr_pr 195 closed yes feature/1605-x main
mkc 1605 s-auto "$PIPE"; s_auto="$p"; mkdir -p "$s_auto/sub/deeper"
rr_log 1605 "Merge-risk decision: $DECISION"
rr_comment 1605 "Merge-risk completion" "PR 195 merged at 0123456789abcdef0123456789abcdef01234568 (squash); revert: git revert 0123456789abcdef0123456789abcdef01234568"
rr_cap sh "$s_human" clone; rr_cap sa "$s_auto" clone
rr_session_add "$s_human" "$s_auto/sub/deeper"
n0="$(rr_trash_n)"
CLN_ROUTE=human CLN_COMPLETION=yes rr_cleaner "$MGR" 1604
out="$CLN_BEFORE"
expect_keep "$s_human" active:session "S1106 a session works in the clone of the human-merged item: kept (red now: no session list is read)"
rr_zero_since "$n0" "S1106 a session in the clone of the human-merged item"
CLN_ROUTE=autonomous CLN_COMPLETION=yes rr_cleaner "$MGR" 1605
out="$CLN_BEFORE"
expect_keep "$s_auto" active:session "S1106 a session works below the clone of the autonomously merged item: kept, as under the human route (red now)"
rr_zero_since "$n0" "S1106 a session below the clone of the autonomously merged item"
[ -z "$CLN_REMOVED" ] || fail "S1106 — the cleaner moved a clone that a session works in: $CLN_REMOVED"
there "$s_human" "the clone with a session in it"; there "$s_auto" "the clone with a session below it"
[ -z "$(rr_receipt "$s_human")$(rr_receipt "$s_auto")" ] || fail "S1106 — a receipt names a clone that a session works in (red now)"
rr_session_clear
CLN_ROUTE=human CLN_COMPLETION=yes rr_cleaner "$MGR" 1604
in_removed "$s_human" "the human-merged clone once no session works in it"
CLN_ROUTE=autonomous CLN_COMPLETION=yes rr_cleaner "$MGR" 1605
in_removed "$s_auto" "the autonomously merged clone once no session works below it"
[ "$(rr_calls_since "$n0" | LC_ALL=C sort)" = "$(printf '%s\n' "-s -v $src_sh" "-s -v $src_sa" | LC_ALL=C sort)" ] || fail "S1106 — the two session worlds made other Trash calls than one -s -v <physical source> for each clone, after the sessions ended: $(rr_calls_since "$n0" | tr '\n' '|')"
rr_move_ok "$s_human" "$id_sh" "$hd_sh" "$hs_sh" "the human-merged clone after its session ended"
rr_move_ok "$s_auto" "$id_sa" "$hd_sa" "$hs_sa" "the autonomously merged clone after its session ended"

# --- settled: the completion record exists --------------------------------------------------------------------------------
rr_cap ac "$a_clone" clone; rr_cap ao "$a_own" scratch
n0="$(rr_trash_n)"
CLN_ROUTE=autonomous CLN_COMPLETION=yes rr_cleaner "$MGR" 1602 1603
[ -z "$CLN_HELD" ] || fail "S1106 — the harness held with the completion record present"
out="$CLN_BEFORE"
expect_result complete "S1106 the report after the hold is settled"
expect_due "$a_clone" "S1106 the orchestrator's clone is due once the completion record exists (no owner clause: the foreign session's clone moves like any other)"
expect_keep_only "$a_wt" trash:not-movable-intact "S1106 the orchestrator's worktree keeps its Git data outside its folder: kept trash:not-movable-intact, never due"
in_removed "$a_own" "the manager's own resource once the hold is settled"
in_removed "$a_clone" "the foreign clone once the hold is settled"
for q in "$a_clone" "$a_own"; do gone "$q" "after the hold is settled"; done
there "$a_wt" "the linked worktree after the hold is settled: kept, never moved"
rr_never_called "$a_wt" "the linked worktree (zero move attempts)"
[ "$(rr_calls_since "$n0" | LC_ALL=C sort)" = "$(printf '%s\n' "-s -v $src_ac" "-s -v $src_ao" | LC_ALL=C sort)" ] || fail "S1106 — the settled pass made other Trash calls than one -s -v <physical source> for the clone and the scratch directory: $(rr_calls_since "$n0" | tr '\n' '|')"
rr_move_ok "$a_clone" "$id_ac" "$hd_ac" "$hs_ac" "the foreign clone of the autonomous merge once settled"
rr_move_ok "$a_own" "$id_ao" "$hd_ao" "$hs_ao" "the manager's own scratch of the autonomous merge once settled (head=none head-source=none)"
out="$CLN_AFTER"
expect_result complete "S1106 the report after the moves"
expect_no_due "S1106 after the moves"
expect_keep_only "$a_wt" trash:not-movable-intact "S1106 the report after the moves still keeps the worktree trash:not-movable-intact"
all="$(cat "$FIX"/comment.* 2>/dev/null)"
grep -qF -- "resource-removed: path=$a_clone head=" <<<"$all" || fail "S1106 — no resource-removed line for the clone of the autonomous merge"

# --- only read calls --------------------------------------------------------------------------------------------------
expect_no_witness "S1106"
expect_no_unsupported "S1106"
bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$bad" ] || fail "S1106 — the reporter ran a git write or fetch: $(printf '%s' "$bad" | head -n 2 | tr '\n' '|')"
leak_dir_empty "$LEAK" "S1106"
test_done
