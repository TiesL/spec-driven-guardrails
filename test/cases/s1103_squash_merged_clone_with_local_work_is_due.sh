#!/usr/bin/env bash
# S1103 — a clone whose item's PR is merged (squash or not, the WIP ref and the PR branch deleted or never there) is due whatever Git state it holds: a commit that no ref anywhere holds, a commit that only a tag, a note, another ref, a stash entry or a detached HEAD holds, a launcher-made role clone's own commits, a dirty tree; none of it is read, preserved or counted, and no Git runs in a scanned folder; a run still reads one repository (the API's and the checkout's origin must agree, and a run that cannot show it reads nothing from the hosting service); the running clone's own record is kept with reason self (#1065 AC1, AC3, AC4; Decision 143; A108 addendum 10, rule R)
# Covers: F89
#
# The merged PR head is created on the fixture origin the way GitHub keeps it, as refs/pull/<n>/head (a push of the clone's HEAD to that ref); the PR
# branch and the WIP ref are never created in order A and are deleted in order B. Every record has the running session as its owner. A108 addendum 10
# (Decision 143), the design this case pins: the verdict of a recorded folder follows its PR and the session list only; the commits that a clone holds are
# nobody's check, because the whole folder moves to the Trash intact and the week's retention is the safety net. What stays from addendum 3 is rule R's
# repository agreement (the API, the checkout's origin; the clone's own origin is no longer read) and the self keep (a record of the running clone, and a record
# that contains the checkout or lies inside it, are handled as before). Not asserted: the order of reasons beyond tokens, the wording of the note for a rejected record.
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
not_on_origin() { # clone desc -> a failure when the origin already holds the commit that the clone's HEAD names (the premise of a local-only commit)
  ! "$G" -C "$ORIGIN" cat-file -e "$(rr_head_of "$1")^{commit}" 2>/dev/null || fail "S1103 premise broken — $2: the origin holds the commit of $(basename "$1"), so it is not local-only"
}
no_git_in() { # desc dir... -> a failure when a Git call had one of the directories (or anything below) as its working directory, -C, --git-dir, --work-tree, GIT_DIR or GIT_WORK_TREE
  local d="$1" into; shift
  into="$(rr_git_into "$@")"
  [ -z "$into" ] || fail "S1103 — $d: Git ran in or at a scanned folder: $(printf '%s' "$into" | head -n 2 | tr '\n' '|')"
}

# --- order A: the PR branch and the WIP ref never exist on the origin, only the merged PR's head ------------------
rr_issue 1301 open; rr_pr 101 closed yes feature/1301-a main;   mkc 1301 sq-a; a="$p"; rr_pr_head "$a" 101
rr_issue 1302 open; rr_pr 102 closed yes feature/1302-d main;   mkc 1302 sq-d; d="$p"; rr_pr_head "$d" 102; rr_commit "$d" extra
rr_issue 1303 open; rr_pr 103 open no feature/1303-e main;      mkc 1303 sq-e; e="$p"; rr_pr_head "$e" 103
rr_issue 1304 closed; rr_pr 104 closed no feature/1304-f main;  mkc 1304 sq-f; f="$p"; rr_pr_head "$f" 104
rr_issue 1305 open; rr_pr 105 closed yes feature/1305-g main;   mkc 1305 sq-g; g="$p"
rr_issue 1306 open; rr_pr 106 closed yes feature/1306-h main;   mkc 1306 sq-h; h="$p"
mkdir -p "$W/work"; "$G" clone -q "$ORIGIN" "$W/work/tipsrc" 2>/dev/null; rr_commit "$W/work/tipsrc" other-work; rr_pr_head "$W/work/tipsrc" 106   # a tip the clone does not have
not_on_origin "$d" "order A, d"; not_on_origin "$g" "order A, g"; not_on_origin "$h" "order A, h"

rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1301 1302 1303 1304 1305 1306
expect_rc 0 "S1103 order A"
expect_result complete "S1103 order A: nothing about the commits is read, so nothing can fail"
expect_no_unsupported "S1103"
expect_due "$a" "S1103 a merged PR whose head holds the clone's commits: due (as before)"
expect_due "$d" "S1103 a commit beyond the merged PR head that no ref holds is no reason: due (Decision 143)"
expect_keep "$e" not-due "S1103 control: the PR of this item is open: not-due, whatever the clone holds"
expect_due "$f" "S1103 a closed-unmerged PR: due, as a merged one"
expect_due "$g" "S1103 a merged PR with no advertised head and two local commits: due"
expect_due "$h" "S1103 a merged PR head whose tip is not in the clone: due"
no_git_in "S1103 order A" "$SCRATCH"
for q in "$a" "$d" "$e" "$f" "$g" "$h"; do [ -e "$q" ] || fail "S1103 — the reporter removed $q"; done

# --- order B: the WIP ref is still there, then deleted in the same fixture ----------------------------------------
rr_issue 1307 open; rr_pr 107 closed yes feature/1307-b main;   mkc 1307 sq-b; b="$p"; rr_pr_head "$b" 107; rr_push_ref "$b" wip/1307-b
rr_issue 1308 open; rr_pr 108 closed yes feature/1308-c main;   mkc 1308 sq-c; c="$p"; rr_pr_head "$c" 108; rr_commit "$c" beyond; rr_push_ref "$c" wip/1308-c
rr_issue 1309 open; rr_pr 109 closed yes feature/1309-i main;   mkc 1309 sq-i; i="$p"; rr_pr_head "$i" 109; rr_push_ref "$i" wip/1309-i; rr_commit "$i" extra

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1307 1308 1309
expect_result complete "S1103 order B, WIP refs present"
expect_due "$b" "S1103 WIP ref and merged PR head both hold the commits: due"
expect_due "$c" "S1103 a commit beyond the PR head that only the WIP ref holds: due"
expect_due "$i" "S1103 an extra commit on no ref with the WIP ref present: due (Decision 143: no commit check)"

rr_origin_ref_delete refs/heads/wip/1307-b
rr_origin_ref_delete refs/heads/wip/1308-c
rr_origin_ref_delete refs/heads/wip/1309-i
not_on_origin "$i" "order B, i after the WIP ref is deleted"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1307 1308 1309
expect_result complete "S1103 order B, WIP refs deleted"
expect_due "$b" "S1103 after the WIP ref is deleted (the squash merge's branch deletion) the clone is due"
expect_due "$c" "S1103 after the WIP ref is deleted the commit beyond the PR head, now on no ref, still does not keep the clone"
expect_due "$i" "S1103 an extra commit on no ref with the WIP ref deleted: due"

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

# --- a launcher-made role clone inside a merged clone travels with it: its own commits are no reason ---------------------------
mkr() { # issue name pr -> a recorded clone (own session) with two commits that merged PR <pr>'s head holds; its role clone is in $r
  mkc "$1" "$2"; rr_pr_head "$p" "$3"; r="$(rr_role_clone "$p" "$1" Review)"
  [ -d "$r/.git" ] || fail "S1103 — the fixture could not make a role clone for $2"
}
rr_issue 1320 open; rr_pr 120 closed yes feature/1320-a main; mkr 1320 rl-clean 120;   rl_clean="$p"
rr_issue 1321 open; rr_pr 121 closed yes feature/1321-a main; mkr 1321 rl-commit 121;  rl_commit="$p"; rr_role_commit "$r"; rr_role_edit "$r"
rr_issue 1322 open; rr_pr 122 closed yes feature/1322-a main; mkr 1322 rl-fetched 122; rl_fetched="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
rr_issue 1323 open; rr_pr 123 closed yes feature/1323-a main; mkr 1323 rl-pushed 123;  rl_pushed="$p"; rr_role_commit "$r"; rr_role_fetch "$p" "$r"
"$G" -C "$p" push -q origin "$(rr_head "$r"):refs/heads/wip/1323-a"                     # a remote head holds the role clone's commit, for now
rr_issue 1326 open; rr_pr 126 closed yes feature/1326-a main; mkr 1326 rl-stash 126;   rl_stash="$p"; rr_role_stash "$r"; rr_role_lock "$r" index.lock
rr_origin_ref_delete refs/heads/wip/1323-a                                              # the squash merge deleted it: the role clone's commit is on no ref now
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1320 1321 1322 1323 1326
expect_rc 0 "S1103 role clones"
expect_result complete "S1103 role clones: nothing in them is read"
expect_no_unsupported "S1103 role clones"
for q in "$rl_clean" "$rl_commit" "$rl_fetched" "$rl_pushed" "$rl_stash"; do
  expect_due "$q" "S1103 a clone whose role clone holds a commit, an edit, a stash entry or a lock of its own is due: $(basename "$q")"
  [ -e "$q" ] || fail "S1103 — the reporter removed $q"
