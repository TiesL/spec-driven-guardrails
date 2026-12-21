#!/usr/bin/env bash
# S1103 — a clone whose commits are exactly a squash-merged PR's head is not local-commits once the WIP ref and the PR branch are deleted; any other commit still is, a launcher-made role clone's commit included and a commit that only a local tag, a note or any other ref holds; a run reads one repository (the API's, the checkout's origin and a clone's origin must agree); a merged PR's head counts only in a clone of the reporter checkout's own origin; the running clone's own record is kept with reason self (#1065 AC14, AC4; A108 D3, addendum 1 M8, addendum 2 N9, addendum 3 rules C and R)
# Covers: F89
#
# Addendum 3 (review round 2): rule C, every ref of a clone and of a role clone holds work (a lightweight or annotated tag, a note,
# refs/x/y, refs/remotes/codex-role/*), except what is a copy of origin (a tag with the same name and object on origin, refs/remotes/origin/*,
# the stash); rule R, the API, the checkout's origin and each clone's origin are one repository, and a run that cannot show that reads nothing
# from the hosting service (a mismatch, GH_REPO, an unreadable or empty answer, a checkout with no origin) and a clone of another origin is
# unverifiable:ls-remote.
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

# --- A108 addendum 3 rule C (P3): every commit that a ref of the clone holds counts, not only HEAD and the branches ------------------
# A commit that only a local tag, a note, a ref of any other namespace or a remote-tracking ref of another remote holds is lost
# with the clone. Each row is a recorded clone of a merged item (own session, so only check 3 decides) whose one commit is held by
# one such ref and by no branch (the branch is back at the published tip), and the controls that must not become keeps.
# The world has a scan directory of its own: a run reads every clone under the directory it is given, and the older rows are many.
SCR="$W/scan-refs"; mkdir -p "$SCR"
mkref() { # issue name kind -> $p: a recorded clone with one commit that only a ref of that kind holds (held: a tag on the published tip, no extra commit)
  local sha
  rr_issue "$1" open; rr_pr "$(( $1 - 1200 ))" closed yes "feature/$1-a" main
  p="$(rr_clone_in "$SCR" "$2")"; rr_record "$1" clone "$p" item
  case "$3" in
    held) "$G" -C "$p" tag "t-$2" HEAD ;;
    notes) "$G" -C "$p" notes --ref=x add -m "note of $2" HEAD ;;
    *) rr_commit "$p" only-here; sha="$(rr_head "$p")"
       case "$3" in
         light) "$G" -C "$p" tag "t-$2" "$sha" ;;
         annot) "$G" -C "$p" tag -a -m "tag $2" "t-$2" "$sha" ;;
         xy) "$G" -C "$p" update-ref refs/x/y "$sha" ;;
         codex) "$G" -C "$p" update-ref refs/remotes/codex-role/9/abc "$sha" ;;
         stale) "$G" -C "$p" update-ref refs/remotes/origin/gone "$sha" ;;
         twin) "$G" -C "$p" tag "t-$2" "$sha"; "$G" -C "$p" push -q origin "refs/tags/t-$2" ;;
         twin-ann) "$G" -C "$p" tag -a -m "tag $2" "t-$2" "$sha"; "$G" -C "$p" push -q origin "refs/tags/t-$2" ;;
         diff) "$G" -C "$p" tag -f "t-$2" "$sha" >/dev/null ;;   # the clone fetched origin's t-rf-diff when it was made: the local tag now names another object
       esac
       "$G" -C "$p" reset -q --hard HEAD~1 ;;
  esac
}
mkrefr() { # issue name kind -> $p, $r: a recorded clone with a clean launcher-made role clone whose one commit only a ref of that kind in the role clone holds
  local sha
  rr_issue "$1" open; rr_pr "$(( $1 - 1200 ))" closed yes "feature/$1-a" main
  p="$(rr_clone_in "$SCR" "$2")"; rr_record "$1" clone "$p" item; r="$(rr_role_clone "$p" "$1" Review)"
  [ -d "$r/.git" ] || fail "S1103 — the fixture could not make a role clone for $2"
  case "$3" in
    held) "$G" -C "$r" tag "t-$2" HEAD ;;
    notes) "$G" -C "$r" notes --ref=x add -m "note of $2" HEAD ;;
    *) rr_role_commit "$r"; sha="$(rr_head "$r")"
       case "$3" in
         light) "$G" -C "$r" tag "t-$2" "$sha" ;;
         annot) "$G" -C "$r" tag -a -m "tag $2" "t-$2" "$sha" ;;
         xy) "$G" -C "$r" update-ref refs/x/y "$sha" ;;
       esac
       "$G" -C "$r" reset -q --hard HEAD~1 ;;
  esac
}
# the role clone rows are made first: no tag of origin exists yet, so a role clone holds none that is origin's copy
mkrefr 1350 rr-light light;  rr_light="$p"
mkrefr 1351 rr-annot annot;  rr_annot="$p"
mkrefr 1352 rr-notes notes;  rr_notes="$p"
mkrefr 1353 rr-xy xy;        rr_xy="$p"
mkrefr 1354 rr-held held;    rr_held="$p"
mkdir -p "$W/work"; "$G" clone -q "$ORIGIN" "$W/work/tagsrc" 2>/dev/null; rr_commit "$W/work/tagsrc" other-object
"$G" -C "$W/work/tagsrc" tag t-rf-diff && "$G" -C "$W/work/tagsrc" push -q origin refs/tags/t-rf-diff   # origin has the tag t-rf-diff: another object than the clone's tag of that name
mkref 1340 rf-light light;   rf_light="$p"
mkref 1341 rf-annot annot;   rf_annot="$p"
mkref 1342 rf-notes notes;   rf_notes="$p"
mkref 1343 rf-xy xy;         rf_xy="$p"
mkref 1344 rf-codex codex;   rf_codex="$p"
mkref 1345 rf-held held;     rf_held="$p"
mkref 1346 rf-twin twin;     rf_twin="$p"
mkref 1347 rf-twin-ann twin-ann; rf_twin_ann="$p"
mkref 1348 rf-diff diff;     rf_diff="$p"
mkref 1349 rf-stale stale;   rf_stale="$p"
rr_run --session "$RR_SESSION" --scan "$SCR" 1340 1341 1342 1343 1344 1345 1346 1347 1348 1349 1350 1351 1352 1353 1354
expect_rc 0 "S1103 refs"
expect_result complete "S1103 refs: a ref that holds work is a reason to keep, not a failed probe"
expect_no_unsupported "S1103 refs"
expect_keep "$rf_light" local-commits "S1103 a commit that only a lightweight tag holds is lost with the clone: kept"
expect_keep "$rf_annot" local-commits "S1103 a commit that only an annotated tag holds is lost with the clone: kept"
expect_keep "$rf_notes" local-commits "S1103 a notes commit that only refs/notes/x holds is lost with the clone: kept"
expect_keep "$rf_xy" local-commits "S1103 a commit that only refs/x/y holds (a namespace a tool invents) is lost with the clone: kept"
expect_keep "$rf_codex" local-commits "S1103 a commit that only refs/remotes/codex-role/* holds, with no role clone left, is lost with the clone: kept"
expect_keep "$rf_diff" local-commits "S1103 a tag whose name origin has with another object is not origin's copy: its commit is kept"
expect_due "$rf_held" "S1103 control: a tag on a commit that a preserved tip holds keeps nothing"
expect_due "$rf_twin" "S1103 control: a tag whose name and object origin also advertises is origin's copy (a fetched release tag): due"
expect_due "$rf_twin_ann" "S1103 control: an annotated tag whose name and object origin also advertises is origin's copy: due"
expect_due "$rf_stale" "S1103 residual R10, pinned: a commit that only a stale refs/remotes/origin/* copy holds is not this clone's work: due"
for q in "$rr_light" "$rr_annot" "$rr_notes" "$rr_xy"; do
  expect_keep "$q" role-clone:local-commits "S1103 a commit that only a tag, a note or another ref of a role clone holds is lost with the clone that holds it: kept"
  expect_keep_not "$q" local-commits "S1103 the word is the role clone's: the pipeline clone's own refs hold nothing extra"
