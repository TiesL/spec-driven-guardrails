#!/usr/bin/env bash
# S1130 — a resource reads due only when every entry of the git directory that its removal deletes is on a list: a deinitialised submodule, a rebase stopped with an autostash, a stopped merge (MERGE_HEAD) beside the names of a finished command, a name that no list holds and a per-worktree ref each give a named keep (unread:submodule, unread:git-dir, role-clone:unread), and a clone with an unused submodule entry, an ended rebase, REBASE_HEAD and AUTO_MERGE beside listed names (in a clone, a role clone and a linked worktree), every listed name and a clean linked worktree (an empty refs) stay due (#1065 review round 3; A108 addendum 4 Q2, rule L; addendum 5 W4 (a) and (b))
# Covers: F89, F90
#
# Rule L: removing a resource deletes one git directory (a clone's .git, a role clone's .git, a linked worktree's private directory
# under <common dir>/worktrees). The resource reads `due` only when every direct entry of that directory is on the list for its kind;
# an entry that is not on it is kept and named. `modules` with an entry: unread:submodule; `worktrees` with an entry: unread:worktree;
# any other name: unread:git-dir (a plain keep reason, the run stays complete, the names are also printed on standard error);
# in a role clone each of these is role-clone:unread. Four worlds, each a scan directory of its own, each run once:
#   1. a submodule that was initialised, given a commit that only its own git directory holds, and deinitialised (git keeps
#      .git/modules/<name>): a recorded clone, a role clone of a recorded clone, an unrecorded clone; controls: a clone and a role
#      clone whose submodule was never initialised read due;
#   2. a rebase stopped at an `edit` step with --autostash on a dirty tree (the work tree reads clean, the stash list is empty, the only
#      copy of the change is the autostash commit under .git/rebase-merge): recorded and unrecorded; controls: clones whose rebase
#      ended (an ORIG_HEAD remains) by --abort, by --continue and by running to its end read due when what they leave in the git
#      directory is on the list. REBASE_HEAD and AUTO_MERGE are on it, for a clone, a role clone and a linked worktree (A108 addendum 5
#      W4 (a)): the case prints what each way of ending leaves (on the git of this machine --continue leaves REBASE_HEAD and a run to its
#      end AUTO_MERGE) and asserts due for each. Planted, so that no arm depends on what a git version leaves: a file REBASE_HEAD (a commit
#      id) and a file AUTO_MERGE (a tree id) beside listed names in a clean recorded clone, in a role clone made the launcher's way (the
#      holder is judged) and in a clean linked worktree of the reporter's checkout read due; the same pair beside a MERGE_HEAD (a stopped
#      merge: an unfinished operation is on no list, whatever names stand beside it) keeps the clone and the worktree (unread:git-dir) and
#      the holder of the role clone (role-clone:unread). The three due arms and the ended clones are green before the change, as the
#      controls of a list that is too narrow; the three MERGE_HEAD arms are red until rule L exists;
#   3. an unlisted directory, an unlisted file, and the same in a role clone's git directory, a nested sdg-runs in a role clone
#      (listed for a clone only); controls: a clone with every listed name present (REBASE_HEAD and AUTO_MERGE among them) reads due,
#      an index.lock is active:lock and not unread:git-dir, a role clone with every listed name present reads due; the unlisted names
#      are printed on standard error;
#   4. linked worktrees of the reporter's checkout: two with a ref under refs/worktree/ (the worktree's private directory then holds a
#      ref under refs): one ref at a published commit, one at a commit that nothing else holds; controls: a clean linked worktree and
#      one that also holds COMMIT_EDITMSG, ORIG_HEAD and FETCH_HEAD read due (git worktree add leaves an empty refs directory in the
#      private directory on the git of this machine: A108 addendum 5 W4 (b) puts an empty refs on the worktree list, on an "empty only"
#      line, and a refs that holds an entry is kept).
# The case prints what it established about git (the lines that start with `S1130 premise:`) and fails with `the fixture could not make`
# or `premise broken` when a state it needs does not come out, so that a red line is never a fixture fault. Not asserted: the order of the
# reasons, the wording of the stderr advice beyond the names, a directory that cannot be listed (unverifiable:git), an unrecorded linked
# worktree's evidence, an empty subdirectory of refs (an entry: a false keep, W2), and the unfinished-operation names other than
# rebase-merge (the stopped rebase of world 2) and MERGE_HEAD (its control): rebase-apply, sequencer, MERGE_AUTOSTASH, CHERRY_PICK_HEAD,
# REVERT_HEAD and BISECT_LOG are not planted.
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
[ -x "$RR_SCRIPT" ] || fail "S1130 — role-resources.sh is missing or not executable at the repository root"

