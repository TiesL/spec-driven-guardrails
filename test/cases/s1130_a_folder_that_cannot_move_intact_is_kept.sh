#!/usr/bin/env bash
# S1130 — a folder that cannot move intact is kept trash:not-movable-intact, and for that reason alone: a registered linked worktree (its private git directory lies outside the folder, whatever that directory holds and whatever the worktree's own state is), a standalone stash SHA, and a clone whose git directory a gitfile or a link puts outside the folder are never due, never moved, and report no Git evidence; a clone or role clone whose OWN git directory holds anything at all (a deinitialised submodule, a stopped rebase with an autostash, a stopped merge, unlisted names, a lock file, the role handoff artifacts) moves whole and is due; a clone whose layout cannot be looked up (a `.git` that cannot be opened or searched) is kept the same way, because unknown is not intact (#1065; Decision 143; A108 addendum 10 "Reporter" (whole-folder moveability), its amendment 1 (rule N1) and the S1130-S1135 row of its handoff table; the rule-L inventory of addenda 4, 5 and 9 is retired)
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
#      or a link is that storage. Until review round 18 a link INSIDE `.git` (objects, refs, HEAD) was not pinned either way; amendment 1 of addendum 10 names it (row 3 of its table: the seven entries of `.git`), and the readable control of world 2c keeps it.)
#   3. the intact passing controls: a clone with a deinitialised submodule whose git directory holds a commit that only it holds, a clone whose rebase stopped with an autostash (the work tree reads clean, the
#      stash list is empty, the only copy of the change is under .git/rebase-merge), a clone with a MERGE_HEAD beside REBASE_HEAD and AUTO_MERGE, a clone with an unlisted directory, an unlisted file and an
#      index.lock in its git directory, a holder whose launcher-made role clone holds the role handoff artifacts and an unlisted directory, and a plain clone: all are due (red now: unread:submodule,
#      unread:git-dir, active:lock, role-clone:unread); the unrecorded clone with a stopped rebase lists reasons=none (red now: unread:git-dir).
# Not asserted: the order of the reasons, any word printed on standard error, an unrecorded linked worktree's evidence; what the table calls not constructible by a fixture (an I/O error on a lookup, a read that fails after a successful open, a name that is too long: the Reviewer reads the code for those). (Until round 18 the verdict of a `.git` file with no `gitdir:` line and of a link inside `.git` was not asserted either: worlds 2d and 2c hold them now.)
# Review round 17 (#1065, `cleanup-unreadable-gitfile-counts-as-intact`), world 2b: the clone of world 2 whose gitfile names an external git directory, with that file made UNREADABLE (mode 000; premises: it is a regular
#   file, the external directory exists, the file read back while readable names it, and a read of it fails). With the file readable the verdict is world 2's (the control, green now). Unreadable, the reporter cannot show
#   that the Git data lies inside the folder and a move could leave it behind: the folder is a keep that names a reason (round 17: not pinned; round 18 pins trash:not-movable-intact alone and a complete run, see below),
#   no due line, zero Trash calls from the cleaner, the folder in place with its identity and no success receipt (red now: it reads due and the move succeeds by every test the cleaner has). Not run by a user that reads a file with no permission bits.
# Review round 18 (#1065, `cleanup-unsearchable-git-dir-counts-as-intact`; A108 addendum 10 amendment 1, rule N1 "unknown is not intact"): a lookup of the intact-move check that cannot be made is no "no link". Each lookup answers link, not a link
#   (a present entry that is no link, or an absence that entry_state confirms) or unknown (every other outcome, a directory that cannot be searched or listed included); link and unknown give one verdict, `keep ... trash:not-movable-intact`
#   beside any other reason, with no unverifiable: reason, no note and no incomplete run. World 2b is now PINNED to that word and to a complete run (green now; round 17 left the word open). World 2c (row 3 of the table): two recorded clones whose
#   `.git` is a real directory that cannot be SEARCHED (mode 000), one with a link at .git/objects to storage outside the folder and one with nothing hidden, are kept trash:not-movable-intact and for that reason alone in a complete run (red now: due);
#   the keep of the second comes from the failed lookup, not from what is behind it. Controls (green now): with `.git` readable the first is kept for its link and the second is due; a plain clone and a clone whose `.git` lacks logs, packed-refs
#   and index (confirmed absences are no link) are due in both runs, and the cleaner moves the plain clone alone. World 2d (row 2): a `.git` that is a file with no `gitdir: ` first line is data, not a link: due (green now; it binds a fix that
#   tells "could not read" from "read nothing" by the status of `read`, which is non-zero for an empty file and for a last line with no newline). Worlds 2b and 2c need a user that a mode binds (not root): they say so when they do not run.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap 'rr_unlock_tree "${W:-}"; sandbox_destroy' EXIT   # worlds 2c: a mode that an arm took away is given back first (rm -rf cannot enter a directory without it, and a red run moves such a directory into the Trash directory)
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
# would carry the folder and the pointer and could leave the Git data behind, while the exit status, the absence of the source and the folder's inode all hold. It must be kept, never due, never moved, never given
# a success receipt. Review round 17 left the word open; review round 18 (A108 addendum 10 amendment 1, rule N1: unknown is not intact) decides it: a gitfile that cannot be opened is unknown, and unknown gives
# `trash:not-movable-intact` and nothing else (no unverifiable: reason, no note, no incomplete run), so the run is complete. Order: the readable control first (the verdict that world 2 pins, for THIS folder), then the
# unreadable report, then the cleaner (which, red when the folder is due, moves it). A user that reads a file with no permission bits (root) cannot make the arm: it says so.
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
  expect_result complete "S1130 world 2b (green now; N1): a keep for a gitfile that cannot be opened adds no unverifiable: reason, no note and no incomplete run"
  quiet "world 2b"
  expect_no_due "S1130 world 2b (red when a gitfile that cannot be read falls through as no outside storage)"
  only_keep "$g3" "S1130 world 2b (green now; N1): a gitfile that cannot be opened is unknown, and unknown is not intact: the folder is kept trash:not-movable-intact, and for that reason alone"
  [ -z "$(rr_git_into "$g3" "$W/sepgit-g3")" ] || fail "S1130 world 2b — git calls are aimed at the clone or at its external git directory: the first $(rr_git_into "$g3" "$W/sepgit-g3" | head -n 1 | cut -f4 | cut -c1-100)"
  gid="$(rr_ident "$g3")"; n0="$(rr_trash_n)"
  SCRATCH="$SC2B" rr_cleaner "$RR_SESSION" 3113
  rr_zero_since "$n0" "S1130 world 2b (red now: the folder is due, so the move is made, and every check of its success holds): a clone whose pointer cannot be read has zero move attempts"
  { [ -d "$g3" ] && [ "$(rr_ident "$g3")" = "$gid" ]; } || fail "S1130 world 2b — the folder with the unreadable pointer is not in place with its identity"
  [ -z "$(rr_receipt "$g3")" ] || fail "S1130 world 2b (red now) — a success receipt names the folder whose pointer cannot be read: $(rr_receipt "$g3" | head -n 1)"
  [ -d "$W/sepgit-g3" ] || fail "S1130 world 2b — the external git directory is gone"
  [ ! -e "$g3/.git" ] || chmod 600 "$g3/.git"