done
expect_due "$rr_held" "S1103 control: a tag in a role clone on a commit that a preserved tip holds keeps nothing"
for q in "$rf_light" "$rf_annot" "$rf_notes" "$rf_xy" "$rf_codex" "$rf_diff" "$rf_held" "$rf_twin" "$rf_twin_ann" "$rf_stale" "$rr_light" "$rr_annot" "$rr_notes" "$rr_xy" "$rr_held"; do
  [ -e "$q" ] || fail "S1103 — the reporter removed $q"
done

# --- A108 addendum 3 rule R (P5): a run reads one repository; the API, the checkout's origin and each clone's origin must agree ------
# A clone whose commits a merged PR head of this repository holds, and a registry that reads `due` for it: any run that cannot
# show that the hosting service's repository is the checkout's origin reads nothing from the service.
SCQ="$W/scan-repo"; mkdir -p "$SCQ"   # a scan directory of its own, for the same reason
rr_issue 1330 open; rr_pr 130 closed yes feature/1330-a main
sq_r="$(rr_clone_in "$SCQ" sq-r)"; rr_record 1330 clone "$sq_r" item; rr_commit "$sq_r" c1; rr_commit "$sq_r" c2; rr_pr_head "$sq_r" 130
rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
expect_result complete "S1103 repository control"
expect_due "$sq_r" "S1103 control: with the API and the checkout agreeing, the merged PR's head preserves the clone's commits: due"
gh_calls_ok() { # desc -> a failure when the reporter asked the hosting service anything but which repository its {owner}/{repo} calls resolve to
  local bad
  bad="$(grep -v -F -e '"repos/{owner}/{repo}"' "$FIX/calls.jsonl")"
  [ -z "$bad" ] || fail "$1 — gh was asked a call other than the repository's: $(head -n 1 <<<"$bad")"
  bad="$(grep -F -e '"repos/{owner}/{repo}/' -e '"user"' "$FIX/calls.jsonl")"
  [ -z "$bad" ] || fail "$1 — gh was asked for a registry, an issue, a PR list or the login: $(head -n 1 <<<"$bad")"
}
nothing_read() { # desc [needle...] -> a failure unless the run printed only result=incomplete, made no gh read but the repository's, and said so on stderr (naming each needle)
  local d="$1" n; shift
  [ "$out" = "result=incomplete" ] || fail "S1103 — $d: expected the output to be exactly 'result=incomplete', got: $(printf '%s' "$out" | head -n 3 | tr '\n' '|')"
  gh_calls_ok "S1103 $d"
  [ -n "$err" ] || fail "S1103 — $d: the run said nothing on stderr (a note is expected)"
  for n in "$@"; do case "$err" in *"$n"*) ;; *) fail "S1103 — $d: the note does not name $n: $(printf '%s' "$err" | head -n 2)" ;; esac; done
}
: > "$FIX/calls.jsonl"
RR_CLONE_URL="$W/other.git" rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
nothing_read "the API names another repository than the checkout's origin" "$ORIGIN" "$W/other.git"
: > "$FIX/calls.jsonl"
GH_REPO=Other/repo rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
nothing_read "GH_REPO makes the {owner}/{repo} calls resolve to another repository" "$ORIGIN" "$W/Other-repo.git"
: > "$FIX/calls.jsonl"
RR_REPO_FAIL=1 rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
nothing_read "the API's answer is unreadable"
: > "$FIX/calls.jsonl"
RR_CLONE_URL='' rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
nothing_read "the API answers with no clone URL"
"$G" init -q "$W/no-origin"
: > "$FIX/calls.jsonl"
rr_run --cwd "$W/no-origin" --session "$RR_SESSION" --scan "$SCQ" 1330
nothing_read "the checkout has no origin to compare"
rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
expect_due "$sq_r" "S1103 control: the matching repository reads as before once the mismatch is gone"
[ -e "$sq_r" ] || fail "S1103 — the reporter removed $sq_r"