mkrec() { # issue name dir -> a clone of the fixture origin in dir, recorded for the merged item <issue> (its PR is <issue>+1000): $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$(rr_clone_in "$3" "$2")"; rr_record "$1" clone "$p" item
}
mksm() { # issue name dir -> a clone of the branch that carries a submodule (its tip is published: the clone holds no commit), recorded for the merged item: $p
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
ev_has() { # path token desc -> a failure unless the evidence line of the unrecorded path lists the token among its reasons
  local l r; l="$(printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p')"
  if [ -z "$l" ]; then fail "S1130 — $3: no evidence line for $1"; return 0; fi
  r="$(printf '%s' "$l" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  grep -Fxq -- "$2" <<<"$r" || fail "S1130 — $3: the reasons of $1 lack $2: $l"
}
err_names() { # name desc -> a failure unless standard error names the entry (the advice that rule L prints for an unlisted name)
  grep -qF -- "$1" <<<"$err" || fail "S1130 — $2: standard error does not name the unlisted entry $1 (stderr: $(printf '%s' "$err" | head -n 3 | tr '\n' '|'))"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1130 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1130 $1"; expect_no_unsupported "S1130 $1"
}
listing() { printf '%s' "$(ls -A "$1" 2>&1 | tr '\n' ' ')"; }
unlisted_of() { # a clone's git directory [role] -> the entries that are on no list of rule L (Q2 with A108 addendum 5 W4 (a): a clone's list; with a second argument a role clone's, which has no sdg-runs), one per line
  local n names=" HEAD index packed-refs refs objects logs config info codex-role-tmp modules worktrees description hooks branches COMMIT_EDITMSG FETCH_HEAD ORIG_HEAD REBASE_HEAD AUTO_MERGE gc.log fsmonitor--daemon fsmonitor--daemon.ipc "
  [ -n "${2:-}" ] || names="${names}sdg-runs "
  for n in $(ls -A "$1"); do
    case "$names" in
      *" $n "*) ;;
      *) case "$n" in *.lock) ;; *) printf '%s\n' "$n" ;; esac ;;
    esac
  done
}
wt_unlisted_of() { # a linked worktree's private directory -> the entries that are on no list of rule L (Q2 with A108 addendum 5 W4 (a) and (b): refs is on the list when it is empty), one per line
  local n
  for n in $(ls -A "$1"); do
    case " HEAD index gitdir commondir logs ORIG_HEAD FETCH_HEAD COMMIT_EDITMSG REBASE_HEAD AUTO_MERGE " in
      *" $n "*) ;;
      *) case "$n" in
           *.lock) ;;
           refs) [ -z "$(ls -A "$1/refs" 2>/dev/null)" ] || printf '%s\n' "$n" ;;
           *) printf '%s\n' "$n" ;;
         esac ;;
    esac
  done
}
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
planted() { # kind(clone|role|worktree) git-dir work-tree label [name] -> the premise of a planted arm: its work tree reads clean for its owner and the one name that is on no list is the given one (none when no name is given)
  local kind="$1" g="$2" w="$3" label="$4" want="${5:-}" got
  case "$kind" in
    worktree) got="$(wt_unlisted_of "$g")" ;;
    role) got="$(unlisted_of "$g" role)" ;;
    *) got="$(unlisted_of "$g")" ;;
  esac
  echo "S1130 premise: the git directory of $label ($kind) holds: $(listing "$g"); names on no list: ${got:-none}"
  [ "$got" = "$want" ] || fail "S1130 — premise broken: the names on no list in the git directory of $label are '$(printf '%s' "$got" | tr '\n' ' ')', not '$want'"
  [ -z "$("$G" -C "$w" status --porcelain 2>&1)" ] || fail "S1130 — premise broken: the work tree of $label does not read clean for its owner: $("$G" -C "$w" status --porcelain 2>&1 | head -n 2 | tr '\n' '|')"
}

