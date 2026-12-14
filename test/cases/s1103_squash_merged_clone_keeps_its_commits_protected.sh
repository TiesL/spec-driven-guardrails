#!/usr/bin/env bash
# S1103 — a clone whose commits are exactly a squash-merged PR's head is not local-commits once the WIP ref and the PR branch are deleted; any other commit still is, a launcher-made role clone's commit included; a merged PR's head counts only in a clone of the reporter checkout's own origin; the running clone's own record is kept with reason self (#1065 AC14, AC4; A108 D3, addendum 1 M8, addendum 2 N9)
# Covers: F89
#
# The merged PR head is created on the fixture origin the way GitHub keeps it, as refs/pull/<n>/head (a push of the
# clone's HEAD to that ref); the PR branch and the WIP ref are never created in order A and are deleted in order B.
# Every record has the running session as its owner, so only the commit check decides. Last (A108 addendum 2): role
# clones the launcher made inside merged-PR-head clones (clean, with a commit nothing holds, with a commit fetched
# into refs/remotes/codex-role/*, with a commit a remote head, the WIP branch or a merged PR head holds) and clones of
# a second repository whose only unmerged work is held by a PR ref that another repository's merged PR shares a number
# with. Not asserted: the order of reasons beyond tokens, and the wording of the note for a rejected record.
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

# --- A108 addendum 2 (N9): the commits of a launcher-made role clone inside a squash-merged clone are protected the same way ---
# The role clone is made as the launcher makes it; a commit of its own is "fetched" the way the supervisor does when a child ends.
mkr() { # issue name pr -> a recorded clone (own session) with two commits that merged PR <pr>'s head holds; its role clone is in $r
  mkc "$1" "$2"; rr_pr_head "$p" "$3"; r="$(rr_role_clone "$p" "$1" Review)"
  [ -d "$r/.git" ] || fail "S1103 — the fixture could not make a role clone for $2"
}
rr_issue 1320 open; rr_pr 120 closed yes feature/1320-a main; mkr 1320 rl-clean 120;   rl_clean="$p"
rr_issue 1321 open; rr_pr 121 closed yes feature/1321-a main; mkr 1321 rl-commit 121;  rl_commit="$p"; rr_role_commit "$r"
rr_issue 1322 open; rr_pr 122 closed yes feature/1322-a main; mkr 1322 rl-fetched 122; rl_fetched="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
rr_issue 1323 open; rr_pr 123 closed yes feature/1323-a main; mkr 1323 rl-pushed 123;  rl_pushed="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
"$G" -C "$p" push -q origin "$(rr_head "$r"):refs/heads/wip/1323-a"                     # a remote head now holds the role clone's commit
rr_issue 1324 open; rr_pr 124 closed yes feature/1324-a main; mkr 1324 rl-ff 124;      rl_ff="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
"$G" -C "$p" merge -q --ff-only "$(rr_head "$r")" && rr_push_ref "$p" wip/1324-a        # merged into the WIP branch and pushed
rr_issue 1325 open; rr_pr 125 closed yes feature/1325-a main; mkr 1325 rl-prhead 125;  rl_prhead="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
rr_pr_head "$p" 125 "$(rr_head "$r")"                                                   # the merged PR's head is the role clone's commit

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1320 1321 1322 1323 1324 1325
expect_rc 0 "S1103 role clones"
expect_result complete "S1103 role clones: every probe could run"
expect_no_unsupported "S1103 role clones"
expect_due "$rl_clean" "S1103 control: a clean role clone inside a clone that a merged PR head holds is no reason"
expect_keep "$rl_commit" role-clone:local-commits "S1103 a commit only a role clone holds is on no remote head and in no merged PR head"
expect_keep_not "$rl_commit" local-commits "S1103 the word is the role clone's: the clone's own commits are all preserved"
no_unverifiable "$rl_commit" "S1103 a role clone's commit is no reason to call a probe unreadable"
expect_keep "$rl_fetched" role-clone:local-commits "S1103 a commit fetched into refs/remotes/codex-role/* and merged nowhere is not preserved"
expect_due "$rl_pushed" "S1103 control: a role clone's commit that a remote head holds is preserved"
expect_due "$rl_ff" "S1103 control: a role clone's commit merged into the WIP branch and pushed is preserved"
expect_due "$rl_prhead" "S1103 control: a role clone's commit that a merged PR head holds is preserved"
for q in "$rl_clean" "$rl_commit" "$rl_fetched" "$rl_pushed" "$rl_ff" "$rl_prhead"; do [ -e "$q" ] || fail "S1103 — the reporter removed $q"; done
# after the WIP ref is deleted (the squash merge's branch deletion), the commit that only a role clone and a codex-role ref hold is on no ref again
rr_origin_ref_delete refs/heads/wip/1323-a
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1320 1321 1322 1323 1324 1325
expect_result complete "S1103 role clones, the WIP ref deleted"
expect_keep "$rl_pushed" role-clone:local-commits "S1103 after the remote head is deleted the role clone's commit is on no ref again"
expect_due "$rl_prhead" "S1103 the merged PR head still holds the role clone's commit after the WIP ref is deleted"

# --- review r1 finding 4: a merged PR of this repository preserves nothing in a clone of another repository -------------------
# The reporter reads which PR numbers merged from its own repository; refs/pull/<n>/head of the clone's own origin is a
# different repository's PR <n>. Only a clone whose origin is the reporter checkout's origin may count a merged PR's head.
"$G" clone -q --bare "$ORIGIN" "$W/other.git" 2>/dev/null
mkother() { # issue name pr ref -> a recorded clone of the other repository; its one commit beyond main is held only by <ref> of that repository
  p="$SCRATCH/$2"; "$G" clone -q "$W/other.git" "$p" 2>/dev/null; "$G" -C "$p" checkout -q -b "wip/726-$2"
  rr_record "$1" clone "$p" item; rr_commit "$p" only-here; "$G" -C "$p" push -q origin "HEAD:$4"
}
rr_issue 1326 open; rr_pr 126 closed yes feature/1326-a main; mkother 1326 mm-pr 126 refs/pull/126/head;      mm_pr="$p"
rr_issue 1327 open; rr_pr 127 closed yes feature/1327-a main; mkother 1327 mm-head 127 refs/heads/wip/1327-a; mm_head="$p"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1326 1327 1301
expect_result complete "S1103 another repository's clones"
expect_keep "$mm_pr" local-commits "S1103 a merged PR 126 of this repository does not preserve what another repository's refs/pull/126/head holds"
no_unverifiable "$mm_pr" "S1103 a clone of another repository is no reason to call a probe unreadable"
expect_due "$mm_head" "S1103 control: a remote head of the clone's own origin holds the commit, whichever repository that is"
expect_due "$a" "S1103 control: the clone of this repository's origin still counts the merged PR's head"

leak_dir_empty "$LEAK" "S1103"
test_done