# --- review r1 finding 4, as rule R point 3 states it: a clone is judged against the remote tips only when its own origin is the checkout's ---
# The reporter reads which PR numbers merged from its own repository; refs/pull/<n>/head of the clone's own origin is a
# different repository's PR <n>. A clone of another origin is not judged against the tips of this repository, and it never
# starts a transport of its own (the tips come from the reporter's one ls-remote): unverifiable:ls-remote, kept, run incomplete.
"$G" clone -q --bare "$ORIGIN" "$W/other.git" 2>/dev/null
mkother() { # issue name pr ref -> a recorded clone of the other repository; its one commit beyond main is held only by <ref> of that repository
  p="$SCRATCH/$2"; "$G" clone -q "$W/other.git" "$p" 2>/dev/null; "$G" -C "$p" checkout -q -b "wip/726-$2"
  rr_record "$1" clone "$p" item; rr_commit "$p" only-here; "$G" -C "$p" push -q origin "HEAD:$4"
}
rr_issue 1326 open; rr_pr 126 closed yes feature/1326-a main; mkother 1326 mm-pr 126 refs/pull/126/head;      mm_pr="$p"
rr_issue 1327 open; rr_pr 127 closed yes feature/1327-a main; mkother 1327 mm-head 127 refs/heads/wip/1327-a; mm_head="$p"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1326 1327
expect_result incomplete "S1103 another repository's clones: their tips are not read, so the probe that needs them could not run"
expect_keep "$mm_pr" unverifiable:ls-remote "S1103 a merged PR 126 of this repository does not preserve what another repository's refs/pull/126/head holds: kept, not judged"
expect_keep "$mm_head" unverifiable:ls-remote "S1103 a clone of another origin is not judged against this repository's remote heads either (replaces the round 1 control)"
for q in "$mm_pr" "$mm_head"; do [ -e "$q" ] || fail "S1103 — the reporter removed $q"; done
# (the control, the clone of this repository's origin that a merged PR's head holds, is `a` of order A and `sq-r` above: both due)

