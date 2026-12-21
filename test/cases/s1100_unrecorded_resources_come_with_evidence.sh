#!/usr/bin/env bash
# S1100 — role-resources.sh lists every unrecorded worktree, clone and non-git directory under --scan with one evidence line (kind, group, reasons), never as due and never moved; the line holds no Git fact of any folder (a clone in any Git state, with any role clone inside it, reads reasons=none), a session that works in an unrecorded path, in a descendant of it or under an alias of it reads active:session, an omitted or broken session list reads unverifiable:sessions, no process is scanned and no Git runs in or at a scanned folder, and a scan changes no byte of any clone (#1065 AC1, AC11; Decision 143; A108 addendum 10)
# Covers: F89
#
# World: eight unrecorded clones (dirty, commit on no ref, clean, stash, lock file, a local wip/<n>-* branch whose item has an open
# PR, three states at once, one that a session works in), one linked worktree, directories that are no git checkout (a plain one,
# three orch-diff-* as one group, a-742b, tmp.Qw3r9T, one inside another checkout, one that a session works in), and one recorded
# merged clone (due, no evidence line). Not asserted: the order of the evidence lines of different scan directories.
# A108 addendum 10 (Decision 143), the design this case pins: the evidence of an unrecorded path is advisory and holds kind, group and
# the registry, GitHub and session facts that are available; it holds NO Git fact (no dirty, local-commits, stash, lock, open-pr or
# role-clone word: a Git state decides nothing now) and comes from no process scan (no lsof call). The session list is the caller's
# (--sessions <file>): a session in the path, a descendant or an alias (physical identity) is active:session; a list that is omitted,
# missing, unreadable or malformed is unverifiable:sessions. The byte witnesses stay: unrecorded clones that hold launcher-made role
# clones (dirty, untracked, a commit nothing holds, a stash, a lock, a gitfile, stale index metadata) are left byte for byte as they
# were, and no Git call has such a folder for its working directory, -C, --git-dir, --work-tree, GIT_DIR or GIT_WORK_TREE.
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
[ -x "$RR_SCRIPT" ] || fail "S1100 — role-resources.sh is missing or not executable at the repository root"

rr_issue 1100 open
rr_issue 1109 open; rr_pr 19 closed yes feature/1109-x main
rr_pr 11 open no feature/1100-pr main

dirty="$(rr_clone dirty)";       echo d >> "$dirty/f"
ahead="$(rr_clone ahead)";       rr_commit "$ahead" unpushed
clean="$(rr_clone clean)"
stashed="$(rr_clone stashed)";   echo s >> "$stashed/f"; "$G" -C "$stashed" stash -q
locked="$(rr_clone locked)";     : > "$locked/.git/index.lock"
withpr="$(rr_clone withpr)";     "$G" -C "$withpr" checkout -q -b wip/1100-pr
many="$(rr_clone many)";         rr_commit "$many" c1; echo s >> "$many/f"; "$G" -C "$many" stash -q; echo d >> "$many/f"
usedc="$(rr_clone usedclone)"
recorded="$(rr_clone recorded)"; rr_record 1109 clone "$recorded" item
mkdir -p "$SCRATCH/plain/deep/er" "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3" \
  "$SCRATCH/a-742b" "$SCRATCH/tmp.Qw3r9T" "$SCRATCH/useddir"
echo x > "$SCRATCH/orch-diff-aaa1/arm-prompt.txt"
wt="$W/wts/wt-1100"; "$G" -C "$MAIN" worktree add -q "$wt" -b wip/726-wt-1100 origin/main 2>/dev/null
"$G" clone -q "$ORIGIN" "$W/scan2" 2>/dev/null; mkdir -p "$W/scan2/inner"   # a directory inside another checkout
ln -s "$clean" "$W/alias-of-clean"                                            # a second spelling of the clean clone (outside every scan directory)

expect_evidence() { # path kind group reasons desc
  local lines n
  lines="$(rr_attached "$1" evidence)"
  n="$(printf '%s' "$lines" | grep -c .)"
  if [ "$n" != 1 ]; then fail "$5 — expected one evidence line after the unrecorded line of $1, got $n"; return 0; fi
  [ "$lines" = "evidence $1 kind=$2 group=$3 reasons=$4" ] || fail "$5 — evidence line is '$lines', expected 'evidence $1 kind=$2 group=$3 reasons=$4'"
}
expect_evidence_has() { # path token desc: the reasons of the evidence line hold the token
  local lines r
  lines="$(rr_attached "$1" evidence)"
  r="$(printf '%s' "$lines" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  if [ -z "$lines" ]; then fail "$3 — no evidence line after the unrecorded line of $1"; return 0; fi
  grep -Fxq -- "$2" <<<"$r" || fail "$3 — reasons of $1 lack $2: $lines"
}

