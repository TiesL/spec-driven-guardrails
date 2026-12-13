#!/usr/bin/env bash
# S1100 — role-resources.sh lists every unrecorded worktree, clone and non-git directory under --scan with one evidence line (kind, group, reasons), never as due, and a failed probe never makes the run incomplete (#1065 AC1, AC2; A108 D5 and addendum 1 M8)
# Covers: F89
#
# World: eight unrecorded clones (dirty, commit on no ref, clean, stash, lock file, open PR for the item of a local
# wip/<n>-* branch, three reasons at once, a process in it), one linked worktree, directories that are no git
# checkout (a plain one, three orch-diff-* as one group, a-742b, tmp.Qw3r9T, one inside another checkout), a clone
# with another origin (unlisted), and one recorded merged clone (due, no evidence line). Not asserted: the order of
# the evidence lines of different scan directories, and what a probe prints beyond its name.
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
lsofc="$(rr_clone lsofclone)"
recorded="$(rr_clone recorded)"; rr_record 1109 clone "$recorded" item
mkdir -p "$SCRATCH/plain" "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3" \
  "$SCRATCH/a-742b" "$SCRATCH/tmp.Qw3r9T" "$SCRATCH/lsofdir"
echo x > "$SCRATCH/orch-diff-aaa1/arm-prompt.txt"
"$G" init -q --bare "$W/other.git"; "$G" clone -q "$W/other.git" "$SCRATCH/other-origin" 2>/dev/null
wt="$W/wts/wt-1100"; "$G" -C "$MAIN" worktree add -q "$wt" -b wip/726-wt-1100 origin/main 2>/dev/null
"$G" clone -q "$ORIGIN" "$W/scan2" 2>/dev/null; mkdir -p "$W/scan2/inner"   # a directory inside another checkout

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

# --- the report, read-only, complete ------------------------------------------------------------------
before="$(rr_snapshot)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" --scan "$W/scan2" 1100 1109
after="$(rr_snapshot)"
expect_rc 0 "S1100"
expect_result complete "S1100 a world without a failed probe"
expect_no_unsupported "S1100"
[ "$before" = "$after" ] || fail "S1100 — the reporter changed the fixture world"
expect_no_witness "S1100"

for p in "$dirty" "$ahead" "$clean" "$stashed" "$locked" "$withpr" "$many" "$lsofc" "$wt"; do
  expect_unrecorded "$p" "S1100 an unrecorded clone or worktree is listed"
done
for p in "$SCRATCH/plain" "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3" \
  "$SCRATCH/a-742b" "$SCRATCH/tmp.Qw3r9T" "$SCRATCH/lsofdir" "$W/scan2/inner"; do
  expect_unrecorded "$p" "S1100 a directory that is no git checkout is listed (AC1)"
done
grep -qF -- "$SCRATCH/other-origin" <<<"$out" && fail "S1100 — a clone with another origin is listed: $(grep -F -- "$SCRATCH/other-origin" <<<"$out" | head -n 1)"
expect_due "$recorded" "S1100 the recorded merged clone is due"
[ "$(grep -c '^due ' <<<"$out")" = 1 ] || fail "S1100 — a due line besides the recorded clone: $(grep '^due ' <<<"$out" | head -n 3 | tr '\n' '|')"

# the evidence line: shape, kind, group, reasons in the order of the checks
expect_evidence "$dirty" clone dirty dirty "S1100 dirty clone"
expect_evidence "$ahead" clone ahead local-commits "S1100 clone with a commit on no ref"
expect_evidence "$clean" clone clean none "S1100 clean clone"
expect_evidence "$stashed" clone stashed stash "S1100 clone with a stash entry"
expect_evidence "$locked" clone locked active:lock "S1100 clone with a lock file"
expect_evidence "$withpr" clone withpr open-pr "S1100 open PR of the item named by a local wip/<n>-* branch"
expect_evidence "$many" clone many dirty,local-commits,stash "S1100 three reasons in the order of the checks"
expect_evidence "$wt" worktree wt none "S1100 linked worktree"
expect_evidence "$SCRATCH/plain" directory plain none "S1100 non-git directory, no separator in the name"
expect_evidence "$SCRATCH/orch-diff-aaa1" directory orch-diff none "S1100 orch-diff-* directory (group key drops the last token)"
expect_evidence "$SCRATCH/orch-diff-bbb2" directory orch-diff none "S1100 orch-diff-* directory"
expect_evidence "$SCRATCH/orch-diff-ccc3" directory orch-diff none "S1100 orch-diff-* directory"
expect_evidence "$SCRATCH/a-742b" directory a none "S1100 a-742b is group a"
expect_evidence "$SCRATCH/tmp.Qw3r9T" directory tmp none "S1100 tmp.Qw3r9T is group tmp"
expect_evidence "$W/scan2/inner" directory inner none "S1100 a directory inside another checkout is a directory, not a clone (its own top level is not itself)"
# the evidence line comes right after its unrecorded line and no recorded line carries one
for k in evidence at-stake suggest; do
  [ -z "$(rr_attached "$recorded" "$k")" ] || fail "S1100 — a $k line follows the recorded clone: $(rr_attached "$recorded" "$k")"