# --- 1. a deinitialised submodule keeps its git directory under .git/modules: the clone is kept and says so ------------------------------
SUBSRC="$W/sub-src"; "$G" init -q "$SUBSRC"; echo s > "$SUBSRC/file"; "$G" -C "$SUBSRC" add file; "$G" -C "$SUBSRC" commit -qm sub
CARRIER="$(rr_clone_in "$W/carrier" c)"
if "$G" -C "$CARRIER" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 \
    && "$G" -C "$CARRIER" commit -q -m "add the submodule" && rr_push_ref "$CARRIER" wip/726-sm-pop; then :
else fail "S1130 — the fixture could not make a branch that carries a submodule"; fi
sm_work() { # clone or role clone -> the submodule is initialised, gets a commit that only its own git directory holds, and is deinitialised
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
  [ ! -e "$c/sub/.git" ] || fail "S1130 — premise broken: after submodule deinit the path sub of $c still holds a .git entry"
  "$G" --git-dir="$c/.git/modules/sub" rev-parse -q --verify refs/heads/local-work >/dev/null \
    || fail "S1130 — premise broken: the submodule's own git directory of $c lost its branch with the commit"
  [ -z "$("$G" -C "$c" status --porcelain 2>&1)" ] || fail "S1130 — premise broken: the clone $c does not read clean after the submodule was deinitialised: $("$G" -C "$c" status --porcelain 2>&1 | head -n 2 | tr '\n' '|')"
}
SC1="$W/scan1"; mkdir -p "$SC1"
mksm 3101 sm-deinit "$SC1"; d1="$p"; sm_work "$d1"
echo "S1130 premise: after submodule deinit -f the clone's .git/modules holds: $(listing "$d1/.git/modules"); its work tree reads clean; the submodule's branch with the commit is in modules/sub"
mksm 3102 sm-deinit-rc "$SC1"; dh="$p"; role "$dh" 3102; drc="$rcl"; sm_work "$drc"
mksm 3103 sm-never "$SC1"; n1="$p"
mksm 3104 sm-never-rc "$SC1"; nh="$p"; role "$nh" 3104
u1="$SC1/u-sm-deinit"; "$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$u1" 2>/dev/null; sm_work "$u1"
rr_run --session "$RR_SESSION" --scan "$SC1" 3101 3102 3103 3104
expect_rc 0 "S1130 world 1"
expect_result complete "S1130 world 1 (an unread part is a plain keep reason, never a failed probe)"
quiet "world 1"
expect_keep "$d1" unread:submodule "S1130 world 1: a deinitialised submodule keeps its git directory under modules, and the removal of the clone deletes it"
expect_keep "$dh" role-clone:unread "S1130 world 1: the same inside a role clone is named on the clone that holds it"
expect_due "$n1" "S1130 world 1 control: a clone whose submodule was never initialised has no modules entry and reads due"
expect_due "$nh" "S1130 world 1 control: a clone whose role clone never initialised the submodule reads due"
ev_has "$u1" unread:submodule "S1130 world 1: the unrecorded clone with a deinitialised submodule shows the same word on its evidence line"

# --- 2. an unfinished rebase with an autostash: the work tree reads clean, refs/stash is empty, the change lives under .git/rebase-merge ----
SC2="$W/scan2"; mkdir -p "$SC2"
SEQ="$W/seq-edit.sh"; printf '#!/bin/sh\nsed "s/^pick /edit /" "$1" > "$1.new" && mv "$1.new" "$1"\n' > "$SEQ"; chmod +x "$SEQ"
rb_stop() { # clone [dirty] -> its tip is published, then a rebase -i HEAD~1 stops at an edit step; with a second argument a tracked file is changed first and --autostash is given
  local c="$1"
  echo second > "$c/second.txt"
  if ! { "$G" -C "$c" add second.txt && "$G" -C "$c" commit -q -m second && rr_push_ref "$c" "wip/726-$(basename "$c")-pub"; }; then
    fail "S1130 — the fixture could not make and publish a second commit in $c"; return 0
  fi
  [ -z "${2:-}" ] || echo dirty >> "$c/f"
  GIT_SEQUENCE_EDITOR="$SEQ" GIT_EDITOR=true "$G" -C "$c" rebase -i ${2:+--autostash} HEAD~1 >/dev/null 2>&1
  [ -d "$c/.git/rebase-merge" ] || fail "S1130 — the fixture could not stop a rebase in $c"
}
mkrec 3111 rb-autostash "$SC2"; rbA="$p"; rb_stop "$rbA" dirty
[ -z "$("$G" -C "$rbA" status --porcelain 2>&1)" ] || fail "S1130 — premise broken: the work tree of the clone with a stopped rebase reads dirty: $("$G" -C "$rbA" status --porcelain 2>&1 | head -n 2 | tr '\n' '|')"
[ -z "$("$G" -C "$rbA" stash list 2>&1)" ] || fail "S1130 — premise broken: the autostash of a stopped rebase is in the stash list"
ast="$(cat "$rbA/.git/rebase-merge/autostash" 2>/dev/null)"
ast_f="$("$G" -C "$rbA" show "$ast:f" 2>/dev/null)"
if [ -n "$ast" ] && grep -q '^dirty$' <<<"$ast_f"; then
  echo "S1130 premise: a rebase stopped with --autostash keeps the only copy of the change in the commit that .git/rebase-merge/autostash names; refs/stash and the work tree do not hold it"
