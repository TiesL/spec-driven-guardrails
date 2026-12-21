#!/usr/bin/env bash
# S1130 — a folder that cannot move intact is kept trash:not-movable-intact, and for that reason alone: a registered linked worktree (its private git directory lies outside the folder, whatever that directory holds and whatever the worktree's own state is), a standalone stash SHA, and a clone whose git directory a gitfile or a link puts outside the folder are never due, never moved, and report no Git evidence; a clone or role clone whose OWN git directory holds anything at all (a deinitialised submodule, a stopped rebase with an autostash, a stopped merge, unlisted names, a lock file, the role handoff artifacts) moves whole and is due (#1065; Decision 143; A108 addendum 10 "Reporter" (whole-folder moveability) and the S1130-S1135 row of its handoff table; the rule-L inventory of addenda 4, 5 and 9 is retired)
# Covers: F89, F90
#
# Design (Decision 143, addendum 10): "Check whole-folder moveability using the recorded kind and physical containment. A linked worktree with external Git data, a SHA-only stash, or a holder with known
# required storage outside the folder is `trash:not-movable-intact`. Reuse only the specific storage paths from `outside_layout` and `launcher_linked` for containment ... There is no Git-directory entry
# inventory or inspection of the data behind a link." So the one question about a folder's Git data is whether an intact move carries it. A git directory INSIDE the folder is carried whole, whatever is in it
# (the folder moves as it is; the Trash keeps it for at least seven days), so it decides nothing; a git directory OUTSIDE the folder is not carried, so the folder is not movable intact. S1114 holds the four
# launcher-storage positions (a link at the sdg-runs root, the issue, the run or the clone).
# Worlds (each run once; every premise is asserted, so that a red line is never a fixture fault):
#   1. registered linked worktrees of the reporter's checkout, each in a state that the retired inventory read (a clean one, one whose private directory holds a stopped merge, one with a ref under refs/worktree/
#      at a published commit, one with a ref that is the only holder of a commit, one with COMMIT_EDITMSG, ORIG_HEAD and FETCH_HEAD, one with an unpublished commit, an uncommitted edit and an untracked file) and a
#      standalone stash SHA of a merged item: each is kept trash:not-movable-intact and that is the ONLY reason (red now for every state that the inventory or the status read named: unread:git-dir,
#      local-commits, dirty); the cleaner makes zero Trash calls and removes nothing;
#   2. a recorded clone whose `.git` is a gitfile naming a directory outside the folder, and one whose `.git` is a link to a directory outside it: kept trash:not-movable-intact and for that reason alone (red now:
#      unverifiable:git beside it). (A pinned reading: the Architect names "a holder with known required storage outside the folder" and reuses the storage paths of `outside_layout`; a `.git` that is a gitfile
#      or a link is that storage. A link INSIDE `.git` (objects, refs, HEAD) is not pinned either way: no entry inventory.)
#   3. the intact passing controls: a clone with a deinitialised submodule whose git directory holds a commit that only it holds, a clone whose rebase stopped with an autostash (the work tree reads clean, the
#      stash list is empty, the only copy of the change is under .git/rebase-merge), a clone with a MERGE_HEAD beside REBASE_HEAD and AUTO_MERGE, a clone with an unlisted directory, an unlisted file and an
#      index.lock in its git directory, a holder whose launcher-made role clone holds the role handoff artifacts and an unlisted directory, and a plain clone: all are due (red now: unread:submodule,
#      unread:git-dir, active:lock, role-clone:unread); the unrecorded clone with a stopped rebase lists reasons=none (red now: unread:git-dir).
# Not asserted: the order of the reasons, any word printed on standard error, an unrecorded linked worktree's evidence, the verdict of a `.git` that is a file with no `gitdir:` line, a link inside `.git`.
# Review round 17 (#1065, `cleanup-unreadable-gitfile-counts-as-intact`), world 2b: the clone of world 2 whose gitfile names an external git directory, with that file made UNREADABLE (mode 000; premises: it is a regular
#   file, the external directory exists, the file read back while readable names it, and a read of it fails). With the file readable the verdict is world 2's (the control, green now). Unreadable, the reporter cannot show
#   that the Git data lies inside the folder and a move could leave it behind: the folder is a keep that names a reason (not pinned: trash:not-movable-intact or an unverifiable reason, so the run may end incomplete),
#   no due line, zero Trash calls from the cleaner, the folder in place with its identity and no success receipt (red now: it reads due and the move succeeds by every test the cleaner has). Not run by a user that reads a file with no permission bits.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
RR_CASE=S1130
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1130 — role-resources.sh is missing or not executable at the repository root"

