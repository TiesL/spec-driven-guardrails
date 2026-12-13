#!/usr/bin/env bash
# S1103 — a clone whose commits are exactly a squash-merged PR's head is not local-commits once the WIP ref and the PR branch are deleted; any other commit still is; the running clone's own record is kept with reason self (#1065 AC14, AC4; A108 D3, addendum 1 M8)
# Covers: F89
#
# The merged PR head is created on the fixture origin the way GitHub keeps it, as refs/pull/<n>/head (a push of the
# clone's HEAD to that ref); the PR branch and the WIP ref are never created in order A and are deleted in order B.
# Every record has the running session as its owner, so only the commit check decides. Not asserted: the order
# of reasons beyond tokens, and the wording of the note for a rejected record.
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
[ -x "$RR_SCRIPT" ] || fail "S1103 — role-resources.sh is missing or not executable at the repository root"

mkc() { # issue name -> a recorded clone (own session) with two commits c1, c2 in $p
  p="$(rr_clone "$2")"; rr_record "$1" clone "$p" item; rr_commit "$p" c1; rr_commit "$p" c2
}
no_unverifiable() { # path desc -> the verdict line of path has no unverifiable reason
  local l; l="$(rr_verdict "$1")"
  case "$l" in *unverifiable*) fail "$2 — an unverifiable reason: $l" ;; esac
}

# --- order A: the PR branch and the WIP ref never exist on the origin, only the merged PR's head ------------------
rr_issue 1301 open; rr_pr 101 closed yes feature/1301-a main;   mkc 1301 sq-a; a="$p"; rr_pr_head "$a" 101
rr_issue 1302 open; rr_pr 102 closed yes feature/1302-d main;   mkc 1302 sq-d; d="$p"; rr_pr_head "$d" 102; rr_commit "$d" extra
rr_issue 1303 open; rr_pr 103 open no feature/1303-e main;      mkc 1303 sq-e; e="$p"; rr_pr_head "$e" 103
rr_issue 1304 closed; rr_pr 104 closed no feature/1304-f main;  mkc 1304 sq-f; f="$p"; rr_pr_head "$f" 104
rr_issue 1305 open; rr_pr 105 closed yes feature/1305-g main;   mkc 1305 sq-g; g="$p"
rr_issue 1306 open; rr_pr 106 closed yes feature/1306-h main;   mkc 1306 sq-h; h="$p"
mkdir -p "$W/work"; "$G" clone -q "$ORIGIN" "$W/work/tipsrc" 2>/dev/null; rr_commit "$W/work/tipsrc" other-work; rr_pr_head "$W/work/tipsrc" 106   # a tip the clone does not have

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1301 1302 1303 1304 1305 1306
expect_rc 0 "S1103 order A"
expect_result complete "S1103 order A: a merged PR head the clone does not have is skipped, not an unreadable read"
expect_no_unsupported "S1103"
expect_due "$a" "S1103 the commits of a merged PR's head are preserved: the clone is due (AC14)"
expect_keep "$d" local-commits "S1103 a commit beyond the merged PR head is on no ref"
expect_keep "$e" local-commits "S1103 the head of an open PR does not count"
expect_keep "$f" local-commits "S1103 the head of a closed-unmerged PR does not count"
expect_keep "$g" local-commits "S1103 a merged PR with no advertised head preserves nothing"
expect_keep "$h" local-commits "S1103 a merged PR head whose tip is not in the clone preserves nothing"
no_unverifiable "$h" "S1103 a tip absent from the clone is no reason to call the check unreadable"
for q in "$a" "$d" "$e" "$f" "$g" "$h"; do [ -e "$q" ] || fail "S1103 — the reporter removed $q"; done

# --- order B: the WIP ref is still there, then deleted in the same fixture ----------------------------------------
rr_issue 1307 open; rr_pr 107 closed yes feature/1307-b main;   mkc 1307 sq-b; b="$p"; rr_pr_head "$b" 107; rr_push_ref "$b" wip/1307-b
rr_issue 1308 open; rr_pr 108 closed yes feature/1308-c main;   mkc 1308 sq-c; c="$p"; rr_pr_head "$c" 108; rr_commit "$c" beyond; rr_push_ref "$c" wip/1308-c
rr_issue 1309 open; rr_pr 109 closed yes feature/1309-i main;   mkc 1309 sq-i; i="$p"; rr_pr_head "$i" 109; rr_push_ref "$i" wip/1309-i; rr_commit "$i" extra

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1307 1308 1309
expect_result complete "S1103 order B, WIP refs present"
expect_due "$b" "S1103 WIP ref and merged PR head both hold the commits: due"
expect_due "$c" "S1103 a commit beyond the PR head that only the WIP ref holds: no local-commits while the ref exists"
expect_keep "$i" local-commits "S1103 an extra commit on no ref is local-commits with the WIP ref present"

rr_origin_ref_delete refs/heads/wip/1307-b
rr_origin_ref_delete refs/heads/wip/1308-c
rr_origin_ref_delete refs/heads/wip/1309-i
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1307 1308 1309
expect_result complete "S1103 order B, WIP refs deleted"
expect_due "$b" "S1103 after the WIP ref is deleted the merged PR head still holds the commits: due (AC14)"
expect_keep "$c" local-commits "S1103 after the WIP ref is deleted the commit beyond the PR head is local-commits"
expect_keep "$i" local-commits "S1103 an extra commit on no ref is local-commits with the WIP ref deleted"

# --- the clone the reporter runs in: a record of it is kept with reason self, the run stays complete ----------------
rr_issue 1310 open; rr_pr 110 closed yes feature/1310-self main
self="$(rr_clone self)"; rr_record 1310 clone "$self" item
rr_run --cwd "$self" --session "$RR_SESSION" --scan "$SCRATCH" 1310
expect_rc 0 "S1103 self"
expect_keep "$self" self "S1103 the record of the clone the reporter runs in is kept with reason self"
expect_result complete "S1103 a self record does not make the run incomplete"
[ -d "$self" ] || fail "S1103 — the reporter removed the clone it runs in"
# a record that contains the checkout, or lies inside it, is still rejected (invariant of C1)
rr_issue 1311 open
mkdir -p "$self/inner"
rr_rawrec 1311 "kind=clone path=$self/inner session=$RR_SESSION item=#1311 scope=item base=main head=$(rr_head "$self") created=2026-11-28T10:00:00Z"
rr_rawrec 1311 "kind=clone path=$SCRATCH session=$RR_SESSION item=#1311 scope=item base=main head=$(rr_head "$self") created=2026-11-28T10:00:00Z"
rr_run --cwd "$self" --session "$RR_SESSION" --scan "$SCRATCH" 1311
expect_rejected_not_due "$self/inner" "S1103 a record inside the checkout is still rejected"
expect_rejected_not_due "$SCRATCH" "S1103 a record that contains the checkout is still rejected"

leak_dir_empty "$LEAK" "S1103"
test_done