fi

# --- 2c. a clone whose .git cannot be SEARCHED: unknown is not intact (review round 18: cleanup-unsearchable-git-dir-counts-as-intact; A108 addendum 10 amendment 1, rule N1, row 3 of its table) ---------------------------
# `outside_layout` asks `[ -L .git/<name> ]` for seven names of the git directory. Under a `.git` that its reader cannot search, the lstat of every name fails (EACCES) and the test reads false, which the check read as "no link":
# a clone whose objects lie in storage outside the folder then reads due, and a move carries the folder without them while the exit status, the absent source and the folder's identity all hold. Rule N1: the answer comes from
# the lookup's own outcome, a lookup that cannot be made is UNKNOWN, and unknown is kept trash:not-movable-intact like a link (no unverifiable: reason, no note and no incomplete run: rule O would take every due line of the run for
# one odd folder). Two clones with the same unsearchable `.git` (mode 000): u-hidden has a link at .git/objects to storage outside the folder, u-clear has nothing hidden (its keep comes from the failed lookup, not from what
# is behind it). Controls, green now: with `.git` readable u-hidden is kept for its link and u-clear is due; u-plain and u-absent are never restricted and are due in both runs (u-absent: `.git` lacks logs, packed-refs and index,
# which are confirmed absences, and a confirmed absence is no link). Premises, asserted without the reporter: under the unsearchable `.git` the bare [ -L ] and [ -e ] on `.git/objects` read false while its state (lstat) is
# unknown, and with the mode restored the link is seen. Order: readable control, restricted report, then the cleaner over u-hidden, u-clear and u-plain: exactly one Trash call (u-plain's), so that the zero for the other two is
# no vacuous zero. rr_unlock_tree gives the modes back after the arm and in the EXIT trap (a red run moves the clones with their mode 000 directories into the Trash directory). A user for whom mode 000 is no barrier (root)
# cannot make the arm: it says so.
w2c_kept() { # path identity physical-source -> the clone was never moved: no Trash call on it, in place with its identity, no success receipt
  local t="${1##*/}"
  ! rr_called "$3" || fail "S1130 world 2c (red now) — the cleaner called the Trash on $t, whose .git cannot be searched"
  { [ -d "$1" ] && [ "$(rr_ident "$1")" = "$2" ]; } || fail "S1130 world 2c (red now: the move is made, and every check of its success holds) — $t is not in place with its identity"
  [ -z "$(rr_receipt "$1")" ] || fail "S1130 world 2c (red now) — a success receipt names $t: $(rr_receipt "$1" | head -n 1)"
}
w2c() {
  local q f n ok=1 i1 i2 s1 s2 s3 n0 x0
  SC2C="$W/scan2c"; mkdir -p "$SC2C"
  mkrec 3114 u-hidden "$SC2C"; h1="$p"   # a link at .git/objects to storage outside the folder
  mkrec 3115 u-clear "$SC2C"; h2="$p"    # nothing hidden
  mkrec 3116 u-plain "$SC2C"; h3="$p"    # control, never restricted
  mkrec 3117 u-absent "$SC2C"; h4="$p"   # control, never restricted: logs, packed-refs and index are confirmed absences
  X1="$W/objects-outside-h1"
  mv "$h1/.git/objects" "$X1" && ln -s "$X1" "$h1/.git/objects" || { fail "S1130 world 2c — the fixture could not put the objects of u-hidden outside its folder behind a link"; return 0; }
  rm -rf "$h4/.git/logs" "$h4/.git/packed-refs" "$h4/.git/index"
  for q in "$h1" "$h2" "$h3" "$h4"; do
    { [ -d "$q/.git" ] && [ ! -L "$q/.git" ]; } || { fail "S1130 world 2c premise — .git of ${q##*/} is not a real directory"; ok=0; }
  done
  { [ -L "$h1/.git/objects" ] && [ -d "$X1" ]; } || { fail "S1130 world 2c premise — .git/objects of u-hidden is not a link to storage outside its folder"; ok=0; }
  for q in "$h2" "$h3"; do
    { [ -d "$q/.git/objects" ] && [ ! -L "$q/.git/objects" ]; } || { fail "S1130 world 2c premise — .git/objects of ${q##*/} is not a plain directory"; ok=0; }
  done
  for n in logs packed-refs index; do
    [ "$(rr_state "$h4/.git/$n")" = absent ] || { fail "S1130 world 2c premise — .git/$n of u-absent is not a confirmed absence (state '$(rr_state "$h4/.git/$n")')"; ok=0; }
  done
  for f in objects refs HEAD config index packed-refs logs; do
    [ ! -L "$h4/.git/$f" ] || { fail "S1130 world 2c premise — .git/$f of u-absent is a link"; ok=0; }
  done
  [ "$ok" = 1 ] || return 0
  x0="$(rr_tree_sum "$X1")"
  # the controls: every .git readable
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC2C" 3114 3115 3116 3117
  expect_rc 0 "S1130 world 2c control"
  expect_result complete "S1130 world 2c control"
  only_keep "$h1" "S1130 world 2c control, green now: with .git readable the link at .git/objects is seen: the clone is kept trash:not-movable-intact, and for that reason alone"
  expect_due "$h2" "S1130 world 2c control, green now: with .git readable and nothing hidden the clone is due"
  expect_due "$h3" "S1130 world 2c control, green now: a plain clone is due"
  expect_due "$h4" "S1130 world 2c control, green now: a clone whose .git lacks logs, packed-refs and index (confirmed absences, no link) is due"
  # the premises of the arm, without the reporter: .git of u-hidden and u-clear at mode 000
  chmod 000 "$h1/.git" "$h2/.git"
  for q in "$h1" "$h2"; do
    if [ ! -L "$q/.git/objects" ] && [ ! -e "$q/.git/objects" ] && [ "$(rr_state "$q/.git/objects")" = unknown ]; then
      echo "S1130 world 2c premise (${q##*/}): with .git at mode 000 the bare [ -L ] and [ -e ] on .git/objects read false and its state (lstat) is unknown"
    else
      fail "S1130 world 2c premise — with .git of ${q##*/} at mode 000 the lookup of .git/objects is not 'false by both bare tests and unknown by lstat' (state: $(rr_state "$q/.git/objects")): the arm shows nothing about an unsearchable .git"; ok=0
    fi
  done
  chmod 755 "$h1/.git" "$h2/.git"
  { [ -L "$h1/.git/objects" ] && [ -d "$h2/.git/objects" ] && [ ! -L "$h2/.git/objects" ]; } || { fail "S1130 world 2c premise — with the mode restored the link of u-hidden is not seen, or the objects of u-clear are not a plain directory"; ok=0; }
  [ "$ok" = 1 ] || return 0
  # the arm: the report with .git of u-hidden and u-clear unsearchable, then the cleaner
  chmod 000 "$h1/.git" "$h2/.git"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC2C" 3114 3115 3116 3117
  expect_rc 0 "S1130 world 2c"
  expect_result complete "S1130 world 2c (a keep for a lookup that cannot be made adds no unverifiable: reason, no note and no incomplete run)"
  quiet "world 2c"
  only_keep "$h1" "S1130 world 2c (red now: due): .git cannot be searched, so whether .git/objects is a link is unknown, and unknown is not intact: the clone whose objects may lie outside is kept trash:not-movable-intact, and for that reason alone"
  only_keep "$h2" "S1130 world 2c (red now: due): the same unsearchable .git with nothing hidden: the keep comes from the failed lookup, not from what is behind it"
  expect_due "$h3" "S1130 world 2c: the plain clone beside them is still due (the keeps end no run incomplete)"
  expect_due "$h4" "S1130 world 2c: the clone whose .git lacks logs, packed-refs and index is still due (a confirmed absence is no link)"
  [ -z "$(rr_git_into "$h1" "$h2" "$X1")" ] || fail "S1130 world 2c — git calls are aimed at a clone with an unsearchable .git or at its external objects: the first $(rr_git_into "$h1" "$h2" "$X1" | head -n 1 | cut -f4 | cut -c1-100)"
  i1="$(rr_ident "$h1")"; i2="$(rr_ident "$h2")"; s1="$(rr_phys "$h1")"; s2="$(rr_phys "$h2")"; s3="$(rr_phys "$h3")"
  n0="$(rr_trash_n)"
  SCRATCH="$SC2C" rr_cleaner "$RR_SESSION" 3114 3115 3116
  rr_one_since "$n0" "$s3" "S1130 world 2c (red now: all three are due, so all three are moved): the cleaner moves the plain clone, once, and nothing else: a clone whose .git cannot be searched has zero move attempts"
  w2c_kept "$h1" "$i1" "$s1"
  w2c_kept "$h2" "$i2" "$s2"
  [ -d "$X1" ] || fail "S1130 world 2c — the storage outside u-hidden is gone"
  [ "$(rr_tree_sum "$X1")" = "$x0" ] || fail "S1130 world 2c — the storage outside u-hidden changed (a listing of every entry with its checksum differs from the one before the reports)"
  rr_unlock_tree "$W"
  [ ! -d "$h1" ] || [ -L "$h1/.git/objects" ] || fail "S1130 world 2c — the link at .git/objects of u-hidden is gone"
}
if [ "$(id -u)" = 0 ]; then
  echo "S1130 world 2c: not run (this user searches a directory whose permission bits are 000)"