mkrec() { # issue name dir -> a clone of the fixture origin in dir, recorded for the merged item <issue> (its PR is <issue>+1000): $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$(rr_clone_in "$3" "$2")"; rr_record "$1" clone "$p" item
}
mksm() { # issue name dir -> a clone of the branch that carries a submodule (its tip is published), recorded for the merged item: $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  mkdir -p "$3"; p="$3/$2"
  "$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$p" 2>/dev/null || fail "S1130 — the fixture could not clone the branch with the submodule for $2"
  rr_record "$1" clone "$p" item
}
mkwt() { # issue name -> a linked worktree of the reporter's checkout on wip/726-<name>, recorded for the merged item: $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$W/wts/$2"
  "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main >/dev/null 2>&1 || { fail "S1130 — the fixture could not add the linked worktree $2 to the reporter's checkout"; return 0; }
  rr_record "$1" worktree "$p" item
}
role() { # holder issue -> a role clone made the launcher's way: $rcl
  rcl="$(rr_role_clone "$1" "$2" Developer)"
  [ -d "$rcl/.git" ] || fail "S1130 — the fixture could not make a role clone of $1"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1130 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1130 $1"; expect_no_unsupported "S1130 $1"
}
listing() { printf '%s' "$(ls -A "$1" 2>&1 | tr '\n' ' ')"; }
plant() { # git-dir work-tree name... -> one file per name in the git directory, as git writes it while a command works: a tree id for AUTO_MERGE, a commit id for the others
  local g="$1" w="$2" n; shift 2
  for n in "$@"; do
    case "$n" in
      AUTO_MERGE) "$G" -C "$w" rev-parse 'HEAD^{tree}' > "$g/$n" 2>/dev/null ;;
      *) "$G" -C "$w" rev-parse HEAD > "$g/$n" 2>/dev/null ;;
    esac
    [ -s "$g/$n" ] || fail "S1130 — the fixture could not plant $n in $g"
  done
}
reads_clean() { # work-tree label -> the premise: the work tree reads clean for its owner, so that nothing but the git directory could decide a verdict
  [ -z "$("$G" -C "$1" status --porcelain 2>&1)" ] || fail "S1130 — premise broken: the work tree of $2 does not read clean for its owner: $("$G" -C "$1" status --porcelain 2>&1 | head -n 2 | tr '\n' '|')"
}
only_keep() { # path desc -> the verdict of the path is a keep whose one reason is trash:not-movable-intact
  expect_keep_only "$1" trash:not-movable-intact "$2"
}

