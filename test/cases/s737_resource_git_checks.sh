#!/usr/bin/env bash
# S737 — role-resources.sh: the Git state of a recorded clone decides nothing (dirty, local commits, stash entries, a detached HEAD, a deleted remote ref, no fetch); a registered linked worktree and a standalone stash are kept trash:not-movable-intact; a failing or partial worktree list leaves the protected set unknown (#726 AC2, AC3; A68 checks 2, 3, 5; D10; A68 Addendum 2 #787 C1, E1; #1065 addendum 10)
# Covers: F78
#
# A108 addendum 10 (#1065, Decision 143, the simple bar; the handoff has the older S736-S742 consumers updated where they assert superseded behavior): a
# recorded clone is due when its owning PR is merged or closed and no session works in it. What its Git holds (a dirty tree, an untracked file, a commit on
# no remote tip, a stash entry, a detached HEAD, a deleted remote ref) travels with the folder, so each of those arms now expects due, red where the current
# build still keeps the clone for that reason. A registered linked worktree and a standalone stash record keep their Git data outside any folder an intact
# Trash move could carry: each is kept trash:not-movable-intact and nothing else, its other evidence ignored. The protected-worktree read stays: a failing or
# partial `git worktree list` leaves the protected set unknown (C1, E1). The lock search (a failing find) and the unreadable git directory name (A3-4) are
# retired with the checks that needed them: no lock is searched and no Git runs in a candidate folder; a clone whose .git names storage outside it is S1130's.
# The arms that read green at the current code say so in their names.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
[ -x "$RR_SCRIPT" ] || fail "S737 — role-resources.sh is missing or not executable at the repository root"

# Every resource belongs to item #726 whose PR merged into the release branch, so
# the due event holds and each verdict below turns on one check alone.
rr_issue 726 open
rr_pr 7 closed yes feature/726-x release/742-process-hygiene

clean="$(rr_clone clean)"
dirty_edit="$(rr_clone dirty-edit)";   echo changed >> "$dirty_edit/f"
dirty_new="$(rr_clone dirty-untracked)"; echo new > "$dirty_new/untracked.txt"
wt_dirty="$W/wts/wt-dirty"; "$G" -C "$MAIN" worktree add -q "$wt_dirty" -b wip/726-wt-dirty origin/main 2>/dev/null
echo wt >> "$wt_dirty/f"
wt_clean="$W/wts/wt-clean"; "$G" -C "$MAIN" worktree add -q "$wt_clean" -b wip/726-wt-clean origin/main 2>/dev/null

local_only="$(rr_clone local-only)";   rr_commit "$local_only"
other_branch="$(rr_clone other-branch)"
"$G" -C "$other_branch" checkout -q -b side && rr_commit "$other_branch" side-work && "$G" -C "$other_branch" checkout -q "wip/726-other-branch"
pushed="$(rr_clone pushed)";           rr_commit "$pushed"; "$G" -C "$pushed" push -q origin HEAD:refs/heads/wip/726-pushed
deleted="$(rr_clone deleted-remote)";  rr_commit "$deleted"; "$G" -C "$deleted" push -q origin HEAD:refs/heads/wip/726-deleted
"$G" -C "$ORIGIN" update-ref -d refs/heads/wip/726-deleted
archived="$(rr_clone archived)";       rr_commit "$archived"; "$G" -C "$archived" push -q origin HEAD:refs/heads/archive/726-archived

stash_open="$(rr_clone stash-open)";   echo s >> "$stash_open/f"; "$G" -C "$stash_open" stash -q
stash_sha="$("$G" -C "$stash_open" rev-parse 'stash@{0}')"
stash_disp="$(rr_clone stash-disposed)"; echo s >> "$stash_disp/f"; "$G" -C "$stash_disp" stash -q
stash_disp_sha="$("$G" -C "$stash_disp" rev-parse 'stash@{0}')"