else fail "S1130 — premise broken: no commit named by .git/rebase-merge/autostash holds the change (entries of .git: $(listing "$rbA/.git"))"; fi
ended() { # clone how(abort|continue) -> the rebase that rb_stop stopped in the clone is ended that way; what its git directory then holds is printed
  GIT_EDITOR=true "$G" -C "$1" rebase "--$2" >/dev/null 2>&1
  [ ! -d "$1/.git/rebase-merge" ] || fail "S1130 — the fixture could not end the rebase ($2) in $1"
  echo "S1130 premise: after git rebase --$2 of a rebase that stopped at an edit step the git directory of the clone holds: $(listing "$1/.git"); names on no list: $(unlisted_of "$1/.git" | tr '\n' ' ')"
}
mkrec 3112 rb-abort "$SC2"; rbB="$p"; rb_stop "$rbB"; ended "$rbB" abort
mkrec 3113 rb-continue "$SC2"; rbC="$p"; rb_stop "$rbC"; ended "$rbC" continue
mkrec 3114 rb-full "$SC2"; rbE="$p"
echo second > "$rbE/second.txt"
if ! { "$G" -C "$rbE" add second.txt && "$G" -C "$rbE" commit -q -m second && rr_push_ref "$rbE" wip/726-rb-full-pub \
       && "$G" -C "$rbE" checkout -q -b rb-side origin/main && echo side > "$rbE/side.txt" && "$G" -C "$rbE" add side.txt \
       && "$G" -C "$rbE" commit -q -m side && rr_push_ref "$rbE" wip/726-rb-full-side && "$G" -C "$rbE" checkout -q wip/726-rb-full \
       && "$G" -C "$rbE" rebase -q rb-side >/dev/null 2>&1 && rr_push_ref "$rbE" wip/726-rb-full-pub2; }; then
  fail "S1130 — the fixture could not run a rebase to its end in $rbE"