# --- 1. registered linked worktrees and a standalone stash SHA: kept trash:not-movable-intact and for no other reason, whatever their state ----------------------
# 1a (controls, green now): a clean linked worktree, and one whose private directory holds what a commit that is undone and a fetch leave (COMMIT_EDITMSG, ORIG_HEAD, FETCH_HEAD), in a world that holds no
# stash and no other worktree: the keep for their storage outside the folder stands alone. 1b: the same two beside every state that the retired reads named (the shared stash list and the other worktrees'
# unpublished commits counted for them today), and the states themselves.
mkwt 3101 ctl-wt; wc="$p"
mkwt 3105 lst-wt; wl="$p"   # what a commit that is undone and a fetch leave in the private directory: COMMIT_EDITMSG, ORIG_HEAD, FETCH_HEAD
"$G" -C "$wl" commit -q --allow-empty -m "a commit that is then undone"; "$G" -C "$wl" reset -q --hard HEAD~1; "$G" -C "$wl" fetch -q origin >/dev/null 2>&1
rr_ctx_reset
rr_run --session "$RR_SESSION" 3101 3105
expect_rc 0 "S1130 world 1a"
expect_result complete "S1130 world 1a (a keep that names its reason is no incomplete run)"
quiet "world 1a"
only_keep "$wc" "S1130 world 1a control, green now: a clean linked worktree is kept for its storage outside the folder and for nothing else"
only_keep "$wl" "S1130 world 1a control, green now: COMMIT_EDITMSG, ORIG_HEAD and FETCH_HEAD in the private directory add no reason"
mkwt 3102 pm-wt; wm="$p"; wmg="$("$G" -C "$wm" rev-parse --absolute-git-dir)"; plant "$wmg" "$wm" REBASE_HEAD AUTO_MERGE MERGE_HEAD; reads_clean "$wm" pm-wt
mkwt 3103 pw-pub; wp="$p"; "$G" -C "$wp" update-ref refs/worktree/keep "$("$G" -C "$wp" rev-parse HEAD)"
wpg="$("$G" -C "$wp" rev-parse --absolute-git-dir)"
[ -f "$wpg/refs/worktree/keep" ] || fail "S1130 — premise broken: a ref under refs/worktree/ is not in the private directory of the linked worktree (it holds: $(listing "$wpg"))"
mkwt 3104 pw-work; ww="$p"
"$G" -C "$ww" commit -q --allow-empty -m "held by a per-worktree ref only"
"$G" -C "$ww" update-ref refs/worktree/keep "$("$G" -C "$ww" rev-parse HEAD)"
"$G" -C "$ww" reset -q --hard HEAD~1
wwg="$("$G" -C "$ww" rev-parse --absolute-git-dir)"
[ -f "$wwg/refs/worktree/keep" ] || fail "S1130 — premise broken: the per-worktree ref of pw-work is not in its private directory"
mkwt 3106 dirty-wt; wd="$p"
rr_commit "$wd" "unpublished"; echo edit >> "$wd/f"; echo note > "$wd/untracked-note.txt"
[ -n "$("$G" -C "$wd" status --porcelain 2>&1)" ] || fail "S1130 — premise broken: the work tree of dirty-wt reads clean: the arm shows nothing about a worktree with local work"
[ "$("$G" -C "$wd" rev-list --count origin/main..HEAD 2>/dev/null)" = 1 ] || fail "S1130 — premise broken: dirty-wt holds no commit that is not published"
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
st="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_issue 3107 open; rr_pr 4107 closed yes feature/3107-x main; rr_record 3107 stash "$st" item
rr_ctx_reset
rr_run --session "$RR_SESSION" 3101 3102 3103 3104 3105 3106 3107
expect_rc 0 "S1130 world 1b"
expect_result complete "S1130 world 1b (a keep that names its reason is no incomplete run)"
quiet "world 1b"
only_keep "$wc" "S1130 world 1b (red now: stash, local-commits): the shared stash list and the other worktrees' unpublished commits add no reason to a clean worktree (no stash and no ref is counted)"
only_keep "$wl" "S1130 world 1b (red now: stash, local-commits): the same for the worktree whose private directory holds COMMIT_EDITMSG, ORIG_HEAD and FETCH_HEAD"
only_keep "$wm" "S1130 world 1b (red now: unread:git-dir): a stopped merge (MERGE_HEAD) in the private directory is no inventory entry now: the keep for its storage stands alone"
only_keep "$wp" "S1130 world 1b (red now: unread:git-dir): a ref under refs/worktree/ at a published commit is no inventory entry now"
only_keep "$ww" "S1130 world 1b (red now: unread:git-dir): a ref under refs/worktree/ that is the only holder of a commit adds no reason (no ref is counted)"
only_keep "$wd" "S1130 world 1b (red now: dirty, local-commits): an unpublished commit, an uncommitted edit and an untracked file of the worktree add no reason (its status is never read)"
only_keep "$st" "S1130 world 1b (red now: stash): a standalone stash SHA of a merged item is kept for its storage in the stash list of the checkout, and for nothing else (the stash is not counted)"
# the action: a worktree or a stash is kept and never moved: the cleaner reads the reports and the Trash fake is never called
rr_ctx_reset
rr_cleaner "$RR_SESSION" 3101 3102 3103 3104 3105 3106 3107
[ "$(rr_trash_n)" = 0 ] || fail "S1130 world 1 — the cleanup called the Trash command $(rr_trash_n) times for registered linked worktrees and a stash: they have zero move attempts"
for q in "$wc" "$wm" "$wp" "$ww" "$wl" "$wd"; do [ -d "$q" ] || fail "S1130 world 1 — the cleanup removed the linked worktree $q"; done
[ "$("$G" -C "$MAIN" stash list | wc -l | tr -d ' ')" = 1 ] || fail "S1130 world 1 — the stash list of the reporter's checkout changed"
"$G" -C "$MAIN" stash drop -q 'stash@{0}'   # the fixture's own stash, not the cleaner's
for q in "$wc" "$wm" "$wp" "$ww" "$wl" "$wd"; do "$G" -C "$MAIN" worktree remove --force "$q" >/dev/null 2>&1 || fail "S1130 world 1 — the fixture could not remove the linked worktree $q again (the later worlds are runs of their own)"; done

