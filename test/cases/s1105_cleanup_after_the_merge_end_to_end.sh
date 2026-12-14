#!/usr/bin/env bash
# S1105 — the manager's cleanup after the merge, on fixtures: report, removal of exactly what is due and unheld, a second report with no unheld due line, nothing left in the temporary directory, and every hold kept, the work in a role clone inside a clone and a record of the same directory under another spelling included (#1065 AC6, AC9, AC12; A108 addendum 1 M5, M8, addendum 2 N9)
# Covers: F89, F90
#
# The manager is the harness rr_cleaner (the test adapter of M5): it runs the reporter from the main checkout,
# removes only `due` paths that no keep line names and that it did not assign a next item, with rm -r and git
# worktree remove, runs the reporter again before each removal, and writes every removal as a new comment.
# World: a registered merged pipeline (clone, worktree, scratch, foreign owner), a clone held open by a process, a
# clone with a next item (held by the manager's input, and a second clone held by the follow-on's keep line), a
# squash-merged clone, closed-unmerged without and with a valid disposition, a resource of an ended foreign session,
# a path removed by hand, a release-branch item (the child's own session removes its scope=item scratch at its merge;
# the pipeline clone, a scope=release record, waits for the release PR), unrecorded paths, an incomplete report, the
# manager's own clone and a running pipeline. Last (A108 addendum 2 and review round 1): a merged clone with a clean
# launcher-made role clone (removed whole) and one with an edited role clone (kept, the file still on disk), and one
# clone recorded under two spellings (a link to the scan directory and its own path) for a merged item and an open
# follow-on item, in both orders (never removed), and for two merged items (removed once). Not asserted: the wording
# of the cleanup comment beyond its lines.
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
[ -x "$RR_SCRIPT" ] || fail "S1105 — role-resources.sh is missing or not executable at the repository root"
MGR=S-manager; PIPE=S-pipeline; ENDED=S-ended; CHILD=S-child
REL=release/742-process-hygiene
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1105

mkc() { # issue name owner [scope] -> a clean recorded clone in $p
  p="$(rr_clone "$2")"; rr_record "$1" clone "$p" "${4:-item}" "$3"
}
mkw() { # issue name owner -> a recorded linked worktree in $p
  p="$W/wts/$2"; "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main 2>/dev/null; rr_record "$1" worktree "$p" item "$3"
}
mks() { # issue name owner -> a recorded scratch directory under the case-local temporary directory in $p
  p="$LEAK/$2"; mkdir -p "$p"; echo n > "$p/n"; rr_record "$1" scratch "$p" item "$3"
}
removed_line() { # path -> 0 when a cleanup comment of the store holds a resource-removed line for the path
  local all; all="$(cat "$FIX"/comment.* 2>/dev/null)"
  grep -qF -- "resource-removed: path=$1 head=" <<<"$all"
}
gone() { [ ! -e "$1" ] || fail "S1105 — $2: still there: $1"; }
there() { [ -e "$1" ] || fail "S1105 — $2: gone: $1"; }
in_removed() { case " $CLN_REMOVED " in *" $1 "*) ;; *) fail "S1105 — $2: not in the cleaner's removed set" ;; esac; }
not_removed() { case " $CLN_REMOVED " in *" $1 "*) fail "S1105 — $2: the cleaner removed it" ;; esac; }