# A108 addendum 9, check 3: every stash entry is proved reachable from a tip that the remote advertises (`stash list --format=%H`, the newest alone is
# insufficient); a disposition for the SHA of an entry is insufficient; a detached HEAD is a root like a branch.
st_entry() { # clone content [ref] -> prints the commit of a new stash entry of that clone; with ref the commit is also pushed to that branch of the origin
  echo "$2" >> "$1/f"; "$G" -C "$1" stash -q
  local s; s="$("$G" -C "$1" rev-parse 'stash@{0}')"
  [ -z "${3:-}" ] || "$G" -C "$1" push -q origin "$s:refs/heads/$3"
  printf '%s\n' "$s"
}
stash_pub="$(rr_clone stash-pub)";          stash_pub_a="$(st_entry "$stash_pub" s1 wip/726-stash-pub)"
stash_newest="$(rr_clone stash-newest)";    stash_newest_a="$(st_entry "$stash_newest" s1)"; stash_newest_b="$(st_entry "$stash_newest" s2 wip/726-stash-newest)"   # the newest entry is on the remote, the older one is not
stash_older="$(rr_clone stash-older)";      stash_older_a="$(st_entry "$stash_older" s1 wip/726-stash-older)"; stash_older_b="$(st_entry "$stash_older" s2)"      # the older entry is on the remote, the newest is not
stash_both="$(rr_clone stash-both)";        stash_both_a="$(st_entry "$stash_both" s1 wip/726-stash-both-1)"; stash_both_b="$(st_entry "$stash_both" s2 wip/726-stash-both-2)"
stash_disp2="$(rr_clone stash-disposed-old)"; stash_disp2_sha="$(st_entry "$stash_disp2" s1)"; stash_disp2_b="$(st_entry "$stash_disp2" s2 wip/726-stash-disposed-new)"   # the older entry has a disposition, the newest is on the remote
detached="$(rr_clone detached)";            "$G" -C "$detached" checkout -q --detach && rr_commit "$detached" detached-work   # a commit that only the detached HEAD holds
detached_pub="$(rr_clone detached-pub)";    "$G" -C "$detached_pub" checkout -q --detach && rr_commit "$detached_pub" detached-pushed; "$G" -C "$detached_pub" push -q origin HEAD:refs/heads/archive/726-detached

for p in "$clean" "$dirty_edit" "$dirty_new" "$local_only" "$other_branch" "$pushed" "$deleted" "$archived" "$stash_open" "$stash_disp" \
  "$stash_pub" "$stash_newest" "$stash_older" "$stash_both" "$stash_disp2" "$detached" "$detached_pub"; do
  rr_record 726 clone "$p" item
done
rr_record 726 worktree "$wt_dirty" item
rr_record 726 worktree "$wt_clean" item
rr_log 726 "resource-disposition: path=$stash_disp_sha disposition=patch:/tmp/stash-726.patch decision=https://github.com/TiesL/spec-driven-guardrails/issues/726#issuecomment-1"
rr_log 726 "resource-disposition: path=$stash_disp2_sha disposition=patch:/tmp/stash-726-old.patch decision=https://github.com/TiesL/spec-driven-guardrails/issues/726#issuecomment-1"

# Premises, asserted (a failure with `premise broken` otherwise; A108 addendum 9, the remote OIDs and the owner's own status decide what each row proves).
adv_out="$("$G" ls-remote "$ORIGIN" 2>/dev/null)"
[ -n "$adv_out" ] || fail "S737 — premise broken: the origin advertises nothing"
adv_premise() { # sha yes|no desc -> yes: the origin advertises a ref at exactly that commit; no: the origin holds no such object, so no advertised tip reaches it
  if [ "$2" = yes ]; then
    grep -q "^${1}[[:space:]]" <<<"$adv_out" || fail "S737 — premise broken: $3 ($1) is not advertised by the origin, though the row needs it so"
  else
    ! "$G" -C "$ORIGIN" cat-file -e "$1^{commit}" 2>/dev/null || fail "S737 — premise broken: $3 ($1) is held by the origin, though the row needs no advertised tip to reach it"
  fi
}
own_premise() { # clone want desc -> the owner's git status in the clone exits 0 and prints exactly want ('' = nothing)
  local o r; o="$(GIT_OPTIONAL_LOCKS=0 "$G" -C "$1" status --porcelain=v1 2>&1)"; r=$?
  if [ "$r" != 0 ] || [ "$o" != "$2" ]; then fail "S737 — premise broken: the owner's git status in $(basename "$1") ($3) exits $r and prints '$(printf '%s' "$o" | tr '\n' '|')', not 0 and '$2'"; fi
}
stash_n() { # clone n desc -> the clone's stash list holds exactly n entries
  local c; c="$("$G" -C "$1" stash list --format=%H | wc -l | tr -d ' ')"
  [ "$c" = "$2" ] || fail "S737 — premise broken: the stash list of $(basename "$1") ($3) holds $c entries, not $2"
}
adv_premise "$stash_sha" no "the entry of stash-open"
adv_premise "$stash_disp_sha" no "the entry of stash-disposed"
adv_premise "$stash_pub_a" yes "the only entry of stash-pub"
adv_premise "$stash_newest_a" no "the older entry of stash-newest"
adv_premise "$stash_newest_b" yes "the newest entry of stash-newest"
adv_premise "$stash_older_a" yes "the older entry of stash-older"
adv_premise "$stash_older_b" no "the newest entry of stash-older"
adv_premise "$stash_both_a" yes "the older entry of stash-both"
adv_premise "$stash_both_b" yes "the newest entry of stash-both"
adv_premise "$stash_disp2_sha" no "the older entry of stash-disposed-old, the one a disposition names"
adv_premise "$stash_disp2_b" yes "the newest entry of stash-disposed-old"
adv_premise "$("$G" -C "$detached" rev-parse HEAD)" no "the detached HEAD of detached"
adv_premise "$("$G" -C "$detached_pub" rev-parse HEAD)" yes "the detached HEAD of detached-pub"
for c in "$stash_open" "$stash_disp" "$stash_pub" "$stash_newest" "$stash_older" "$stash_both" "$stash_disp2" "$detached" "$detached_pub" "$wt_clean"; do
  own_premise "$c" "" "its work tree is clean: a stash or a commit alone decides its verdict"