# --- 2. a clone whose git directory lies outside the folder (a gitfile or a link at .git): kept trash:not-movable-intact and for no other reason ------------------
SC2="$W/scan2"; mkdir -p "$SC2"
mkrec 3111 s-gitfile "$SC2"; g1="$p"; mv "$g1/.git" "$W/sepgit-g1"; printf 'gitdir: %s\n' "$W/sepgit-g1" > "$g1/.git"
mkrec 3112 s-link "$SC2"; g2="$p"; mv "$g2/.git" "$W/gitreal-g2"; ln -s "$W/gitreal-g2" "$g2/.git"
[ -f "$g1/.git" ] && [ -d "$W/sepgit-g1" ] && [ ! -e "$g1/.git/HEAD" ] || fail "S1130 — premise broken: the git directory of s-gitfile is not outside its folder behind a gitfile"
[ -L "$g2/.git" ] && [ -d "$W/gitreal-g2" ] || fail "S1130 — premise broken: the git directory of s-link is not outside its folder behind a link"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC2" 3111 3112
expect_rc 0 "S1130 world 2"
expect_result complete "S1130 world 2 (red now: a recorded clone that cannot be read as a plain clone, unverifiable:git, ends the run incomplete)"
quiet "world 2"
only_keep "$g1" "S1130 world 2 (red now: unverifiable:git beside it): a gitfile that names a git directory outside the folder: the move would carry the pointer only"
only_keep "$g2" "S1130 world 2 (red now: unverifiable:git beside it): a link at .git to a git directory outside the folder: the move would carry the link only"
for q in "$g1" "$g2" "$W/sepgit-g1" "$W/gitreal-g2"; do [ -e "$q" ] || fail "S1130 world 2 — the reporter removed $q"; done
[ -z "$(rr_git_into "$g1" "$g2" "$W/sepgit-g1" "$W/gitreal-g2")" ] || fail "S1130 world 2 — git calls are aimed at the clones or at their external git directories: the first $(rr_git_into "$g1" "$g2" "$W/sepgit-g1" "$W/gitreal-g2" | head -n 1 | cut -f4 | cut -c1-100)"