done
# the three orch-diff-* directories are adjacent: one decision can cover the group
seq="$(printf '%s\n' "$out" | awk '$1 == "unrecorded" { print $2 }')"
want="$(printf '%s\n' "$SCRATCH/orch-diff-aaa1" "$SCRATCH/orch-diff-bbb2" "$SCRATCH/orch-diff-ccc3")"
case "$seq" in *"$want"*) ;; *) fail "S1100 — the three orch-diff-* lines are not adjacent: $(printf '%s' "$seq" | tr '\n' ' ')" ;; esac
# every evidence line has the one shape
bad="$(grep '^evidence ' <<<"$out" | grep -Ev '^evidence [^ ]+ kind=(worktree|clone|directory) group=[^ ]+ reasons=[^ ]+$')"
[ -z "$bad" ] || fail "S1100 — an evidence line has another shape: $(printf '%s' "$bad" | head -n 1)"

# --- a process in an unrecorded resource: active:lsof, for a clone and for a directory -------------------------
RR_LSOF_MODE=hit RR_LSOF_HIT="$lsofc" RR_LSOF_DECOY="$SCRATCH/lsofdir" rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_rc 0 "S1100 lsof hit"
expect_result complete "S1100 lsof hit"
expect_evidence "$lsofc" clone lsofclone active:lsof "S1100 a process in an unrecorded clone"
expect_evidence "$SCRATCH/lsofdir" directory lsofdir active:lsof "S1100 a process in an unrecorded directory (a directory gets only the lsof reason)"

# --- a failed probe shows as unverifiable:<check> in its own line and never makes the run incomplete ----------------
RR_FIND_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_rc 0 "S1100 failing find"
expect_result complete "S1100 a failed lock probe on unrecorded clones leaves the run complete (evidence never makes a run incomplete)"
expect_evidence "$clean" clone clean unverifiable:lock "S1100 failed lock probe on a clean clone"
expect_evidence_has "$dirty" dirty "S1100 failed lock probe keeps the other reasons"
expect_evidence_has "$dirty" unverifiable:lock "S1100 failed lock probe on a dirty clone"
expect_evidence "$SCRATCH/plain" directory plain none "S1100 a directory has no git evidence, so a failing find changes nothing for it"
RR_LSOF_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1100
expect_rc 0 "S1100 failing lsof"
expect_result complete "S1100 a failed process probe on unrecorded paths leaves the run complete"
expect_evidence "$SCRATCH/plain" directory plain unverifiable:lsof "S1100 failed lsof on a directory"
expect_evidence_has "$clean" unverifiable:lsof "S1100 failed lsof on a clone"

# --- a path with a control character is dropped with a note; the others in that directory are still listed -------
mkdir -p "$W/scan3/okdir" "$W/scan3/bad"$'\t'"dir"
rr_run --session "$RR_SESSION" --scan "$W/scan3" 1100
expect_unrecorded "$W/scan3/okdir" "S1100 a directory next to a path with a control character is listed"
expect_evidence "$W/scan3/okdir" directory okdir none "S1100 evidence for the directory next to a control-character path"
grep -q 'bad' <<<"$out" && fail "S1100 — the control-character path reached stdout: $(grep 'bad' <<<"$out" | head -n 1 | tr -c ' -~' '?')"
grep -qi 'control character' <<<"$err" || fail "S1100 — no stderr note for the path with a control character (stderr: $(printf '%s' "$err" | head -n 2))"

leak_dir_empty "$LEAK" "S1100"
test_done