fi
echo "S1130 premise: after a rebase that ran to its end without a stop the git directory of the clone holds: $(listing "$rbE/.git"); names on no list: $(unlisted_of "$rbE/.git" | tr '\n' ' ')"
u2="$(rr_clone_in "$SC2" u-rb-autostash)"; rb_stop "$u2" dirty
# Planted, so that no arm depends on what a git version leaves (A108 addendum 5 W6): a file REBASE_HEAD (a commit id) and a file AUTO_MERGE
# (a tree id) beside listed names, in a clean recorded clone, in a role clone made the launcher's way (its holder is judged) and in a clean
# linked worktree of the reporter's checkout. The same pair beside a MERGE_HEAD (a stopped merge) in each of the three. `planted` checks that
# each work tree reads clean for its owner and that the only name on no list is MERGE_HEAD (none in the first three), so that only the git
# directory can decide the verdict and a red line is for rule L.
mkrec 3115 pp-clone "$SC2"; ppC="$p"; plant "$ppC/.git" "$ppC" REBASE_HEAD AUTO_MERGE; planted clone "$ppC/.git" "$ppC" pp-clone
mkrec 3116 pm-clone "$SC2"; pmC="$p"; plant "$pmC/.git" "$pmC" REBASE_HEAD AUTO_MERGE MERGE_HEAD; planted clone "$pmC/.git" "$pmC" pm-clone MERGE_HEAD
mkrec 3117 pp-rc "$SC2"; ppH="$p"; role "$ppH" 3117; ppR="$rcl"; plant "$ppR/.git" "$ppR" REBASE_HEAD AUTO_MERGE; planted role "$ppR/.git" "$ppR" pp-rc
mkrec 3118 pm-rc "$SC2"; pmH="$p"; role "$pmH" 3118; pmR="$rcl"; plant "$pmR/.git" "$pmR" REBASE_HEAD AUTO_MERGE MERGE_HEAD; planted role "$pmR/.git" "$pmR" pm-rc MERGE_HEAD
mkwt 3119 pp-wt; ppW="$p"; ppWg="$("$G" -C "$ppW" rev-parse --absolute-git-dir)"; plant "$ppWg" "$ppW" REBASE_HEAD AUTO_MERGE; planted worktree "$ppWg" "$ppW" pp-wt
mkwt 3120 pm-wt; pmW="$p"; pmWg="$("$G" -C "$pmW" rev-parse --absolute-git-dir)"; plant "$pmWg" "$pmW" REBASE_HEAD AUTO_MERGE MERGE_HEAD; planted worktree "$pmWg" "$pmW" pm-wt MERGE_HEAD
rr_run --session "$RR_SESSION" --scan "$SC2" 3111 3112 3113 3114 3115 3116 3117 3118 3119 3120
expect_rc 0 "S1130 world 2"
expect_result complete "S1130 world 2 (an unlisted name is a plain keep reason: it does not end the run incomplete)"
quiet "world 2"
expect_keep "$rbA" unread:git-dir "S1130 world 2: a rebase stopped with an autostash holds the only copy of a change outside refs/stash, under rebase-merge: that entry is on no list"
err_names rebase-merge "S1130 world 2"
ctl_n=0
for c in "$rbB" "$rbC" "$rbE"; do   # a clone whose rebase ended reads due when what is left in its git directory is on the list (ORIG_HEAD, REBASE_HEAD and AUTO_MERGE are: A108 addendum 5 W4 (a)); a leftover that is on no list is reported, not judged
  if [ -z "$(unlisted_of "$c/.git")" ]; then
    ctl_n=$((ctl_n + 1))
    echo "S1130 world 2: due is asserted for $c, whose git directory holds: $(listing "$c/.git")"
    expect_due "$c" "S1130 world 2 control: a clone whose rebase ended (the entry rebase-merge is gone; its git directory holds listed names only, REBASE_HEAD and AUTO_MERGE among them where git leaves them) reads due"
  else echo "S1130 world 2: not asserted for $c: after its rebase ended the git directory holds names on no list: $(unlisted_of "$c/.git" | tr '\n' ' ')"; fi
done
[ "$ctl_n" -ge 1 ] || fail "S1130 — world 2: no way of ending a rebase left a git directory with listed names only, so there is no control"
expect_due "$ppC" "S1130 world 2 control: REBASE_HEAD (a commit id) and AUTO_MERGE (a tree id) planted beside listed names in a clean clone are on the list (A108 addendum 5 W4 (a)), so the clone reads due"
expect_due "$ppH" "S1130 world 2 control: the same pair planted in the git directory of a role clone made the launcher's way gives its holder no reason"
expect_due "$ppW" "S1130 world 2 control: the same pair planted in the private directory of a clean linked worktree reads due"
expect_keep "$pmC" unread:git-dir "S1130 world 2: the same pair beside a MERGE_HEAD (a stopped merge) keeps the clone: an unfinished operation is on no list, whatever names stand beside it"
expect_keep "$pmH" role-clone:unread "S1130 world 2: the same pair beside a MERGE_HEAD in a role clone's git directory is named on the clone that holds it"
expect_keep "$pmW" unread:git-dir "S1130 world 2: the same pair beside a MERGE_HEAD in the private directory of a linked worktree keeps the worktree"
ev_has "$u2" unread:git-dir "S1130 world 2: the unrecorded clone with a stopped rebase shows the same word on its evidence line"