# --- 2b. a clone whose gitfile cannot be READ: no proof that its Git data lies inside the folder (review round 17: cleanup-unreadable-gitfile-counts-as-intact) ---------------------------------------
# World 2 keeps a clone whose `.git` is a readable gitfile that names a directory outside the folder. The same clone with the same file made unreadable (mode 000) cannot show where its Git data lies: the move
# would carry the folder and the pointer and could leave the Git data behind, while the exit status, the absence of the source and the folder's inode all hold. It must be kept, by a named reason (which
# word is not pinned: trash:not-movable-intact or an unverifiable reason), never due, never moved, never given a success receipt. The run has a world of its own: the answer may end it incomplete. Order: the
# readable control first (the verdict that world 2 pins, for THIS folder), then the unreadable report, then the cleaner (which, red now, moves the folder). A user that reads a file with no permission
# bits (root) cannot make the arm: it says so.
named_keep() { # path desc -> the verdict of the path is a keep that names at least one reason (which word is not pinned)
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *) ;; *) fail "$2 — expected a keep, got: ${line//"$W"/…}"; return 0 ;; esac
  [ -n "$(rr_reasons "$line")" ] || fail "$2 — the keep names no reason: ${line//"$W"/…}"
}
if [ "$(id -u)" = 0 ]; then
  echo "S1130 world 2b: not run (this user reads a file with no permission bits)"
else
  SC2B="$W/scan2b"; mkdir -p "$SC2B"
  mkrec 3113 s-unread "$SC2B"; g3="$p"; mv "$g3/.git" "$W/sepgit-g3"; printf 'gitdir: %s\n' "$W/sepgit-g3" > "$g3/.git"
  { [ -f "$g3/.git" ] && [ ! -L "$g3/.git" ] && [ -f "$W/sepgit-g3/HEAD" ] && [ ! -e "$g3/.git/HEAD" ]; } || fail "S1130 world 2b premise — the git directory of s-unread is not outside its folder behind a gitfile"
  IFS= read -r gl < "$g3/.git"
  [ "$gl" = "gitdir: $W/sepgit-g3" ] || fail "S1130 world 2b premise — the gitfile does not name the external git directory: '$gl'"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC2B" 3113
  expect_rc 0 "S1130 world 2b control"
  expect_result complete "S1130 world 2b control"
  only_keep "$g3" "S1130 world 2b control, green now: with the gitfile readable the clone is kept trash:not-movable-intact (the verdict of world 2), and for that reason alone"
  chmod 000 "$g3/.git"
  if ( : < "$g3/.git" ) 2>/dev/null; then fail "S1130 world 2b premise — the gitfile can still be read after chmod 000: the arm shows nothing about an unreadable pointer"; fi
  { [ -f "$g3/.git" ] && [ ! -L "$g3/.git" ] && [ -f "$W/sepgit-g3/HEAD" ]; } || fail "S1130 world 2b premise — the gitfile or the external git directory is gone"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC2B" 3113
  expect_rc 0 "S1130 world 2b"
  quiet "world 2b"
  expect_no_due "S1130 world 2b (red now: a gitfile that cannot be read falls through as no outside storage)"
  named_keep "$g3" "S1130 world 2b (red now: due): a gitfile that cannot be read is no proof that the Git data lies inside the folder: the folder is kept, for a named reason"
  [ -z "$(rr_git_into "$g3" "$W/sepgit-g3")" ] || fail "S1130 world 2b — git calls are aimed at the clone or at its external git directory: the first $(rr_git_into "$g3" "$W/sepgit-g3" | head -n 1 | cut -f4 | cut -c1-100)"
  gid="$(rr_ident "$g3")"; n0="$(rr_trash_n)"
  SCRATCH="$SC2B" rr_cleaner "$RR_SESSION" 3113
  rr_zero_since "$n0" "S1130 world 2b (red now: the folder is due, so the move is made, and every check of its success holds): a clone whose pointer cannot be read has zero move attempts"
  { [ -d "$g3" ] && [ "$(rr_ident "$g3")" = "$gid" ]; } || fail "S1130 world 2b — the folder with the unreadable pointer is not in place with its identity"
  [ -z "$(rr_receipt "$g3")" ] || fail "S1130 world 2b (red now) — a success receipt names the folder whose pointer cannot be read: $(rr_receipt "$g3" | head -n 1)"
  [ -d "$W/sepgit-g3" ] || fail "S1130 world 2b — the external git directory is gone"
  [ ! -e "$g3/.git" ] || chmod 600 "$g3/.git"