done
no_git_in "S1103 role clones" "$SCRATCH"

# --- every kind of ref and Git state that once held work back is no reason (A108 addendum 3 rule C is retired) ----------------
# Each row is a recorded clone of a merged item (own session) whose one commit is held by one such ref, by a stash entry or by a detached HEAD, and by no branch.
SCR="$W/scan-refs"; mkdir -p "$SCR"
mkref() { # issue name kind -> $p: a recorded clone with one commit that only a ref (or a stash, or a detached HEAD) of that kind holds
  local sha
  rr_issue "$1" open; rr_pr "$(( $1 - 1200 ))" closed yes "feature/$1-a" main
  p="$(rr_clone_in "$SCR" "$2")"; rr_record "$1" clone "$p" item
  case "$3" in
    held) "$G" -C "$p" tag "t-$2" HEAD ;;
    notes) "$G" -C "$p" notes --ref=x add -m "note of $2" HEAD ;;
    stash) echo "stashed $2" >> "$p/f"; "$G" -C "$p" stash -q ;;
    detached) "$G" -C "$p" checkout -q --detach; rr_commit "$p" only-detached ;;
    *) rr_commit "$p" only-here; sha="$(rr_head "$p")"
       case "$3" in
         light) "$G" -C "$p" tag "t-$2" "$sha" ;;
         annot) "$G" -C "$p" tag -a -m "tag $2" "t-$2" "$sha" ;;
         xy) "$G" -C "$p" update-ref refs/x/y "$sha" ;;
         codex) "$G" -C "$p" update-ref refs/remotes/codex-role/9/abc "$sha" ;;
         stale) "$G" -C "$p" update-ref refs/remotes/origin/gone "$sha" ;;
         twin) "$G" -C "$p" tag "t-$2" "$sha"; "$G" -C "$p" push -q origin "refs/tags/t-$2" ;;
       esac
       "$G" -C "$p" reset -q --hard HEAD~1 ;;
  esac
}
mkrefr() { # issue name kind -> $p, $r: a recorded clone with a clean launcher-made role clone whose one commit only a ref of that kind in the role clone holds
  local sha
  rr_issue "$1" open; rr_pr "$(( $1 - 1200 ))" closed yes "feature/$1-a" main
  p="$(rr_clone_in "$SCR" "$2")"; rr_record "$1" clone "$p" item; r="$(rr_role_clone "$p" "$1" Review)"
  [ -d "$r/.git" ] || fail "S1103 — the fixture could not make a role clone for $2"
  rr_role_commit "$r"; sha="$(rr_head "$r")"
  case "$3" in
    light) "$G" -C "$r" tag "t-$2" "$sha" ;;
    xy) "$G" -C "$r" update-ref refs/x/y "$sha" ;;
  esac
  "$G" -C "$r" reset -q --hard HEAD~1
}
mkrefr 1350 rr-light light;  rr_light="$p"
mkrefr 1353 rr-xy xy;        rr_xy="$p"
mkref 1340 rf-light light;   rf_light="$p"
mkref 1341 rf-annot annot;   rf_annot="$p"
mkref 1342 rf-notes notes;   rf_notes="$p"
mkref 1343 rf-xy xy;         rf_xy="$p"
mkref 1344 rf-codex codex;   rf_codex="$p"
mkref 1345 rf-held held;     rf_held="$p"
mkref 1346 rf-twin twin;     rf_twin="$p"
mkref 1349 rf-stale stale;   rf_stale="$p"
mkref 1360 rf-stash stash;   rf_stash="$p"
mkref 1361 rf-detached detached; rf_detached="$p"
# premises, asserted: the rows hold what they say
[ "$("$G" -C "$rf_stash" stash list | grep -c .)" = 1 ] || fail "S1103 premise broken — rf-stash has no stash entry"
[ "$("$G" -C "$rf_detached" rev-parse --abbrev-ref HEAD)" = HEAD ] || fail "S1103 premise broken — rf-detached is not on a detached HEAD"
not_on_origin "$rf_detached" "rf-detached"
[ "$("$G" -C "$rf_light" rev-parse -q --verify "refs/tags/t-rf-light^{commit}")" != "$(rr_head_of "$rf_light")" ] || fail "S1103 premise broken — the tag of rf-light holds no commit beyond HEAD"
! "$G" -C "$ORIGIN" cat-file -e "$("$G" -C "$rf_light" rev-parse -q --verify "refs/tags/t-rf-light^{commit}")^{commit}" 2>/dev/null || fail "S1103 premise broken — the origin holds the commit that only the tag of rf-light holds"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCR" 1340 1341 1342 1343 1344 1345 1346 1349 1350 1353 1360 1361
expect_rc 0 "S1103 refs"
expect_result complete "S1103 refs: nothing about refs is read, so nothing can fail"
expect_no_unsupported "S1103 refs"
for q in "$rf_light" "$rf_annot" "$rf_notes" "$rf_xy" "$rf_codex" "$rf_held" "$rf_twin" "$rf_stale" "$rf_stash" "$rf_detached" "$rr_light" "$rr_xy"; do
  expect_due "$q" "S1103 a commit that only a ref, a note, a stash entry or a detached HEAD holds is no reason: due ($(basename "$q"))"
  [ -e "$q" ] || fail "S1103 — the reporter removed $q"