# --- A108 addendum 9, falsifier 79: the remote advertisement decides, independently of local tracking refs, squash trees and dispositions -------
# A commit of a local branch or of a detached HEAD is preserved only when a tip that the remote advertises holds it. A remote-tracking ref that holds
# it (a stale copy), a squash commit on the published main branch with the same change and a valid disposition for the clone are each insufficient, alone
# and together. Eight clones vary the advertisement, the tracking ref and the squash commit independently, four more add a valid disposition to the rows
# that no advertised tip holds, and one more holds its commit on a detached HEAD with a disposition. Every row is a merged item of the running session,
# so only the commit check decides. Each arm is green at the current code (the reporter's proof already answers from the advertisement alone) and names
# itself so: the matrix keeps the in-folder proof of the rewrite honest about what counts.
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1103
SCM="$W/scan-matrix"; mkdir -p "$SCM" "$W/work"
"$G" clone -q "$ORIGIN" "$W/work/sqmain" 2>/dev/null
MX_N=0; mx_p=(); mx_adv=(); mx_sha=(); mx_trk=(); mx_sq=(); mx_sqsha=(); mx_id=()
mx() { # adv trk sq disp [detached] -> a recorded clone of a merged item with one commit of its own; $p is its path, mx_p[n] and mx_adv[n] the row
  local n="$MX_N" id sha
  MX_N=$((MX_N + 1)); id=$((1400 + n))
  rr_issue "$id" open; rr_pr "$((id - 1200))" closed yes "feature/$id-a" main
  p="$(rr_clone_in "$SCM" "mx-$n")"; rr_record "$id" clone "$p" item
  [ "${5:-}" != detached ] || "$G" -C "$p" checkout -q --detach
  echo "row $n" > "$p/g-$n"; "$G" -C "$p" add "g-$n"; rr_commit "$p" "row-$n"; sha="$(rr_head "$p")"
  mx_sha[$n]="$sha"; mx_id[$n]="$id"; mx_trk[$n]="$2"; mx_sq[$n]="$3"
  [ "$1" != 1 ] || "$G" -C "$p" push -q origin "$sha:refs/heads/wip/$id-adv"
  [ "$2" != 1 ] || "$G" -C "$p" update-ref "refs/remotes/origin/wip/$id-trk" "$sha"
  if [ "$3" = 1 ]; then   # the squash commit of the same change on the published main, another commit that no ref of the clone holds
    "$G" -C "$W/work/sqmain" pull -q --ff-only 2>/dev/null
    echo "row $n" > "$W/work/sqmain/g-$n"; "$G" -C "$W/work/sqmain" add "g-$n"; "$G" -C "$W/work/sqmain" commit -q -m "squash of row $n"
    "$G" -C "$W/work/sqmain" push -q origin HEAD:refs/heads/main
    mx_sqsha[$n]="$("$G" -C "$W/work/sqmain" rev-parse HEAD)"
  fi
  [ "$4" != 1 ] || rr_log "$id" "resource-disposition: path=$p disposition=discard decision=$URL"
  mx_p[$n]="$p"; mx_adv[$n]="$1"
}
mx 0 0 0 0; mx 0 1 0 0; mx 0 0 1 0; mx 0 1 1 0     # no advertised tip holds the commit
mx 1 0 0 0; mx 1 1 0 0; mx 1 0 1 0; mx 1 1 1 0     # an advertised branch holds it
mx 0 0 0 1; mx 0 1 0 1; mx 0 0 1 1; mx 0 1 1 1     # the same four with a valid disposition
mx 0 0 0 1 detached                                 # a detached HEAD, a disposition
mx 1 0 0 0 detached                                 # a detached HEAD that an advertised branch holds
# Premises, asserted (a failure with `premise broken` otherwise): the remote OIDs, the tracking ref, the squash commit and the owner's own status are what each row says.
adv_mx="$("$G" ls-remote "$ORIGIN" 2>/dev/null)"
[ -n "$adv_mx" ] || fail "S1103 premise broken — the origin advertises nothing"
for ((i = 0; i < MX_N; i++)); do
  sha="${mx_sha[$i]}"; p="${mx_p[$i]}"; id="${mx_id[$i]}"
  if [ "${mx_adv[$i]}" = 1 ]; then
    grep -q "^${sha}[[:space:]]" <<<"$adv_mx" || fail "S1103 premise broken — row $i: the origin advertises no ref at the clone's commit $sha"
  else
    ! "$G" -C "$ORIGIN" cat-file -e "$sha^{commit}" 2>/dev/null || fail "S1103 premise broken — row $i: the origin holds the clone's commit $sha, so an advertised tip may reach it"
  fi
  tr_sha="$("$G" -C "$p" rev-parse --verify -q "refs/remotes/origin/wip/$id-trk" 2>/dev/null || true)"
  if [ "${mx_trk[$i]}" = 1 ]; then
    [ "$tr_sha" = "$sha" ] || fail "S1103 premise broken — row $i: the tracking ref does not hold the clone's commit"
  else
    [ -z "$tr_sha" ] || fail "S1103 premise broken — row $i: a tracking ref exists where the row has none"
  fi
  if [ "${mx_sq[$i]}" = 1 ]; then
    [ "$("$G" -C "$ORIGIN" show "refs/heads/main:g-$i" 2>/dev/null)" = "row $i" ] || fail "S1103 premise broken — row $i: the published main holds no squash commit with the same change"
    [ -n "${mx_sqsha[$i]:-}" ] && [ "${mx_sqsha[$i]}" != "$sha" ] || fail "S1103 premise broken — row $i: the squash commit is the clone's own commit"
    ! "$G" -C "$p" cat-file -e "${mx_sqsha[$i]}^{commit}" 2>/dev/null || fail "S1103 premise broken — row $i: the clone holds the squash commit, which only the published main should"
  fi
  own="$(GIT_OPTIONAL_LOCKS=0 "$G" -C "$p" status --porcelain=v1 2>&1)"; own_rc=$?
  { [ "$own_rc" = 0 ] && [ -z "$own" ]; } || fail "S1103 premise broken — row $i: the owner's git status in $p exits $own_rc and prints '$own', not 0 and nothing"