# --- 3. a name on no list is kept and named; every listed name is read as holding no work ---------------------------------------------
SC3="$W/scan3"; mkdir -p "$SC3"
mkrec 3121 gd-dir "$SC3"; gdu="$p"; mkdir "$gdu/.git/sdg-unlisted-dir"; echo x > "$gdu/.git/sdg-unlisted-dir/note"
mkrec 3122 gd-file "$SC3"; gdf="$p"; echo x > "$gdf/.git/sdg-unlisted-file"
mkrec 3123 gd-listed "$SC3"; gdl="$p"
[ -e "$gdl/.git/packed-refs" ] || "$G" -C "$gdl" pack-refs --all
listed_names() { # git-dir clone-or-role -> every name of the list for a clone (a role clone: no sdg-runs) is made to exist in the git directory, REBASE_HEAD and AUTO_MERGE (A108 addendum 5 W4 (a)) among them
  local g="$1" n h t
  h="$("$G" -C "$(dirname "$g")" rev-parse HEAD 2>/dev/null)"; t="$("$G" -C "$(dirname "$g")" rev-parse 'HEAD^{tree}' 2>/dev/null)"
  [ -n "$h" ] && [ -n "$t" ] || fail "S1130 — the fixture could not read the commit and tree ids to write into $g"
  for n in hooks branches info codex-role-tmp modules worktrees fsmonitor--daemon ${2:+sdg-runs}; do [ -e "$g/$n" ] || mkdir "$g/$n"; done
  for n in description COMMIT_EDITMSG gc.log fsmonitor--daemon.ipc; do [ -e "$g/$n" ] || printf 'x\n' > "$g/$n"; done
  printf '%s\n' "$h" > "$g/ORIG_HEAD"; printf '%s\t\tbranch main of origin\n' "$h" > "$g/FETCH_HEAD"
  printf '%s\n' "$h" > "$g/REBASE_HEAD"; printf '%s\n' "$t" > "$g/AUTO_MERGE"
}
listed_names "$gdl/.git" clone
for n in HEAD index packed-refs refs objects logs config info sdg-runs codex-role-tmp modules worktrees description hooks branches COMMIT_EDITMSG FETCH_HEAD ORIG_HEAD REBASE_HEAD AUTO_MERGE gc.log fsmonitor--daemon fsmonitor--daemon.ipc; do
  [ -e "$gdl/.git/$n" ] || fail "S1130 — the fixture lacks the listed name $n in the git directory of gd-listed"
done
mkrec 3124 gd-lock "$SC3"; gdk="$p"; : > "$gdk/.git/index.lock"
mkrec 3125 gd-rc-dir "$SC3"; rh1="$p"; role "$rh1" 3125; mkdir "$rcl/.git/sdg-unlisted-rolecl"; echo x > "$rcl/.git/sdg-unlisted-rolecl/note"
mkrec 3126 gd-rc-runs "$SC3"; rh2="$p"; role "$rh2" 3126; mkdir "$rcl/.git/sdg-runs"
mkrec 3127 gd-rc-listed "$SC3"; rh3="$p"; role "$rh3" 3127; listed_names "$rcl/.git"
u3="$(rr_clone_in "$SC3" u-gd-dir)"; mkdir "$u3/.git/sdg-unlisted-evidence"
rr_run --session "$RR_SESSION" --scan "$SC3" 3121 3122 3123 3124 3125 3126 3127
expect_rc 0 "S1130 world 3"
expect_result complete "S1130 world 3 (an unlisted name is a plain keep reason: it does not end the run incomplete, so the due lines below exist)"
quiet "world 3"
expect_keep "$gdu" unread:git-dir "S1130 world 3: a directory in the git directory that no list names is kept"
expect_keep "$gdf" unread:git-dir "S1130 world 3: a file in the git directory that no list names is kept"
err_names sdg-unlisted-dir "S1130 world 3 the unlisted directory"
err_names sdg-unlisted-file "S1130 world 3 the unlisted file"
expect_due "$gdl" "S1130 world 3 control: every name of the list present (description, hooks, branches, COMMIT_EDITMSG, FETCH_HEAD, ORIG_HEAD, REBASE_HEAD, AUTO_MERGE, gc.log, fsmonitor--daemon and its .ipc, codex-role-tmp, an empty modules and worktrees, sdg-runs) reads due"
expect_keep "$gdk" active:lock "S1130 world 3 control: index.lock is the lock check's own"
expect_keep_not "$gdk" unread:git-dir "S1130 world 3 control: a name ending in .lock is on the list, never an unlisted entry"
expect_keep "$rh1" role-clone:unread "S1130 world 3: an unlisted directory in a role clone's git directory is named on the clone that holds it"
expect_keep "$rh2" role-clone:unread "S1130 world 3: sdg-runs is on the list for a clone only: in a role clone's git directory it is an unlisted entry"
expect_due "$rh3" "S1130 world 3 control: a role clone with every listed name present (REBASE_HEAD and AUTO_MERGE among them, no sdg-runs) reads due"
ev_has "$u3" unread:git-dir "S1130 world 3: the unrecorded clone with an unlisted name shows the same word on its evidence line"