# --- the world ---------------------------------------------------------------------------------------------------
rr_issue 1501 open; rr_pr 151 closed yes feature/1501-x main               # registered and merged, a human merged it
mkc 1501 p1 "$PIPE"; p1="$p"; mkw 1501 p1-wt "$PIPE"; p1w="$p"; mks 1501 p1-scr "$PIPE"; p1s="$p"
rr_issue 1502 open; rr_pr 152 closed yes feature/1502-x main               # merged, its session still open
mkc 1502 held "$PIPE"; held="$p"
rr_issue 1503 open; rr_pr 153 closed yes feature/1503-x main               # merged, and the clone has a next item
mkc 1503 next-a "$PIPE"; next_a="$p"
mkc 1503 next-b "$PIPE"; next_b="$p"
rr_issue 1513 open; rr_pr 163 open no feature/1513-x main                  # the follow-on item of next-b, open
rr_record 1513 clone "$next_b" item "$PIPE"
rr_issue 1504 open; rr_pr 154 closed yes feature/1504-x main               # squash merged, branches deleted
mkc 1504 squash "$PIPE"; squash="$p"; rr_commit "$squash" c1; rr_commit "$squash" c2; rr_pr_head "$squash" 154
rr_issue 1505 closed; rr_pr 155 closed no feature/1505-x main              # closed without a merge, no disposition
mkc 1505 cu-bare "$PIPE"; cu_bare="$p"
rr_issue 1514 closed; rr_pr 164 closed no feature/1514-x main              # closed without a merge, a valid disposition
mkc 1514 cu-disp "$PIPE"; cu_disp="$p"
rr_log 1514 "resource-disposition: path=$cu_disp disposition=discard decision=$URL"
rr_issue 1506 open; rr_pr 156 closed yes fix/1506-x main                   # a foreign session that has ended
mkc 1506 ended "$ENDED"; ended="$p"
rr_issue 1510 open; rr_pr 160 closed yes feature/1510-x main               # a person removed the clone by hand
mkc 1510 hand "$PIPE"; hand="$p"
rr_issue 742 open; rr_pr 200 open no "$REL" main                           # a release-branch item: the release PR is open
rr_issue 1511 open; rr_pr 161 closed yes feature/1511-x "$REL"
mks 1511 child-scr "$CHILD"; child_scr="$p"
mkc 742 pipe-rel "$PIPE" release; pipe_rel="$p"
unrec="$(rr_clone unrec)"; mkdir -p "$SCRATCH/orch-diff-zz1"; echo x > "$SCRATCH/orch-diff-zz1/arm.txt"
ALL="1501 1502 1503 1513 1504 1505 1514 1506 1510 1511 742"

# --- the child's merge into the release branch: the manager does nothing, the child's own session removes its scratch --
rr_cleaner "$MGR" 1511 742
out="$CLN_BEFORE"
expect_keep "$child_scr" active:owner-unverified "S1105 the manager does not own the child's scratch at its merge into the release branch"
expect_keep "$pipe_rel" not-due "S1105 the pipeline clone is a scope=release record: not due while the release PR is open"
[ -z "$CLN_REMOVED" ] || fail "S1105 — the manager removed something at a child's merge into a release branch: $CLN_REMOVED"
there "$child_scr" "the child's scratch after the manager's run"
rr_cleaner "$CHILD" 1511
in_removed "$child_scr" "the child's own session removes its scope=item scratch at its merge"
gone "$child_scr" "the child's scratch after its own session's run"

# --- the manager's first pass, the merge into main read from the hosting service ---------------------------------------
rm -r "$hand"
CLN_ASSIGNED="$next_a" RR_LSOF_MODE=hit RR_LSOF_HIT="$held" rr_cleaner "$MGR" $ALL
out="$CLN_BEFORE"
expect_rc 0 "S1105 first report"
expect_result complete "S1105 the first report is complete (the hand-removed path has its line)"
expect_due "$p1" "S1105 registered and merged: the clone is due from the manager's session"
expect_due "$p1w" "S1105 registered and merged: the worktree is due"
expect_due "$p1s" "S1105 registered and merged: the scratch directory is due"
expect_due "$squash" "S1105 a squash-merged clone is due (AC14)"
expect_due "$cu_disp" "S1105 closed without a merge, with a valid disposition: due for that path"
expect_due "$ended" "S1105 a resource of an ended foreign session, merged into main, is due"
expect_keep "$held" active:lsof "S1105 a clone whose session is still open stays kept"
expect_due "$next_a" "S1105 the reporter reads next-a as due; only the manager knows it has a next item"
l="$(rr_verdict "$next_b")"
case "$l" in *"due $next_b item=#1503"*) ;; *) fail "S1105 — next-b has no due line for its merged item: $l" ;; esac
case "$l" in *"keep $next_b item=#1513 reason="*not-due*) ;; *) fail "S1105 — next-b has no keep ... not-due line for the follow-on item: $l" ;; esac
expect_keep "$cu_bare" closed-unmerged "S1105 closed without a merge and no disposition stays kept"
expect_keep "$pipe_rel" not-due "S1105 the release PR is still open"
expect_no_line "$hand" "S1105 a path removed by hand has no verdict line once its removed line exists"
expect_unrecorded "$unrec" "S1105 an unrecorded clone is only reported"
expect_unrecorded "$SCRATCH/orch-diff-zz1" "S1105 an unrecorded directory is only reported"