done
MXIDS=""; for ((i = 0; i < MX_N; i++)); do MXIDS="$MXIDS $((1400 + i))"; done
# shellcheck disable=SC2086
rr_run --session "$RR_SESSION" --scan "$SCM" $MXIDS
expect_rc 0 "S1103 the advertisement matrix"
expect_result complete "S1103 the advertisement matrix: every read could run"
expect_no_unsupported "S1103 the advertisement matrix"
for ((i = 0; i < MX_N; i++)); do
  if [ "${mx_adv[$i]}" = 1 ]; then
    expect_due "${mx_p[$i]}" "S1103 control, green now: row $i, a commit that an advertised branch holds is preserved whatever the tracking ref and the squash commit say"
  else
    expect_keep "${mx_p[$i]}" local-commits "S1103 control, green now: row $i, a commit that no advertised tip holds keeps the clone, whatever a tracking ref, a squash commit with the same change or a valid disposition say"
  fi
  [ -e "${mx_p[$i]}" ] || fail "S1103 — the reporter removed ${mx_p[$i]}"
done

# --- falsifier 79, the role root: a commit of a role clone that no advertised tip holds keeps its holder; the holder's own tracking refs and a valid disposition for the holder never
# supply preservation, and the same commit held by an advertised branch is preserved even next to a disposition. Each arm is green at the current code and says so.
rr_issue 1420 open; rr_pr 230 closed yes feature/1420-a main; mkr 1420 rd-disp 230; rd_disp="$p"; rd_disp_sha="$(rr_role_commit "$r" >/dev/null; rr_head "$r")"
rr_log 1420 "resource-disposition: path=$rd_disp disposition=discard decision=$URL"
rr_issue 1421 open; rr_pr 231 closed yes feature/1421-a main; mkr 1421 rd-trk 231; rd_trk="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"; rd_trk_sha="$(rr_head "$r")"
"$G" -C "$p" update-ref refs/remotes/origin/wip/1421-trk "$rd_trk_sha"
rr_issue 1422 open; rr_pr 232 closed yes feature/1422-a main; mkr 1422 rd-adv 232; rd_adv="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"; rd_adv_sha="$(rr_head "$r")"
"$G" -C "$p" push -q origin "$rd_adv_sha:refs/heads/wip/1422-adv"
rr_log 1422 "resource-disposition: path=$rd_adv disposition=discard decision=$URL"
adv_rd="$("$G" ls-remote "$ORIGIN" 2>/dev/null)"
# premises, asserted: what the origin advertises, and the owner's own status in each holder and each role clone
for rd in "$rd_disp_sha:no:the role commit of rd-disp" "$rd_trk_sha:no:the role commit of rd-trk" "$rd_adv_sha:yes:the role commit of rd-adv"; do
  rd_sha="${rd%%:*}"; rd_rest="${rd#*:}"; rd_want="${rd_rest%%:*}"; rd_what="${rd_rest#*:}"
  if [ "$rd_want" = yes ]; then grep -q "^${rd_sha}[[:space:]]" <<<"$adv_rd" || fail "S1103 premise broken — $rd_what ($rd_sha) is not advertised by the origin"
  else ! "$G" -C "$ORIGIN" cat-file -e "$rd_sha^{commit}" 2>/dev/null || fail "S1103 premise broken — $rd_what ($rd_sha) is held by the origin, so an advertised tip may reach it"; fi