# --- 4. a linked worktree's private directory: a ref under refs/worktree/ is lost with `git worktree remove` --------------------------------
mkwt 3131 pw-pub; wp="$p"
"$G" -C "$wp" update-ref refs/worktree/keep "$("$G" -C "$wp" rev-parse HEAD)"
wpgd="$("$G" -C "$wp" rev-parse --absolute-git-dir)"
[ -f "$wpgd/refs/worktree/keep" ] || fail "S1130 — premise broken: a ref under refs/worktree/ is not in the private directory of the linked worktree (it holds: $(listing "$wpgd"))"
mkwt 3132 pw-work; ww="$p"
"$G" -C "$ww" commit -q --allow-empty -m "held by a per-worktree ref only"
"$G" -C "$ww" update-ref refs/worktree/keep "$("$G" -C "$ww" rev-parse HEAD)"
"$G" -C "$ww" reset -q --hard HEAD~1
wwgd="$("$G" -C "$ww" rev-parse --absolute-git-dir)"
[ -f "$wwgd/refs/worktree/keep" ] || fail "S1130 — premise broken: the per-worktree ref of pw-work is not in its private directory"
mkwt 3133 ctl-wt; cw="$p"
cwgd="$("$G" -C "$cw" rev-parse --absolute-git-dir)"
mkwt 3134 lst-wt; lw="$p"   # what a commit that is undone and a fetch leave in the private directory: COMMIT_EDITMSG, ORIG_HEAD, FETCH_HEAD
"$G" -C "$lw" commit -q --allow-empty -m "a commit that is then undone"; "$G" -C "$lw" reset -q --hard HEAD~1; "$G" -C "$lw" fetch -q origin >/dev/null 2>&1
lwgd="$("$G" -C "$lw" rev-parse --absolute-git-dir)"
# an empty refs is on the list for a worktree, on an "empty only" line (A108 addendum 5 W4 (b)); a refs that holds an entry is not: the
# premise lines show what git worktree add writes, and the guards below fail the case when a clean worktree holds a name on no list
echo "S1130 premise: after git worktree add the refs of the private directory of a clean linked worktree holds: $( (cd "$cwgd" && find refs | LC_ALL=C sort | tr '\n' ' ') ) (a lone refs is an empty directory)"
echo "S1130 premise: with a ref under refs/worktree/ the refs of the private directory holds: $( (cd "$wpgd" && find refs | LC_ALL=C sort | tr '\n' ' ') )"
planted worktree "$cwgd" "$cw" ctl-wt
planted worktree "$lwgd" "$lw" lst-wt
planted worktree "$wpgd" "$wp" pw-pub refs
planted worktree "$wwgd" "$ww" pw-work refs
rr_run --session "$RR_SESSION" 3131 3132 3133 3134
expect_rc 0 "S1130 world 4"
expect_result complete "S1130 world 4"
quiet "world 4"
expect_keep "$wp" unread:git-dir "S1130 world 4: a linked worktree whose private directory holds a ref under refs/worktree/ (at a published commit) is kept: its refs entry holds a ref"
expect_keep "$ww" unread:git-dir "S1130 world 4: a ref under refs/worktree/ that is the only holder of a commit is lost with the worktree: the private directory's refs entry holds a ref"
expect_due "$cw" "S1130 world 4 control: a clean linked worktree (what git worktree add writes: see the premise lines above; its empty refs is on the worktree list, A108 addendum 5 W4 (b)) reads due"
expect_due "$lw" "S1130 world 4 control: a linked worktree whose private directory also holds COMMIT_EDITMSG, ORIG_HEAD and FETCH_HEAD reads due"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1130 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1130"
leak_dir_empty "$LEAK" "S1130"
test_done