for q in "$p1" "$p1w" "$p1s" "$squash" "$cu_disp" "$ended"; do in_removed "$q" "a due and unheld resource"; gone "$q" "a due and unheld resource"; done
for q in "$held" "$next_a" "$next_b" "$cu_bare" "$pipe_rel" "$unrec" "$SCRATCH/orch-diff-zz1"; do not_removed "$q" "a held, kept or unrecorded resource"; there "$q" "a held, kept or unrecorded resource"; done
for q in "$next_a" "$next_b"; do
  case " $CLN_KEPT " in *" $q "*) ;; *) fail "S1105 — a clone with a next item is not in the cleaner's kept set: $q" ;; esac
done
removed_line "$hand" || fail "S1105 — no resource-removed line for the hand-removed path"
grep -qF -- "resource-removed: path=$hand head=unknown report=missing" "$FIX"/comment.* || fail "S1105 — the hand-removed line is not head=unknown report=missing"
for q in "$p1" "$p1w" "$p1s" "$squash" "$cu_disp" "$ended"; do removed_line "$q" || fail "S1105 — no resource-removed line for $q"; done
all="$(cat "$FIX"/comment.*)"
grep -qF -- "resource-kept: path=$held reason=" <<<"$all" || fail "S1105 — the cleanup comment lacks the resource-kept line of the clone that is waiting"
# the second report: no due line besides the two clones the manager holds back itself
out="$CLN_AFTER"
expect_result complete "S1105 the second report is complete"
while IFS= read -r l; do
  q="${l#due }"; q="${q%% item=#*}"
  case "$q" in "$next_a"|"$next_b") ;; *) fail "S1105 — a due line is left after the removals: $l" ;; esac