fi

# --- 3. the intact passing controls: whatever a folder's own git directory holds, it moves whole --------------------------------------------------------
SUBSRC="$W/sub-src"; "$G" init -q "$SUBSRC"; echo s > "$SUBSRC/file"; "$G" -C "$SUBSRC" add file; "$G" -C "$SUBSRC" commit -qm sub
CARRIER="$(rr_clone_in "$W/carrier" c)"
if "$G" -C "$CARRIER" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 \
    && "$G" -C "$CARRIER" commit -q -m "add the submodule" && rr_push_ref "$CARRIER" wip/726-sm-pop; then :
else fail "S1130 — the fixture could not make a branch that carries a submodule"; fi
sm_work() { # clone -> the submodule is initialised, gets a commit that only its own git directory holds, and is deinitialised
  local c="$1"
  if ! "$G" -C "$c" -c protocol.file.allow=always submodule update --init -q >/dev/null 2>&1 || [ ! -e "$c/sub/.git" ]; then
    fail "S1130 — the fixture could not initialise the submodule in $c"; return 0
  fi
  if ! { "$G" -C "$c/sub" checkout -q -b local-work && echo local >> "$c/sub/file" && "$G" -C "$c/sub" add file \
         && "$G" -C "$c/sub" commit -q -m "work that only the submodule's git directory holds"; }; then
    fail "S1130 — the fixture could not commit in the submodule of $c"; return 0
  fi
  "$G" -C "$c" submodule deinit -q -f sub >/dev/null 2>&1 || { fail "S1130 — the fixture could not deinitialise the submodule of $c"; return 0; }
  [ -d "$c/.git/modules/sub" ] || fail "S1130 — premise broken: after submodule deinit the git directory of $c has no modules/sub (modules holds: $(listing "$c/.git/modules"))"
  "$G" --git-dir="$c/.git/modules/sub" rev-parse -q --verify refs/heads/local-work >/dev/null \
    || fail "S1130 — premise broken: the submodule's own git directory of $c lost its branch with the commit"
  reads_clean "$c" "$(basename "$c") after submodule deinit"
}
SEQ="$W/seq-edit.sh"; printf '#!/bin/sh\nsed "s/^pick /edit /" "$1" > "$1.new" && mv "$1.new" "$1"\n' > "$SEQ"; chmod +x "$SEQ"
rb_stop() { # clone -> its tip is published, then a rebase -i HEAD~1 stops at an edit step with --autostash on a dirty tree
  local c="$1"
  echo second > "$c/second.txt"
  if ! { "$G" -C "$c" add second.txt && "$G" -C "$c" commit -q -m second && rr_push_ref "$c" "wip/726-$(basename "$c")-pub"; }; then
    fail "S1130 — the fixture could not make and publish a second commit in $c"; return 0
  fi
  echo dirty >> "$c/f"
  GIT_SEQUENCE_EDITOR="$SEQ" GIT_EDITOR=true "$G" -C "$c" rebase -i --autostash HEAD~1 >/dev/null 2>&1
  [ -d "$c/.git/rebase-merge" ] || { fail "S1130 — the fixture could not stop a rebase in $c"; return 0; }
  reads_clean "$c" "$(basename "$c") with a stopped rebase"
  [ -z "$("$G" -C "$c" stash list 2>&1)" ] || fail "S1130 — premise broken: the autostash of a stopped rebase is in the stash list of $c"
  [ -n "$(cat "$c/.git/rebase-merge/autostash" 2>/dev/null)" ] || fail "S1130 — premise broken: no commit named by .git/rebase-merge/autostash in $c (entries of .git: $(listing "$c/.git"))"
}
SC3="$W/scan3"; mkdir -p "$SC3"
mksm 3121 sm-deinit "$SC3"; c1="$p"; sm_work "$c1"
mkrec 3122 rb-stopped "$SC3"; c2="$p"; rb_stop "$c2"
mkrec 3123 mg-head "$SC3"; c3="$p"; plant "$c3/.git" "$c3" REBASE_HEAD AUTO_MERGE MERGE_HEAD; reads_clean "$c3" mg-head
mkrec 3124 gd-unlisted "$SC3"; c4="$p"; mkdir "$c4/.git/sdg-unlisted-dir"; echo x > "$c4/.git/sdg-unlisted-dir/note"; echo x > "$c4/.git/sdg-unlisted-file"; : > "$c4/.git/index.lock"
mkrec 3125 rc-art "$SC3"; c5="$p"; role "$c5" 3125
printf '{"artifact":1}\n' > "$rcl/.git/implementation-3125-evidence.json"; printf 'x\n' > "$rcl/.git/issue-3125-body.md"; printf 'x\n' > "$rcl/.git/pr-3125-body-attempt.patch"
mkdir "$rcl/.git/sdg-unlisted-rolecl"; echo x > "$rcl/.git/sdg-unlisted-rolecl/note"
mkrec 3126 ctl-clone "$SC3"; c6="$p"
u3="$(rr_clone_in "$SC3" u-rb-stopped)"; rb_stop "$u3"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC3" 3121 3122 3123 3124 3125 3126
expect_rc 0 "S1130 world 3"
expect_result complete "S1130 world 3"
quiet "world 3"
expect_due "$c1" "S1130 world 3 (red now: unread:submodule): a deinitialised submodule keeps its git directory under modules, and it travels with the folder"
expect_due "$c2" "S1130 world 3 (red now: unread:git-dir): a rebase stopped with an autostash holds the only copy of a change under rebase-merge, and it travels with the folder"
expect_due "$c3" "S1130 world 3 (red now: unread:git-dir): a stopped merge (MERGE_HEAD) beside REBASE_HEAD and AUTO_MERGE is part of the folder that moves"
expect_due "$c4" "S1130 world 3 (red now: unread:git-dir, active:lock): an unlisted directory, an unlisted file and an index.lock in the git directory are carried with it"
expect_due "$c5" "S1130 world 3 (red now: role-clone:unread): a launcher-made role clone whose git directory holds the role handoff artifacts and an unlisted directory travels with its holder"
expect_due "$c6" "S1130 world 3 control: a plain clone is due"
case "$(printf '%s\n' "$out" | awk -v p="$u3" '$1 == "evidence" && $2 == p')" in
  *"kind=clone"*" reasons=none") ;;
  *) fail "S1130 world 3 (red now: unread:git-dir) — the unrecorded clone with a stopped rebase lists no Git reason: $(printf '%s\n' "$out" | awk -v p="$u3" '$1 == "evidence" && $2 == p')" ;;
esac
[ -z "$(rr_git_into "$c1" "$c2" "$c3" "$c4" "$c5" "$c6" "$u3")" ] || fail "S1130 world 3 (red now: the git directories are inventoried and read in place) — $(rr_git_into "$c1" "$c2" "$c3" "$c4" "$c5" "$c6" "$u3" | grep -c .) git calls are aimed at the clones; the first: $(rr_git_into "$c1" "$c2" "$c3" "$c4" "$c5" "$c6" "$u3" | head -n 1 | cut -f4 | cut -c1-100)"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1130 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1130"
leak_dir_empty "$LEAK" "S1130"
echo "S1130: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