done
for c in "$stash_open" "$stash_disp" "$stash_pub"; do stash_n "$c" 1 "one entry"; done
for c in "$stash_newest" "$stash_older" "$stash_both" "$stash_disp2"; do stash_n "$c" 2 "two entries"; done

before="$(rr_snapshot)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S737"
expect_result complete "S737"
expect_no_unsupported "S737"

# dirty (A108 addendum 10: an uncommitted edit, an untracked file and an ignored file travel with the folder)
expect_due "$clean" "S737 control, green now: a clean, fully pushed clone is due"
expect_due "$dirty_edit" "S737 (Decision 143) a clone with a modified tracked file is due: the edit travels with the folder (red now: dirty)"
expect_due "$dirty_new" "S737 (Decision 143) a clone with an untracked file is due: the file travels with the folder (red now: dirty)"
expect_keep_only "$wt_dirty" trash:not-movable-intact "S737 (Decision 143) a registered linked worktree with a modified file is kept trash:not-movable-intact and nothing else: its other evidence is not read (red now: dirty and more)"
expect_keep_not "$wt_clean" dirty "S737 control, green now: no dirty reason on a clean worktree"
expect_keep_only "$wt_clean" trash:not-movable-intact "S737 control, green now (A108 addendum 9): a clean, merged linked worktree is never due: its index, HEAD and administrative data are in the shared repository, so its one reason is trash:not-movable-intact"
expect_keep_not "$clean" dirty "S737 control, green now: no dirty reason on a clean clone"
[ "$(tail -n 1 "$dirty_edit/f")" = changed ] && [ -f "$dirty_new/untracked.txt" ] || fail "S737 — the report changed the edit or the untracked file of a dirty clone"

# local commits (A108 addendum 10: a commit on no remote tip travels with the folder; no fetch, no remote tip is read)
expect_due "$local_only" "S737 (Decision 143) a commit on no remote tip: the clone is due (red now: local-commits)"
expect_due "$other_branch" "S737 (Decision 143) an unpushed commit on a branch that is not checked out: the clone is due (red now: local-commits)"
expect_due "$pushed" "S737 control, green now: a commit present on origin/wip tip"
expect_due "$archived" "S737 control, green now: a commit kept on an archive/ ref"
expect_due "$deleted" "S737 (Decision 143) a commit only on a remote ref that was deleted: the clone is due (red now: local-commits)"
expect_due "$detached" "S737 (Decision 143) a commit that only a detached HEAD holds: the clone is due (red now: local-commits)"
expect_due "$detached_pub" "S737 control, green now: a detached HEAD whose commit an advertised archive ref holds"

# a stash of a clone (A108 addendum 10: every entry, whatever the remote advertises and whatever a disposition says, travels with the folder)
for p in "$stash_open" "$stash_disp" "$stash_newest" "$stash_older" "$stash_disp2"; do
  expect_due "$p" "S737 (Decision 143) a clone whose stash holds an entry on no remote tip is due: the stash travels with the folder (red now: stash)"