# --- the report, read-only, complete, with an empty session list that was read successfully ------------------------------
before="$(rr_snapshot)"
rr_ctx_reset; : > "$FIX/lsof-calls.txt"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" --scan "$W/scan2" 1100 1109
after="$(rr_snapshot)"
expect_rc 0 "S1100"
expect_result complete "S1100 a world without a failed probe (an empty session list is a successful read)"
expect_no_unsupported "S1100"
[ "$before" = "$after" ] || fail "S1100 — the reporter changed the fixture world"
expect_no_witness "S1100"
# no process scan and no Git in or at a scanned folder: the evidence comes from the registry, GitHub, the session list and the shape of the folder
[ ! -s "$FIX/lsof-calls.txt" ] || fail "S1100 — the reporter scanned processes (lsof): $(head -n 1 "$FIX/lsof-calls.txt")"
into="$(rr_git_into "$SCRATCH" "$W/scan2" "$wt")"
[ -z "$into" ] || fail "S1100 — the reporter ran Git in or at a scanned folder: $(printf '%s' "$into" | head -n 2 | tr '\n' '|')"

for p in "$dirty" "$ahead" "$clean" "$stashed" "$locked" "$withpr" "$many" "$usedc" "$wt"; do
  expect_unrecorded "$p" "S1100 an unrecorded clone or worktree is listed"
done
for p in "$SCRATCH/plain" "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3" \
  "$SCRATCH/a-742b" "$SCRATCH/tmp.Qw3r9T" "$SCRATCH/useddir" "$W/scan2/inner"; do
  expect_unrecorded "$p" "S1100 a directory that is no git checkout is listed (AC1)"
done
expect_due "$recorded" "S1100 the recorded merged clone is due"
[ "$(grep -c '^due ' <<<"$out")" = 1 ] || fail "S1100 — a due line besides the recorded clone: $(grep '^due ' <<<"$out" | head -n 3 | tr '\n' '|')"

# the evidence line: shape, kind, group; no Git fact of a clone in any state (A108 addendum 10: red while the reporter still reads them)
expect_evidence "$dirty" clone dirty none "S1100 a dirty clone reads no reason: a Git state decides nothing"
expect_evidence "$ahead" clone ahead none "S1100 a clone with a commit on no ref reads no reason"
expect_evidence "$clean" clone clean none "S1100 clean clone"
expect_evidence "$stashed" clone stashed none "S1100 a clone with a stash entry reads no reason"
expect_evidence "$locked" clone locked none "S1100 a clone with a lock file reads no reason (no lock scan)"
expect_evidence "$withpr" clone withpr none "S1100 the local wip/<n>-* branch of a clone is not read, so the open PR of its item is no evidence of the clone"
expect_evidence "$many" clone many none "S1100 a clone in three Git states at once reads no reason"
expect_evidence "$usedc" clone usedclone none "S1100 a clone that no session works in"
expect_evidence "$wt" worktree wt none "S1100 linked worktree"
expect_evidence "$SCRATCH/plain" directory plain none "S1100 non-git directory, no separator in the name"
expect_evidence "$SCRATCH/useddir" directory useddir none "S1100 a directory that no session works in"
expect_evidence "$SCRATCH/orch-diff-aaa1" directory orch-diff none "S1100 orch-diff-* directory (group key drops the last token)"
expect_evidence "$SCRATCH/orch-diff-bbb2" directory orch-diff none "S1100 orch-diff-* directory"
expect_evidence "$SCRATCH/orch-diff-ccc3" directory orch-diff none "S1100 orch-diff-* directory"
expect_evidence "$SCRATCH/a-742b" directory a none "S1100 a-742b is group a"
expect_evidence "$SCRATCH/tmp.Qw3r9T" directory tmp none "S1100 tmp.Qw3r9T is group tmp"
expect_evidence "$W/scan2/inner" directory inner none "S1100 a directory inside another checkout is a directory, not a clone (its own top level is not itself)"
# the evidence line comes right after its unrecorded line; no recorded line carries one; the retired at-stake and suggest lines are printed nowhere
for k in evidence at-stake suggest; do
  [ -z "$(rr_attached "$recorded" "$k")" ] || fail "S1100 — a $k line follows the recorded clone: $(rr_attached "$recorded" "$k")"