else
  w2c
  rr_unlock_tree "$W"
fi

# --- 2d. a .git that is a FILE holding no pointer is data, not a link (review round 18, row 2 of the table: "A first line without `gitdir: ` is data, not a link") ----------------------------------------------------
# The first line of a gitfile is read by a command whose status must separate "could not be read" (unknown: world 2b) from "read, and holds no pointer" (not a link): the status of `read` cannot, because it is non-zero for an
# empty file and for a last line with no newline. Two recorded clones whose `.git` is a regular file: an empty one and one that holds `not a pointer` with no newline. Both are due in a complete run. Green now; the arm binds a fix
# that fails closed on the wrong signal and keeps a folder whose Git data lies inside it. No mode is taken away, so it runs for every user.
SC2D="$W/scan2d"; mkdir -p "$SC2D"
mkrec 3118 f-empty "$SC2D"; f1="$p"; rm -rf "$f1/.git"; : > "$f1/.git"
mkrec 3119 f-text "$SC2D"; f2="$p"; rm -rf "$f2/.git"; printf 'not a pointer' > "$f2/.git"
{ [ -f "$f1/.git" ] && [ ! -L "$f1/.git" ] && [ ! -s "$f1/.git" ]; } || fail "S1130 world 2d premise — .git of f-empty is not an empty regular file"
{ [ -f "$f2/.git" ] && [ ! -L "$f2/.git" ] && [ "$(cat "$f2/.git")" = "not a pointer" ] && [ "$(wc -c < "$f2/.git" | tr -d ' ')" = 13 ]; } || fail "S1130 world 2d premise — .git of f-text is not the 13 bytes 'not a pointer' with no newline"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC2D" 3118 3119
expect_rc 0 "S1130 world 2d"
expect_result complete "S1130 world 2d"
quiet "world 2d"
expect_due "$f1" "S1130 world 2d control, green now: an empty .git file holds no pointer: data, not a link"
expect_due "$f2" "S1130 world 2d control, green now: a .git file whose first line has no gitdir: and no newline holds no pointer: data, not a link"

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
