#!/usr/bin/env bash
# S1101 — a recorded folder whose item's PR is closed unmerged is due exactly like a merged one when no session works in it, whatever it holds (two commits on no ref, a dirty tree, a stash entry, a launcher-made role clone with a commit of its own): no disposition is needed or read, no at-stake, suggest or closed-unmerged word is printed; an issue that is closed but has no PR at all is kept; a registered linked worktree and a standalone stash stay never due (trash:not-movable-intact, and nothing else) (#1065 AC1, AC4; Decision 143; A108 addendum 10)
# Covers: F89
#
# World: issue 1101 closed with its PR closed unmerged. A clone with two commits on no ref, a dirty tree and a stash entry; a clone whose
# commit a remote head holds; a clean clone; a clone with a valid `resource-disposition:` line and one with a placeholder one (neither
# line is read: the verdict is the same as for the clean clone); a clone whose launcher-made role clone holds a commit that nothing else
# holds; a scratch directory; a linked worktree with one unpushed commit. Then a stash record of a closed-unmerged item, with and without
# a valid disposition; an item whose issue is closed and that has no PR at all; and the same unmerged clone with a session working in it.
# A108 addendum 10 (Decision 143), the design this case pins: the two due facts are the PR (merged or closed) and the session list. Whether
# the work was merged, pushed, kept or discarded is nobody's check; a closed-unmerged folder moves to the Trash with everything it
# holds, and the week's retention is the safety net. A worktree or stash whose Git data lies outside the folder still cannot move intact.
# Not asserted: the order of lines, what a keep line says beyond the reason words named here.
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
[ -x "$RR_SCRIPT" ] || fail "S1101 — role-resources.sh is missing or not executable at the repository root"
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1101

rr_issue 1101 closed; rr_pr 11 closed no feature/1101-x main

ca="$(rr_clone ca)";  rr_commit "$ca" one; rr_commit "$ca" two; echo s >> "$ca/f"; "$G" -C "$ca" stash -q; echo d >> "$ca/f"
cb="$(rr_clone cb)";  rr_commit "$cb" pushed; rr_push_ref "$cb" wip/1101-b
hh="$(rr_clone hh)"
gi1="$(rr_clone gi1)"
gi2="$(rr_clone gi2)"
rc1="$(rr_clone rc1)"
rcl1="$(rr_role_clone "$rc1" 1101 Developer)"; rr_role_commit "$rcl1"; rr_role_edit "$rcl1"   # a commit and an edit that only the role clone holds
wd="$W/wts/wd";       "$G" -C "$MAIN" worktree add -q "$wd" -b wip/1101-wd origin/main 2>/dev/null; rr_commit "$wd" wt-work
scr="$SCRATCH/scr-1101"; mkdir -p "$scr"; echo n > "$scr/n"
for p in "$ca" "$cb" "$hh" "$gi1" "$gi2" "$rc1"; do rr_record 1101 clone "$p" item; done
rr_record 1101 worktree "$wd" item
rr_record 1101 scratch "$scr" item
rr_log 1101 "resource-disposition: path=$gi1 disposition=discard decision=$URL"
rr_log 1101 "resource-disposition: path=$gi2 disposition=discard decision=TBD"

# premises: the work is really local-only and the arms are not vacuous (asserted, not assumed)
[ "$("$G" -C "$ca" rev-list --count origin/main..HEAD)" = 2 ] || fail "S1101 premise — the clone ca has not two commits on no ref"
[ -n "$("$G" -C "$ca" status --porcelain)" ] || fail "S1101 premise — the clone ca has no dirty tree"
[ "$("$G" -C "$ca" stash list | grep -c .)" = 1 ] || fail "S1101 premise — the clone ca has not one stash entry"
[ "$(rr_head_of "$rcl1")" != "$(rr_head_of "$rc1")" ] || fail "S1101 premise — the role clone holds no commit of its own"
[ -n "$("$G" -C "$rcl1" status --porcelain)" ] || fail "S1101 premise — the role clone has no edit of its own"
[ "$("$G" -C "$wd" rev-list --count origin/main..HEAD)" = 1 ] || fail "S1101 premise — the worktree has not one unpushed commit"

# --- the report: closed-unmerged work is due like merged work -----------------------------------------------------------
before="$(rr_snapshot)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
after="$(rr_snapshot)"
expect_rc 0 "S1101"
expect_result complete "S1101"
expect_no_unsupported "S1101"
[ "$before" = "$after" ] || fail "S1101 — the reporter changed the fixture world"
expect_no_witness "S1101"