done < <(grep '^due ' <<<"$out")
rr_git_bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$rr_git_bad" ] || fail "S1105 — the reporter ran a git write or fetch: $(printf '%s' "$rr_git_bad" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1105"

# --- the session closes, the follow-on merges, the release merges into main: the second pass removes the rest --------------
rr_pr_state 163 closed yes
rr_pr_state 200 closed yes
CLN_ASSIGNED="" rr_cleaner "$MGR" $ALL
out="$CLN_BEFORE"
expect_due "$held" "S1105 once the session is over the waiting clone is due"
expect_due "$next_a" "S1105 without a next item the clone is due"
expect_due "$pipe_rel" "S1105 the pipeline clone is due once the release PR merged into main"
for q in "$held" "$next_a" "$next_b" "$pipe_rel"; do in_removed "$q" "the second pass"; gone "$q" "the second pass"; done
out="$CLN_AFTER"
expect_result complete "S1105 the report after the second pass"
grep -q '^due ' <<<"$out" && fail "S1105 — a due line is left after the second pass: $(grep '^due ' <<<"$out" | head -n 1)"
expect_keep "$cu_bare" closed-unmerged "S1105 only the closed-unmerged clone is kept"
left="$(ls "$SCRATCH" | tr '\n' ' ')"
[ "$left" = "cu-bare orch-diff-zz1 unrec " ] || fail "S1105 — the scan directory holds '$left', expected only the closed-unmerged clone and the two unrecorded paths"
[ -z "$(ls -A "$W/wts")" ] || fail "S1105 — a worktree is left: $(ls -A "$W/wts" | tr '\n' ' ')"
leak_dir_empty "$LEAK" "S1105 after the removals"

# --- an incomplete report removes nothing; the same world complete removes it ----------------------------------------------
rr_issue 1520 open; rr_pr 170 closed yes feature/1520-x main
mkc 1520 inc "$PIPE"; inc="$p"; mks 1520 inc-scr "$PIPE"; inc_s="$p"
RR_FIND_MODE=fail rr_cleaner "$MGR" 1520
out="$CLN_BEFORE"
expect_result incomplete "S1105 a failing lock probe makes the report incomplete"
expect_keep "$inc_s" unverifiable:run "S1105 an incomplete run prints no due line, not even for a lifted scratch directory"
[ -z "$CLN_REMOVED" ] || fail "S1105 — an incomplete report removed something: $CLN_REMOVED"
there "$inc" "an incomplete report"; there "$inc_s" "an incomplete report"
rr_cleaner "$MGR" 1520
in_removed "$inc" "the same world with a working probe"; in_removed "$inc_s" "the same world with a working probe"
leak_dir_empty "$LEAK" "S1105 after the incomplete-report world"

# --- the manager's own clone and a running pipeline are untouched -------------------------------------------------------
rr_issue 1530 open; rr_pr 180 closed yes feature/1530-x main
rr_issue 1531 open; rr_pr 181 open no feature/1531-x main
mgr="$(rr_clone mgr)"; rr_record 1530 clone "$mgr" item "$PIPE"
runp="$(rr_clone runp)"; rr_record 1531 clone "$runp" item "$PIPE"
CLN_CWD="$mgr" rr_cleaner "$MGR" 1530 1531
out="$CLN_BEFORE"
expect_keep "$mgr" self "S1105 the clone the manager runs in is kept, never due"
expect_keep "$runp" not-due "S1105 a running pipeline (its PR is open) is kept"
[ -z "$CLN_REMOVED" ] || fail "S1105 — the manager removed the clone it runs in or a running pipeline: $CLN_REMOVED"
there "$mgr" "the manager's own clone"; there "$runp" "a running pipeline's clone"

# --- A108 addendum 2 (N9): a role clone goes with the pipeline clone that holds it, and holds the pipeline clone back when it has work ---
rr_issue 1540 open; rr_pr 190 closed yes feature/1540-x main
mkc 1540 rc-clean "$PIPE"; rc_clean="$p"; rcl_clean="$(rr_role_clone "$rc_clean" 1540 Developer)"
rr_issue 1541 open; rr_pr 191 closed yes feature/1541-x main
mkc 1541 rc-dirty "$PIPE"; rc_dirty="$p"; rcl_dirty="$(rr_role_clone "$rc_dirty" 1541 Developer)"; rr_role_edit "$rcl_dirty"
[ -d "$rcl_clean/.git" ] && [ -d "$rcl_dirty/.git" ] || fail "S1105 — the fixture could not make the role clones"
rr_cleaner "$MGR" 1540 1541
out="$CLN_BEFORE"
expect_due "$rc_clean" "S1105 a merged clone whose role clone is clean is due"
expect_keep "$rc_dirty" role-clone:dirty "S1105 a merged clone whose role clone holds an edit is kept for it"
expect_keep_not "$rc_dirty" active:owner-unverified "S1105 the merge lifts the owner clause; only the role clone's work keeps the clone"
in_removed "$rc_clean" "a due clone is removed whole, its role clone with it"
gone "$rc_clean" "a due clone is removed whole, its role clone with it"
gone "$rcl_clean" "the role clone of a removed clone"
not_removed "$rc_dirty" "a clone whose role clone has unsaved work"
there "$rc_dirty" "a clone whose role clone has unsaved work"
there "$rcl_dirty/f" "the role clone's own edited file"
grep -q 'edit' "$rcl_dirty/f" || fail "S1105 — the edit in the role clone is gone"
out="$CLN_AFTER"
expect_result complete "S1105 the report after the role-clone pass"
expect_keep "$rc_dirty" role-clone:dirty "S1105 the report after the pass still lists the clone kept for its role clone's edit"
rr_git_bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$rr_git_bad" ] || fail "S1105 — a role clone was read through a git write or fetch: $(printf '%s' "$rr_git_bad" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1105 role clones"

# --- review r1 finding 2: two records of one directory under two spellings give one verdict, the strictest ---------------
# $W/alias-scratch is a link to the scan directory (as /tmp is to /private/tmp): the same clone is recorded by its link spelling
# for a merged item (due) and by its own spelling for an open follow-on item (keep), and the other way round.
ln -s "$SCRATCH" "$W/alias-scratch"
canon_of() { # path -> its physical path; a directory that is gone is read through its parent, so a verdict can be judged after a removal
  local d b
  if [ -d "$1" ] && ( cd -P "$1" 2>/dev/null && pwd ); then return 0; fi
  d="$(dirname "$1")"; b="$(basename "$1")"
  ( cd -P "$d" 2>/dev/null && printf '%s/%s\n' "$(pwd)" "$b" ) || printf '%s\n' "$1"
}
due_vs_keep() { # desc -> a failure when a due line of $out names a directory that a keep line also names, under any spelling
  local l q k cq ck
  while IFS= read -r l; do
    q="${l#due }"; q="${q%% item=#*}"; cq="$(canon_of "$q")"
    while IFS= read -r k; do
      k="${k#keep }"; k="${k%% item=#*}"; ck="$(canon_of "$k")"
      [ "$cq" != "$ck" ] || fail "S1105 — $1: a due line names $q and a keep line names $k, the same directory"
    done < <(grep '^keep ' <<<"$out")
  done < <(grep '^due ' <<<"$out")
}
keep_for_dir() { # dir token desc -> a failure unless some keep line of $out names this directory, under any spelling, with that reason
  local k kp cdir; cdir="$(canon_of "$1")"
  while IFS= read -r k; do
    kp="${k#keep }"; kp="${kp%% item=#*}"
    if [ "$(canon_of "$kp")" = "$cdir" ] && rr_has_reason "$k" "$2"; then return 0; fi
  done < <(grep '^keep ' <<<"$out")
  fail "$3 — no keep line with reason $2 names $1 under any spelling"
}
AL="$W/alias-scratch"
# Each world has its own pass: a removal through one spelling leaves the other record of that directory unreadable, which
# would end the next report incomplete and hide a removal that the same bug makes in the next world.
# (a) due by the link spelling (merged item), kept by the directory's own spelling (open follow-on item)
rr_issue 1550 open; rr_pr 192 closed yes feature/1550-x main; rr_issue 1551 open; rr_pr 193 open no feature/1551-x main
pa1="$(rr_clone pa1)"; rr_record 1550 clone "$AL/pa1" item "$PIPE"; rr_record 1551 clone "$pa1" item "$PIPE"
rr_cleaner "$MGR" 1550 1551
out="$CLN_BEFORE"
expect_result complete "S1105 the report of the alias world (a)"
keep_for_dir "$pa1" not-due "S1105 (a) the open follow-on item holds the clone (recorded by its own spelling; the merged item by the link)"
due_vs_keep "(a) a record of the merged item by the link and a record of the open follow-on item"
there "$pa1" "(a) a clone that the open follow-on item holds, recorded under two spellings"
not_removed "$pa1" "(a) a clone that the open follow-on item holds"; not_removed "$AL/pa1" "(a) a clone that the open follow-on item holds"
# (b) due by the directory's own spelling, kept by the link spelling
rr_issue 1552 open; rr_pr 194 closed yes feature/1552-x main; rr_issue 1553 open; rr_pr 195 open no feature/1553-x main
pa2="$(rr_clone pa2)"; rr_record 1552 clone "$pa2" item "$PIPE"; rr_record 1553 clone "$AL/pa2" item "$PIPE"
rr_cleaner "$MGR" 1552 1553
out="$CLN_BEFORE"
expect_result complete "S1105 the report of the alias world (b)"
keep_for_dir "$pa2" not-due "S1105 (b) the open follow-on item holds the clone (recorded by the link; the merged item by its own spelling)"
due_vs_keep "(b) a record of the merged item and a record of the open follow-on item by the link"
there "$pa2" "(b) a clone that the open follow-on item holds, recorded under two spellings"
not_removed "$pa2" "(b) a clone that the open follow-on item holds"; not_removed "$AL/pa2" "(b) a clone that the open follow-on item holds"
# (c) control: both records are due, whatever the spelling; the clone is removed
rr_issue 1554 open; rr_pr 196 closed yes feature/1554-x main; rr_issue 1555 open; rr_pr 197 closed yes feature/1555-x main
pa3="$(rr_clone pa3)"; rr_record 1554 clone "$AL/pa3" item "$PIPE"; rr_record 1555 clone "$pa3" item "$PIPE"
rr_cleaner "$MGR" 1554 1555
gone "$pa3" "(c) control: two records of one directory that are both due remove it"
case " $CLN_REMOVED " in *" $pa3 "*|*" $AL/pa3 "*) ;; *) fail "S1105 — (c) control: the clone that both records call due is not in the cleaner's removed set" ;; esac

leak_dir_empty "$LEAK" "S1105"
test_done