done
grep -Eq '^(at-stake|suggest) ' <<<"$out" && fail "S1100 — an at-stake or suggest line was printed: $(grep -E '^(at-stake|suggest) ' <<<"$out" | head -n 1)"
# the three orch-diff-* directories are adjacent: one decision can cover the group
seq="$(printf '%s\n' "$out" | awk '$1 == "unrecorded" { print $2 }')"
want="$(printf '%s\n' "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3")"
case "$seq" in *"$want"*) ;; *) fail "S1100 — the three orch-diff-* lines are not adjacent: $(printf '%s' "$seq" | tr '\n' ' ')" ;; esac
# every evidence line has the one shape
bad="$(grep '^evidence ' <<<"$out" | grep -Ev '^evidence [^ ]+ kind=(worktree|clone|directory) group=[^ ]+ reasons=[^ ]+$')"
[ -z "$bad" ] || fail "S1100 — an evidence line has another shape: $(printf '%s' "$bad" | head -n 1)"

# --- a session in an unrecorded resource: active:session, for a clone and for a directory ----------------------------
rr_session_add "$usedc" "$SCRATCH/useddir"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_rc 0 "S1100 a session list that names two paths"
expect_result complete "S1100 a session in an unrecorded path leaves the run complete"
expect_evidence "$usedc" clone usedclone active:session "S1100 a session works in an unrecorded clone"
expect_evidence "$SCRATCH/useddir" directory useddir active:session "S1100 a session works in an unrecorded directory (a directory gets only the session reason)"
expect_evidence "$clean" clone clean none "S1100 a clone that no session works in is untouched by a list that names others"
# a session in a DESCENDANT of the folder works in the folder; a session under another spelling of it (a link) works in it too (physical identity)
rr_session_clear; rr_session_add "$SCRATCH/plain/deep/er"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_evidence "$SCRATCH/plain" directory plain active:session "S1100 a session in a descendant of an unrecorded directory"
rr_session_clear; rr_session_add "$W/alias-of-clean"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_evidence "$clean" clone clean active:session "S1100 a session whose directory is a link to an unrecorded clone"
expect_evidence "$usedc" clone usedclone none "S1100 the other clones stay without a reason"
rr_session_clear

# --- an omitted, missing, unreadable or malformed session list shows as unverifiable:sessions in each line --------------
for mode in omit missing unreadable malformed-relative malformed-control malformed-nul; do
  if [ "$mode" = unreadable ] && [ "$(id -u)" = 0 ]; then continue; fi   # root reads a file with no permission bits: the arm proves nothing there
  RR_SESSIONS_MODE="$mode" rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
  expect_rc 0 "S1100 session list $mode"
  expect_evidence_has "$clean" unverifiable:sessions "S1100 session list $mode: no session fact for an unrecorded clone"
  expect_evidence_has "$SCRATCH/plain" unverifiable:sessions "S1100 session list $mode: no session fact for an unrecorded directory"
  grep -q '^due ' <<<"$out" && fail "S1100 — session list $mode: a due line was printed: $(grep '^due ' <<<"$out" | head -n 1)"
done
RR_SESSIONS_MODE=ok

# --- a path with a control character is dropped with a note; the others in that directory are still listed -------
mkdir -p "$W/scan3/okdir" "$W/scan3/bad"$'\t'"dir"
rr_run --session "$RR_SESSION" --scan "$W/scan3" 1100
expect_unrecorded "$W/scan3/okdir" "S1100 a directory next to a path with a control character is listed"
expect_evidence "$W/scan3/okdir" directory okdir none "S1100 evidence for the directory next to a control-character path"
grep -q 'bad' <<<"$out" && fail "S1100 — the control-character path reached stdout: $(grep 'bad' <<<"$out" | head -n 1 | tr -c ' -~' '?')"
grep -qi 'control character' <<<"$err" || fail "S1100 — no stderr note for the path with a control character (stderr: $(printf '%s' "$err" | head -n 2))"