expect_due "$ca" "S1101 a closed-unmerged clone with two commits on no ref, a dirty tree and a stash entry is due (the work travels to the Trash with the folder)"
expect_due "$cb" "S1101 a closed-unmerged clone whose commit a remote head holds is due"
expect_due "$hh" "S1101 a clean closed-unmerged clone with no disposition is due"
expect_due "$gi1" "S1101 a valid disposition line changes nothing: due, as the clean clone"
expect_due "$gi2" "S1101 a placeholder disposition line changes nothing either: due"
expect_due "$rc1" "S1101 a closed-unmerged clone whose role clone holds a commit and an edit of its own is due (the role clone travels with its holder)"
expect_due "$scr" "S1101 a closed-unmerged scratch directory is due"
expect_keep_only "$wd" trash:not-movable-intact "S1101 a registered linked worktree keeps its Git data outside its folder: kept for that one reason, whatever else it holds"
# nothing of the retired design is printed: no closed-unmerged word, no at-stake or suggest line, no evidence line for a recorded folder
grep -q 'closed-unmerged' <<<"$out" && fail "S1101 — the retired closed-unmerged word is printed: $(grep 'closed-unmerged' <<<"$out" | head -n 1)"
grep -Eq '^(at-stake|suggest|evidence) ' <<<"$out" && fail "S1101 — a retired line is printed: $(grep -E '^(at-stake|suggest|evidence) ' <<<"$out" | head -n 1)"
[ "$(grep -c '^due ' <<<"$out")" = 7 ] || fail "S1101 — expected seven due lines (six clones and the scratch directory), got $(grep -c '^due ' <<<"$out"): $(grep '^due ' <<<"$out" | tr '\n' '|')"
into="$(rr_git_into "$SCRATCH")"
[ -z "$into" ] || fail "S1101 — Git ran in or at a folder of the scan directory: $(printf '%s' "$into" | head -n 2 | tr '\n' '|')"

# --- a session working in the closed-unmerged clone keeps it, for that reason and no other ------------------------------
rr_session_add "$ca"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
expect_result complete "S1101 a session in a clone"
expect_keep_only "$ca" active:session "S1101 a session works in the closed-unmerged clone: kept for the session, not for the work it holds"
expect_due "$cb" "S1101 control: the other closed-unmerged clones stay due"
rr_session_clear

# --- a stash record of a closed-unmerged item: never due, kept because no folder carries it ------------------------------
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
sha="$("$G" -C "$MAIN" rev-parse refs/stash)"
echo t >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
sha3="$("$G" -C "$MAIN" rev-parse refs/stash)"
rr_issue 1111 closed; rr_pr 13 closed no feature/1111-x main
rr_record 1111 stash "$sha" item
rr_record 1111 stash "$sha3" item
rr_log 1111 "resource-disposition: path=$sha3 disposition=discard decision=$URL"
rr_run --session "$RR_SESSION" 1111
expect_result complete "S1101 stash records"
expect_keep_only "$sha" trash:not-movable-intact "S1101 a standalone stash record without a disposition: kept because a move of a folder cannot carry it, and for no other reason"
expect_keep_only "$sha3" trash:not-movable-intact "S1101 a valid disposition changes nothing: the same single reason"
grep -Eq '^(at-stake|suggest) ' <<<"$out" && fail "S1101 — a stash record got an at-stake or suggest line"

# --- issue closure alone is no PR state: an item whose issue is closed and that has no PR at all is kept ---------------
rr_issue 1121 closed
nopr="$(rr_clone nopr)"; rr_record 1121 clone "$nopr" item
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1121
expect_rc 0 "S1101 an item with a closed issue and no PR"
expect_result complete "S1101 a missing PR is a known answer: the report stays complete"
expect_no_due "S1101 a closed issue with no PR"
expect_keep_not "$nopr" closed-unmerged "S1101 a closed issue with no PR is not closed-unmerged: nothing says the work was closed on GitHub"
rr_one "$nopr" "S1101 the clone of an item with no PR" && case "$line" in keep\ *) ;; *) fail "S1101 — a closed issue without a PR must be kept, got: $line" ;; esac

leak_dir_empty "$LEAK" "S1101"
test_done