done
for q in "$rd_disp" "$rd_trk" "$rd_adv"; do
  own="$(GIT_OPTIONAL_LOCKS=0 "$G" -C "$q" status --porcelain=v1 2>&1)"; own_rc=$?
  { [ "$own_rc" = 0 ] && [ -z "$own" ]; } || fail "S1103 premise broken — the owner's git status in $q exits $own_rc and prints '$own', not 0 and nothing"
done
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1420 1421 1422
expect_rc 0 "S1103 the role roots"
expect_result complete "S1103 the role roots: every read could run"
expect_no_unsupported "S1103 the role roots"
expect_keep "$rd_disp" role-clone:local-commits "S1103 control, green now: a role clone's commit that no advertised tip holds keeps its holder, though a valid disposition names the holder"
expect_keep "$rd_trk" role-clone:local-commits "S1103 control, green now: a role clone's commit that only the holder's tracking ref holds keeps its holder, a local tracking ref supplies no preservation"
expect_due "$rd_adv" "S1103 control, green now: a role clone's commit that an advertised branch holds is preserved, a disposition for the holder next to it changes nothing"
for q in "$rd_disp" "$rd_trk" "$rd_adv"; do [ -e "$q" ] || fail "S1103 — the reporter removed $q"; done

leak_dir_empty "$LEAK" "S1103"
test_done