done
no_git_in "S1103 refs" "$SCR"

# --- A108 addendum 3 rule R: a run reads one repository; the API and the checkout's origin must agree -----------------------------
# A clone whose registry reads `due`: any run that cannot show that the hosting service's repository is the checkout's origin reads nothing from the service.
SCQ="$W/scan-repo"; mkdir -p "$SCQ"   # a scan directory of its own
rr_issue 1330 open; rr_pr 130 closed yes feature/1330-a main
sq_r="$(rr_clone_in "$SCQ" sq-r)"; rr_record 1330 clone "$sq_r" item; rr_commit "$sq_r" c1; rr_commit "$sq_r" c2; rr_pr_head "$sq_r" 130
rr_run --session "$RR_SESSION" --scan "$SCQ" 1330
expect_result complete "S1103 repository control"
expect_due "$sq_r" "S1103 control: with the API and the checkout agreeing, the clone of a merged PR is due"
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

# --- a clone of another repository is no special case now: its origin is not read, so it is due by its own item's PR -----------------
# (before Decision 143 the reporter read the clone's origin and kept a clone of another origin, unverifiable:ls-remote)
"$G" clone -q --bare "$ORIGIN" "$W/other.git" 2>/dev/null
SCO="$W/scan-other"; mkdir -p "$SCO"
mkother() { # issue name pr ref -> a recorded clone of the other repository; its one commit beyond main is held only by <ref> of that repository
  p="$SCO/$2"; "$G" clone -q "$W/other.git" "$p" 2>/dev/null; "$G" -C "$p" checkout -q -b "wip/726-$2"
  rr_record "$1" clone "$p" item; rr_commit "$p" only-here; "$G" -C "$p" push -q origin "HEAD:$4"
}
rr_issue 1327 open; rr_pr 127 closed yes feature/1327-a main; mkother 1327 mm-head 127 refs/heads/wip/1327-a; mm_head="$p"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCO" 1327
expect_rc 0 "S1103 another repository's clone"
expect_result complete "S1103 a clone of another origin: its origin is not read, so no transport can fail"
expect_due "$mm_head" "S1103 a clone of another origin is due by its own item's merged PR (red while the reporter judges it against this repository's tips)"
no_git_in "S1103 a clone of another origin" "$SCO"
[ -e "$mm_head" ] || fail "S1103 — the reporter removed $mm_head"

leak_dir_empty "$LEAK" "S1103"
test_done