# --- launcher-made role clones inside unrecorded clones: plain content, never read, never changed ------------------------
# In a scan directory of its own, so that rr_snapshot (which runs git status itself) never refreshes an index before the scan.
SC4="$W/scan4"; mkdir -p "$SC4"
rr_index_witness_works "S1100"   # control: a plain git status rewrites a stale index, so the witness below can fail
mkx() { # name -> an unrecorded clone in $SC4 with one launcher-made role clone: $x the clone, $r the role clone
  x="$(rr_clone_in "$SC4" "$1")"; r="$(rr_role_clone "$x")"
  [ -d "$r/.git" ] || fail "S1100 — the fixture could not make a role clone for $1"
}
mkx rcd; rcd="$x"; rr_role_edit "$r"
mkx rcu; rcu="$x"; rr_role_untracked "$r"
mkx rcc; rcc="$x"; rr_role_commit "$r"
mkx rcs; rcs="$x"; rr_role_stash "$r"
mkx rcl; rcl="$x"; rr_role_lock "$r" index.lock
mkx rcb; rcb="$x"; rr_role_gitfile "$r"
mkx rcm; rcm="$x"; rr_role_commit "$r"; rr_role_stash "$r"; rr_role_edit "$r"; rr_role_lock "$r" index.lock
mkx rc2; rc2="$x"; rr_role_edit "$r"; r2="$(rr_role_clone "$rc2")"; rr_role_edit "$r2"
mkx rcn; rcn="$x"; run="$(dirname "$r")"; mkdir -p "$run/tmp"; : > "$run/tmp/scratch.txt"   # a clean role clone and the scratch beside it
mkx rcy; rcy="$x"; rcy_role="$r"; rr_stale "$r"                  # the role clone's index is stale
rcx="$(rr_clone_in "$SC4" rcx)"; rr_stale "$rcx"                  # the clone's own index is stale (and it has no role clone)
sig_x="$(rr_index_sig "$rcx")"; sig_y="$(rr_index_sig "$rcy_role")"
[ -n "$sig_x" ] && [ -n "$sig_y" ] || fail "S1100 — the fixture has no .git/index to compare"
before_sum="$(rr_tree_sum "$SC4")"

rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC4" 1100
expect_rc 0 "S1100 role clones"
expect_result complete "S1100 role clones: nothing in them is read, so nothing can fail"
expect_no_unsupported "S1100 role clones"
expect_no_witness "S1100 role clones"
for q in "$rcd" "$rcu" "$rcc" "$rcs" "$rcl" "$rcb" "$rcm" "$rc2" "$rcn" "$rcx" "$rcy"; do
  expect_unrecorded "$q" "S1100 an unrecorded clone that holds a role clone is only reported"
done
grep -q '^due ' <<<"$out" && fail "S1100 — a due line for an unrecorded clone: $(grep '^due ' <<<"$out" | head -n 1)"
expect_evidence "$rcd" clone rcd none "S1100 a role clone with an edited tracked file adds no word to its holder's line"
expect_evidence "$rcu" clone rcu none "S1100 a role clone with an untracked file adds no word"
expect_evidence "$rcc" clone rcc none "S1100 a commit in a role clone adds no word"
expect_evidence "$rcs" clone rcs none "S1100 a stash entry in a role clone adds no word"
expect_evidence "$rcl" clone rcl none "S1100 an index.lock in a role clone adds no word"
expect_evidence "$rcb" clone rcb none "S1100 a role clone whose .git is a gitfile adds no word (nothing is read, so nothing is unverifiable)"
expect_evidence "$rcm" clone rcm none "S1100 a role clone in four states adds no word"
expect_evidence "$rc2" clone rc2 none "S1100 two dirty role clones add no word"
expect_evidence "$rcn" clone rcn none "S1100 a clean role clone, and the scratch next to it, give no reason"
expect_evidence "$rcx" clone rcx none "S1100 a stale index of the clone itself is no reason"
expect_evidence "$rcy" clone rcy none "S1100 a stale index of a role clone is no reason"
bad="$(grep '^evidence ' <<<"$out" | grep -Ev '^evidence [^ ]+ kind=(worktree|clone|directory) group=[^ ]+ reasons=[^ ]+$')"
[ -z "$bad" ] || fail "S1100 role clones — an evidence line has another shape: $(printf '%s' "$bad" | head -n 1)"
into="$(rr_git_into "$SC4")"
[ -z "$into" ] || fail "S1100 role clones — the reporter ran Git in or at an unrecorded clone or its role clone: $(printf '%s' "$into" | head -n 2 | tr '\n' '|')"
# the scan reads and writes nothing: not one byte of any clone or role clone changed, the stale indexes included, and no lock was left
[ "$(rr_tree_sum "$SC4")" = "$before_sum" ] || fail "S1100 — the scan changed a file under $SC4: $(diff <(printf '%s\n' "$before_sum") <(rr_tree_sum "$SC4") | head -n 4 | tr '\n' '|')"
[ "$(rr_index_sig "$rcx")" = "$sig_x" ] || fail "S1100 — the scan rewrote the stale .git/index of an unrecorded clone (git status without GIT_OPTIONAL_LOCKS=0): was '$sig_x', is '$(rr_index_sig "$rcx")'"
[ "$(rr_index_sig "$rcy_role")" = "$sig_y" ] || fail "S1100 — the scan rewrote the stale .git/index of a role clone"
[ ! -e "$rcx/.git/index.lock" ] || fail "S1100 — the scan left an index.lock in an unrecorded clone"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1100 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"

leak_dir_empty "$LEAK" "S1100"
test_done