done
expect_due "$stash_pub" "S737 control: a stash whose only entry is reachable from an advertised remote tip is due"
expect_due "$stash_both" "S737 control: a stash whose two entries are both reachable from advertised tips is due"
for p in "$stash_pub" "$stash_newest" "$stash_older" "$stash_both" "$stash_disp2"; do
  expect_keep_not "$p" local-commits "S737 a clone whose HEAD is a published commit holds no local-commits, whatever its stash holds"
done

# kind=stash resource: a stash in the main checkout is never due, there is no folder to move: kept trash:not-movable-intact and nothing else,
# with or without a disposition (A108 addendum 10: a disposition is not read)
echo m >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
st_no="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_record 726 stash "$st_no" item
echo m2 >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
st_yes="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_record 726 stash "$st_yes" item
rr_log 726 "resource-disposition: path=$st_yes disposition=archive:archive/726-stash decision=https://github.com/TiesL/spec-driven-guardrails/issues/726#issuecomment-2"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_keep_only "$st_no" trash:not-movable-intact "S737 (Decision 143) a standalone stash record without a disposition is kept trash:not-movable-intact and nothing else (red now: stash)"
expect_keep_only "$st_yes" trash:not-movable-intact "S737 control, green now (A108 addendum 9): a standalone stash record with its disposition is kept trash:not-movable-intact"
[ "$("$G" -C "$MAIN" stash list | wc -l | tr -d ' ')" = 2 ] || fail "S737 — the reporter dropped a stash"

# No lock search runs (A108 addendum 10: no lock is a due fact). The old search ran through find; the fake find logs what it is asked.
if [ -s "$FIX/find-calls.txt" ] && grep -qi 'lock' "$FIX/find-calls.txt"; then
  fail "S737 (Decision 143) — a lock search ran through find ($(grep -i 'lock' "$FIX/find-calls.txt" | head -n 1)): no lock is a due fact (red now: the lock search runs)"
fi

# --- A68 Addendum 2, amendment 1 (#787 C1): a failing `worktree list` leaves the protected set unknown ----------------
# The fake git exits 1 for `worktree list` and runs the real git otherwise. At 091c329 a scratch or clone record still
# gets a due line (only worktree records are rejected); green: both are rejected with a note, never due.
rr_issue 880 open; rr_pr 120 closed yes feature/880-x release/742-process-hygiene
mkdir -p "$W/wtfail-scratch"; rr_record 880 scratch "$W/wtfail-scratch" item
wtf_clone="$(rr_clone wtfail-clone)"; rr_record 880 clone "$wtf_clone" item
RR_LSOF_MODE=other; export RR_LSOF_MODE
RR_GIT_MODE=wtfail; export RR_GIT_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 880
unset RR_GIT_MODE
expect_rc 0 "S737 C1 worktree list fails: exit 0 (advisory)"
expect_rejected "$W/wtfail-scratch" "S737 C1 worktree list fails: a scratch record is rejected"
expect_rejected_not_due "$wtf_clone" "S737 C1 worktree list fails: a clone record is rejected"
grep -q 'worktree list' <<< "$err" || fail "S737 C1 worktree list fails: no note about the failed list (stderr: $(printf '%s' "$err" | head -n 2))"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 880
expect_due "$W/wtfail-scratch" "S737 C1 worktree list fails, green counterpart: with a working git the same scratch record is due"
expect_due "$wtf_clone" "S737 C1 worktree list fails, green counterpart: with a working git the same clone record is due"

# no fetch, nothing changed
after="$(rr_snapshot)"
[ -n "$(rr_git_write_calls "$FIX/git-calls.txt")" ] && fail "S737 — git write or fetch call: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 3)"
[ -s "$FIX/git-calls.txt" ] || fail "S737 — the reporter ran no git command (checks cannot have run)"
# the snapshot differs by the stashes this case itself added; compare per resource set instead
[ "$(printf '%s' "$before" | grep -c FETCH_HEAD)" = "$(printf '%s' "$after" | grep -c FETCH_HEAD)" ] || fail "S737 — FETCH_HEAD appeared: the reporter fetched"

# --- A68 Addendum 2, amendment 2 (#787 E1, E3): a partial worktree list is not a protected set ---------------------------
# The fake git prints only the main entry for `worktree list` and exits 1. At 0120097 a line parser would take that for the
# whole list; the list is read NUL-delimited with its status checked, so a partial list is a failed read (E1). The control
# before it: with the whole list a dirty linked worktree recorded as scratch is rejected and an unrelated record is due.
rr_issue 881 open; rr_pr 121 closed yes feature/881-x release/742-process-hygiene
wtp="$W/wts/wt-partial"; "$G" -C "$MAIN" worktree add -q "$wtp" -b wip/787-wt-partial origin/main 2>/dev/null
echo uncommitted > "$wtp/work.txt"
mkdir -p "$W/ok-scratch881"
rr_record 881 scratch "$wtp" item
rr_issue 1881 open; rr_pr 1121 closed yes feature/1881-x release/742-process-hygiene   # F (amendment 4): a due control runs alone, in a complete run
rr_record 1881 scratch "$W/ok-scratch881" item
RR_LSOF_MODE=other; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" 881
expect_rc 0 "S737 E1 whole list"
expect_rejected_not_due "$wtp" "S737 E1 control: with the whole list a dirty linked worktree recorded as scratch is rejected (it is a protected worktree)"
rr_run --session "$RR_SESSION" 1881
expect_result complete "S737 E1 control run"
expect_due "$W/ok-scratch881" "S737 E1 control: with the whole list the unrelated scratch record is due"
[ -f "$wtp/work.txt" ] || fail "S737 E1 — the reporter removed a file"
RR_GIT_MODE=wtpartial; export RR_GIT_MODE
rr_run --session "$RR_SESSION" 881 1881
unset RR_GIT_MODE
expect_rejected_not_due "$wtp" "S737 E1 pair: git prints only the main entry and exits 1; the dirty worktree is rejected"
expect_rejected "$W/ok-scratch881" "S737 E1 pair: a partial list from git leaves the protected set unknown, so every scratch record is rejected"
grep -q 'worktree list' <<< "$err" || fail "S737 E1 pair: no note about the failed list (stderr: $(printf '%s' "$err" | head -n 2))"

# --- A68 Addendum 2, amendment 3 (#787 E4c), reshaped by A108 addendum 10: the git directory of a recorded clone is no longer read -----------------
# The arm held a clone whose gitfile names a symlink to a git directory called gd<LF> (git strips whitespace from a literal gitfile path, so the
# literal route is unreachable here), and the lock search read that directory by name: a name that cannot be read exactly kept the clone with
# unverifiable:git. No lock is searched and no Git runs in a candidate folder now, so nothing reads the name. What is left of the arm is the
# storage the gitfile names: it lies outside the folder, an intact Trash move cannot carry it, and the clone is kept trash:not-movable-intact
# and nothing else (S1130 holds that world with its other shapes). The control is an ordinary clone with no lock: due.
LF=$'\n'
rr_issue 882 open; rr_pr 122 closed yes feature/882-x release/742-process-hygiene
mkdir -p "$W/gd${LF}" "$W/gd"
a34="$(rr_clone gdlf)"; a34ok="$(rr_clone gdok)"
mv "$a34/.git"/* "$W/gd${LF}/"; rmdir "$a34/.git"; ln -s "$W/gd${LF}" "$W/gdlink"; printf 'gitdir: %s\n' "$W/gdlink" > "$a34/.git"
: > "$W/gd${LF}/index.lock"
"$G" -C "$a34" rev-parse --git-dir >/dev/null 2>&1 || fail "S737 A3-4 — fixture: git does not read the gitfile of the newline git directory"
rr_record 882 clone "$a34" item
rr_issue 1882 open; rr_pr 1122 closed yes feature/1882-x release/742-process-hygiene
rr_record 1882 clone "$a34ok" item
RR_LSOF_MODE=other; export RR_LSOF_MODE
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 882
expect_rc 0 "S737 A3-4 git directory with a trailing newline"
expect_keep_only "$a34" trash:not-movable-intact "S737 A3-4 (Decision 143) a clone whose gitfile names storage outside the folder is kept trash:not-movable-intact and nothing else: nothing reads the name (red now: unverifiable:git)"
expect_result complete "S737 A3-4 (Decision 143) a git directory that cannot be read is not an unreadable world: no Git runs in the folder (red now: incomplete)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1882
expect_result complete "S737 A3-4 control run"
expect_due "$a34ok" "S737 A3-4 control: an ordinary clone with no lock is due"

test_done
