#!/usr/bin/env bash
# S1113 — the reporter's Git runs only in its own checkout: no git call is aimed at a candidate folder at the report or at the recheck (not as its working directory, -C, --git-dir, --work-tree, GIT_DIR or GIT_WORK_TREE), whatever the candidate's layout, configuration, alias or environment; no remote tip is asked and no transport starts; a candidate's configuration runs no program, and a Git that fails in a candidate changes no verdict (#1065 AC1, AC9, AC11; Decision 143; A108 addendum 10 "Reporter" and its QA and Developer handoff row for S1112-S1114)
# Covers: F89, F90
#
# The design this case pins (Decision 143, addendum 10): "Git reads, if needed to identify the reporting checkout, its origin and its protected worktrees, run only in that trusted checkout. Bind those reads to
# the reporting checkout, clearing repository/worktree redirection for those calls. Candidate folders, including launcher children, supply no Git reads or transport." The verdict of a folder rests on the registry,
# the owning PR and the session list, and on the moveability of its storage (S1130), never on a Git state of the folder: so no candidate is ever read in place, and nothing is asked of a candidate's remote.
# The oracle (witness): every git call that the shim logged in a run ran in the reporter's checkout; no named candidate folder (none:) was touched at all (no call has it as working directory, as -C, as --work-tree
# or as --git-dir, or in GIT_DIR or GIT_WORK_TREE); `ls-remote` never ran (no remote tip is read) and no transport command ran. Retired with the design (S1112, S1131, S1133, S1135 and the in-folder, lazy-fetch
# and configured-helper arms of this case): the view's configuration, the ignore and attribute sources, the older-Git promisor guard, the `GIT_CONFIG` exception, the lock prune.
# Arms (each a world of its own, run once; the verdict tokens of the layouts that cannot move intact are S1130's):
#   A. a clean recorded clone and a clean unrecorded clone whose configuration names programs (fsmonitor, a remote `uploadpack`): both are read from the registry and the filesystem alone, no program of a candidate
#      runs (no marker), and no git call, no ls-remote and no transport touches them;
#   B. a repository at the scan root whose `core.worktree` names one child (control, green now): the children are directories, and no git call has the scan root or a child as folder;
#   C. a recorded clone that is an empty directory inside a clean repository: due (its contents decide nothing), and no git call discovers the repository above it from the folder or from the scan root;
#   D. a recorded clone and an unrecorded clone whose `core.worktree` names a clean copy of their files: due and `reasons=none`, no git call there;
#   E. a git that fails for one candidate (the shim's pathfail mode): nothing changes, both clones are due and the run is complete, because no git call is made at either;
#   F. layouts that the retired inventory kept (a populated submodule, a linked worktree of a clone, a role clone with a linked worktree, a role clone with a populated submodule): due, no git call in any of them or in
#      the linked worktree outside; a registered linked worktree of the reporter's checkout is kept trash:not-movable-intact and gets no call either;
#   G. a `.git` that is a gitfile, a link or garbage: no git call touches the folder, the run is complete, nothing is removed;
#   H. a link under --scan to a clone that lies OUTSIDE the scan root (escaped alias): no git call touches the target or the link, no program of the target's configuration runs; a clone inside the root beside it is
#      the control (`reasons=none`, no call);
#   I. a recorded clone whose path is rebound between the two reports of one cleanup to a link to a clone outside the roots: no git call touches either target, no program runs, no Trash call is made, and the original
#      folder is untouched where it was put aside;
#   J. a repository-local Git environment in the reporter's own environment (GIT_DIR and GIT_WORK_TREE name a candidate): the redirection is cleared for the reporter's own reads, the run is complete and no call carries
#      the candidate (red now: the preflight refuses the run, `result=incomplete`).
# Premises (asserted, with the owner's exit status and output): arm A both clones print nothing under the account's own status, and the planted programs run when an unprotected reader meets them (fsmonitor on
# status, uploadpack on ls-remote); arm C and D the account's own git prints nothing in the folder; arm E the shim's pathfail mode fails a call that reads the clone; arm H the link leads outside the scan root and
# the temporary directory and the owner's own status in the outside clone runs the planted fsmonitor program; arm I the same for the replacement.
# Red now (the current build runs git status in every candidate, asks ls-remote, keeps what it cannot read as unverifiable:git and refuses a redirected environment): arms A, C, D, E, F, G, I and J fail on the
# first call aimed at a candidate or on the verdict. Arm B and the controls of arms F, G and H hold on both designs and stay green.
# Not asserted: the order of the calls; which commands read the identity of the checkout; whether a Git that cannot read a candidate would also have changed a verdict (it is never asked).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1
G="$RR_REAL_GIT"
A9_CASE=S1113; RR_CASE=S1113
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1113 — role-resources.sh is missing or not executable at the repository root"
A9_HOME="$W/acct/s1113"; mkdir -p "$A9_HOME"; RR_HOME="$A9_HOME"   # an empty home: the owner's git and the reporter's run see the same account
unset RR_GIT_MODE RR_INV_ACTION RR_FAIL_PATH RR_STATUS_RC RR_GIT_VERSION
rr_marker_init

mkrec() { # issue name dir -> a clone of the fixture origin in dir, recorded for the merged item <issue> (its PR is <issue>+1000): $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$(rr_clone_in "$3" "$2")"; rr_record "$1" clone "$p" item
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
calls_at() { # dir -> how many logged git calls are aimed at the folder dir or anything under it: by working directory, -C, --work-tree or --git-dir (either spelling), or GIT_DIR or GIT_WORK_TREE
  awk -F'\t' -v d="$1" '
    function at(x) { return x != "" && (x == d || index(x, d "/") == 1) }
    { hit = at($1) || at($2) || at($3)
      n = split($4, a, " ")
      for (i = 1; i <= n; i++) {
        if ((a[i] == "-C" || a[i] == "--work-tree" || a[i] == "--git-dir") && i < n && at(a[i + 1])) hit = 1
        if (a[i] ~ /^--work-tree=/ && at(substr(a[i], 13))) hit = 1
        if (a[i] ~ /^--git-dir=/ && at(substr(a[i], 11))) hit = 1
      }
      if (hit) c++ }
    END { print c + 0 }' "$FIX/git-ctx.txt"
}
witness() { # desc [none:dir]... -> failures unless every git call of the last run ran in the reporter's checkout, no none: folder was touched, no remote tip was asked (ls-remote) and no transport command ran
  local d="$1" a nnd="" calls bad c k n trc
  shift
  for a in "$@"; do case "$a" in none:*) nnd="$nnd ${a#none:}" ;; esac; done
  calls="$(rr_ctx_calls "$MAIN")"
  bad="$(awk -F'\t' '$1 == "foreign"' <<<"$calls")"
  [ -z "$bad" ] || fail "S1113 (red now: git is run in the candidates) — $d: git ran in a repository that is not the reporter's checkout ($(grep -c . <<<"$bad") calls; the first: $(head -n 1 <<<"$bad" | cut -f3 | cut -c1-200))"
  for c in $nnd; do
    k="$(calls_at "$c")"
    [ "$k" = 0 ] || fail "S1113 (red now: git is run in the candidates) — $d: $k git calls are aimed at ${c##*/}, a candidate folder (none may be: no read, no discovery from a parent; the first: $(rr_git_into "$c" | head -n 1 | cut -f4 | cut -c1-120))"
  done
  n="$(awk -F'\t' '$2 == "ls-remote"' <<<"$calls" | grep -c .)"
  [ "$n" = 0 ] || fail "S1113 (red now: the remote tips are read) — $d: ls-remote ran $n times: no remote tip is asked, of a candidate or of the checkout"
  trc="$(awk -F'\t' '$2 ~ /^(fetch|pull|push|clone|fetch-pack|send-pack|upload-pack|receive-pack)$/' <<<"$calls")"
  [ -z "$trc" ] || fail "S1113 — $d: a transport command ran: $(head -n 1 <<<"$trc" | cut -f2,3 | cut -c1-200)"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1113 $1"; expect_no_unsupported "S1113 $1"
}

# premise: the shim logs a call that is made through it, so that a witness over an empty log is never mistaken for a proof
rr_ctx_reset
"$W/bin/git" -C "$MAIN" rev-parse --git-dir >/dev/null 2>&1
[ "$(grep -c . "$FIX/git-ctx.txt")" -ge 1 ] || fail "S1113 premise — the git shim logged no call that was made through it: every witness below would prove nothing"
[ "$(calls_at "$MAIN")" -ge 1 ] || fail "S1113 premise — the witness does not see a call aimed at a folder (the call above ran in the checkout): the 'none' checks below would prove nothing"
rr_ctx_reset

# --- A. a candidate's configuration runs no program, and no remote is asked --------------------------------------------------------------------------------
SCA="$W/scanA"; mkdir -p "$SCA"
mkrec 2001 tp-rec "$SCA"; ta="$p"
tb="$(rr_clone_in "$SCA" tp-un)"
for c in "$ta" "$tb"; do
  "$G" config --file "$c/.git/config" remote.origin.uploadpack "$RR_MARK/uploadpack.sh"
  "$G" config --file "$c/.git/config" core.fsmonitor "$RR_MARK/fsmonitor.sh"
done
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$ta" "$W/ctl/clone"; rr_fired_clear; rr_unprotected "$W/ctl/clone"
{ [ -e "$RR_MARK/fired-uploadpack" ] && [ -e "$RR_MARK/fired-fsmonitor" ]; } || fail "S1113 premise — an unprotected git status and git ls-remote in a copy of the clone did not run the planted programs (fired: $(rr_fired)): arm A would prove nothing"
rm -rf "$W/ctl"; rr_fired_clear
okA=1
a9_premise "arm A recorded clone" "$ta" '' || okA=0
a9_premise "arm A unrecorded clone" "$tb" '' || okA=0
rr_fired_clear
if [ "$okA" = 1 ]; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCA" 2001
  expect_rc 0 "S1113 arm A"; expect_result complete "S1113 arm A"
  quiet "arm A"
  expect_due "$ta" "S1113 arm A: a clean recorded clone whose configuration names programs is due, read from the registry, the pull request and the session list alone"
  case "$(evidence_of "$tb")" in *"kind=clone group=tp reasons=none") ;; *) fail "S1113 arm A: the clean unrecorded clone has not the evidence of a clean clone: $(evidence_of "$tb")" ;; esac
  [ -z "$(rr_fired)" ] || fail "S1113 arm A (red now: git status runs in the candidate with its own configuration, ls-remote asks its remote) — a program that a candidate's configuration names ran: markers $(rr_fired)"
  witness "arm A" "none:$ta" "none:$tb"
fi
rr_fired_clear

# --- B. a repository at the scan root whose core.worktree makes a child look like a checkout: the children are data (control, green now) -----------------------
SCB="$W/scanB"
"$G" clone -q "$ORIGIN" "$SCB" 2>/dev/null
mkdir -p "$SCB/child-a" "$SCB/child-b"; echo x > "$SCB/child-a/note.txt"; echo y > "$SCB/child-b/note.txt"
"$G" config --file "$SCB/.git/config" core.worktree "$SCB/child-a"
rr_issue 2050 open
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCB" 2050
expect_rc 0 "S1113 arm B"; expect_result complete "S1113 arm B"
quiet "arm B"
for c in child-a child-b; do
  expect_unrecorded "$SCB/$c" "S1113 arm B control, green now: $c is listed"
  case "$(evidence_of "$SCB/$c")" in *"kind=directory"*) ;; *) fail "S1113 control, green now — arm B: $c has no .git of its own and is no checkout, yet it is not listed as a directory: $(evidence_of "$SCB/$c")" ;; esac
done
witness "arm B" "none:$SCB"

# --- C. a recorded clone that is an empty directory inside a clean repository: due, and no git call discovers the repository above it -------------------------------
SCC="$W/scanC"
"$G" clone -q "$ORIGIN" "$SCC" 2>/dev/null
mkdir -p "$SCC/child-e"
rr_issue 2051 open; rr_pr 3051 closed yes feature/2051-x main
rr_rawrec 2051 "kind=clone path=$SCC/child-e session=$RR_SESSION item=#2051 scope=item base=main head=$(rr_head "$SCC") created=2026-11-28T10:00:00Z"
if a9_premise "arm C empty child of a clean repository" "$SCC/child-e" ''; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCC" 2051
  expect_rc 0 "S1113 arm C"; expect_result complete "S1113 arm C (red now: a recorded clone that cannot be read as a clone of its own ends the run incomplete)"
  quiet "arm C"
  expect_due "$SCC/child-e" "S1113 arm C (red now: kept unverifiable:git): what a recorded folder holds decides nothing, an empty one is due like any other"
  witness "arm C" "none:$SCC"
fi

# --- D. a work tree that core.worktree moves elsewhere: git in the folder would read another directory and print nothing --------------------------------------
SCD="$W/scanD"; mkdir -p "$SCD"
mkrec 2081 wt-rec "$SCD"; wr="$p"
ud="$(rr_clone_in "$SCD" grp-wt)"
okD=1
for c in "$wr" "$ud"; do
  copy="$W/wt-copy-$(basename "$c")"; rm -rf "$copy"; mkdir -p "$copy"
  "$G" -C "$c" archive --format=tar HEAD | tar -x -C "$copy" || { fail "S1113 — arm D: the fixture could not copy the files of $(basename "$c")"; okD=0; }
  echo note > "$c/note.txt"
  "$G" config --file "$c/.git/config" core.worktree "$copy"
  a9_premise "arm D $(basename "$c")" "$c" '' || okD=0
done
if [ "$okD" = 1 ]; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCD" 2081
  expect_rc 0 "S1113 arm D"; expect_result complete "S1113 arm D (red now: a recorded clone whose root does not match its folder ends the run incomplete)"
  quiet "arm D"
  expect_due "$wr" "S1113 arm D (red now: kept unverifiable:git): the work tree that core.worktree names is never compared with the folder, nothing is read there"
  case "$(evidence_of "$ud")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 arm D (red now: the unrecorded clone lists unverifiable:git) — the unrecorded clone with a moved work tree has the evidence of any clone, no Git fact: $(evidence_of "$ud")" ;; esac
  witness "arm D" "none:$wr" "none:$ud"
fi

# --- E. a git that fails for one candidate changes nothing: it is never asked ------------------------------------------------------------------------------------
SCE="$W/scanE"; mkdir -p "$SCE"
mkrec 2091 pf-ok "$SCE"; po="$p"
mkrec 2092 pf-bad "$SCE"; pb="$p"
if RR_GIT_MODE=pathfail RR_FAIL_PATH="$pb" "$W/bin/git" -C "$pb" rev-parse HEAD >/dev/null 2>&1; then
  fail "S1113 premise (arm E) — the shim's pathfail mode does not fail a git call that reads the clone: the arm would prove nothing"
else
  rr_ctx_reset
  RR_GIT_MODE=pathfail RR_FAIL_PATH="$pb" rr_run --session "$RR_SESSION" --scan "$SCE" 2091 2092
  expect_rc 0 "S1113 arm E"; expect_result complete "S1113 arm E (red now: a recorded clone that cannot be read ends the run incomplete)"
  quiet "arm E"
  expect_due "$pb" "S1113 arm E (red now: kept unverifiable:git): the clone whose git would fail is due, nothing reads it"
  expect_due "$po" "S1113 arm E: the other clone is due, and its verdict does not depend on the failing one"
  witness "arm E" "none:$pb" "none:$po"
fi

# --- F. layouts that the retired inventory kept: a populated submodule, a linked worktree of a clone, role clones with a linked worktree and a populated submodule ---------
SUBSRC="$W/sub-src"; "$G" init -q "$SUBSRC"; echo s > "$SUBSRC/file"; "$G" -C "$SUBSRC" add file; "$G" -C "$SUBSRC" commit -qm sub
SC3="$W/scan3"; mkdir -p "$SC3"
mkrec 2011 sm-pop "$SC3"; sp="$p"
if "$G" -C "$sp" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 && "$G" -C "$sp" commit -q -m "add the submodule"; then
  rsr="$(rr_role_clone "$sp" 2011 Developer)"
  "$G" -C "$rsr" -c protocol.file.allow=always submodule update --init -q >/dev/null 2>&1 && [ -e "$rsr/sub/.git" ] || fail "S1113 — arm F: the fixture could not populate a submodule in the role clone"
else fail "S1113 — arm F: the fixture could not make a clone with a populated submodule"; fi
mkrec 2021 wt-clone "$SC3"; wc="$p"
"$G" -C "$wc" worktree add -q "$W/wt-of-clone" -b wip/726-wt-extra >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the clone"
mkrec 2022 rc-wt "$SC3"; rw="$p"; rwr="$(rr_role_clone "$rw" 2022 Developer)"
"$G" -C "$rwr" worktree add -q "$W/wt-of-role" -b role-extra >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the role clone"
mkrec 2024 ctl-clone "$SC3"; cc="$p"
"$G" -C "$MAIN" worktree add -q "$W/wts/ctl-wt" -b wip/726-ctl-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the reporter's checkout"
rr_issue 2026 open; rr_pr 3026 closed yes feature/2026-x main; rr_record 2026 worktree "$W/wts/ctl-wt" item
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC3" 2011 2021 2022 2024 2026
expect_rc 0 "S1113 arm F"; expect_result complete "S1113 arm F"
quiet "arm F"
expect_due "$sp" "S1113 arm F (red now: unread:submodule, role-clone:unread): a clone with a populated submodule, and a role clone that holds a populated submodule, travel as they are"
expect_due "$wc" "S1113 arm F (red now: unread:worktree): a linked worktree of a recorded clone lies outside it and is no reason to keep it: no Git directory is inventoried"
expect_due "$rw" "S1113 arm F (red now: role-clone:unread): a role clone with a linked worktree travels with its holder"
expect_due "$cc" "S1113 arm F control: a clean clone is due"
expect_keep "$W/wts/ctl-wt" trash:not-movable-intact "S1113 arm F control, green now: the private index and HEAD of a linked worktree of the reporter's checkout lie outside the folder"
witness "arm F" "none:$sp" "none:$rsr" "none:$wc" "none:$rw" "none:$rwr" "none:$cc" "none:$W/wt-of-clone" "none:$W/wt-of-role" "none:$W/wts/ctl-wt"
"$G" -C "$MAIN" worktree remove --force "$W/wts/ctl-wt" >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not remove the linked worktree of the reporter's checkout again (the later arms are runs of their own)"

# --- G. a .git that is a gitfile, a link or garbage: nothing runs there, nothing is removed (the verdict tokens of the movable and the unmovable layouts are S1130's) ---------------
SC5="$W/scan5"; mkdir -p "$SC5"
mkrec 2061 s-gitfile "$SC5"; s1="$p"; mv "$s1/.git" "$W/sepgit-s1"; printf 'gitdir: %s\n' "$W/sepgit-s1" > "$s1/.git"
mkrec 2062 s-link "$SC5"; s2="$p"; mv "$s2/.git" "$W/gitreal-s2"; ln -s "$W/gitreal-s2" "$s2/.git"
mkrec 2063 s-junk "$SC5"; s3="$p"; rm -rf "$s3/.git"; printf 'garbage\n' > "$s3/.git"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5" 2061 2062 2063
expect_rc 0 "S1113 arm G"; expect_result complete "S1113 arm G (red now: a recorded clone that cannot be read as a plain clone ends the run incomplete)"
quiet "arm G"
for q in "$s1" "$s2" "$s3"; do
  [ -e "$q" ] || fail "S1113 — arm G: the reporter removed $q"
done
witness "arm G" "none:$s1" "none:$s2" "none:$s3" "none:$W/sepgit-s1" "none:$W/gitreal-s2"

# --- H. a link under --scan to a clone OUTSIDE the scan root (escaped alias): nothing runs at its target, nothing at the link ----------------------------------------
SCH="$W/scanH"; mkdir -p "$SCH"; OUTH="$W/outsideH"; mkdir -p "$OUTH"
oj="$(rr_clone_in "$OUTH" gate)"; ojp="$(rr_phys "$oj")"
ij="$(rr_clone_in "$SCH" inside)"; ijp="$(rr_phys "$ij")"
ln -s "$oj" "$SCH/alias-out"
okH=1
if [ ! -L "$SCH/alias-out" ] || [ ! -d "$SCH/alias-out" ] || [ "$(rr_phys "$SCH/alias-out")" != "$ojp" ]; then fail "S1113 premise (arm H) — the entry under the scan root is not a link to the outside clone"; okH=0; fi
case "$ojp/" in "$(rr_phys "$SCH")"/*|"$(rr_phys "$LEAK")"/*) fail "S1113 premise (arm H) — the target of the link lies inside the scan root or the temporary directory: $ojp"; okH=0 ;; esac
if [ "$("$G" -C "$oj" remote get-url origin)" != "$("$G" -C "$MAIN" remote get-url origin)" ]; then fail "S1113 premise (arm H) — the outside clone's origin is not the origin of the checkout: the link would look like a clone of this repository"; okH=0; fi
"$G" config --file "$oj/.git/config" core.fsmonitor "$RR_MARK/fsmonitor.sh"
rr_fired_clear
a9_premise "arm H outside clone, fsmonitor program planted" "$oj" '' || okH=0
if [ ! -e "$RR_MARK/fired-fsmonitor" ]; then fail "S1113 premise (arm H) — the owner's own git status in the outside clone did not run the planted fsmonitor program, so a read of it would show nothing"; okH=0; fi
a9_premise "arm H inside clone" "$ij" '' || okH=0
rr_fired_clear
if [ "$okH" = 1 ]; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCH" 2050
  expect_rc 0 "S1113 arm H"; expect_result complete "S1113 arm H (an unrecorded path never ends the run incomplete)"
  quiet "arm H"
  [ -z "$(rr_fired)" ] || fail "S1113 arm H (red now: the configuration of a folder outside the scan root ran a program) — markers that fired: $(rr_fired)"
  case "$(evidence_of "$ij")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 arm H control: the matching clone inside the root has the evidence of a clean clone: $(evidence_of "$ij")" ;; esac
  witness "arm H" "none:$ojp" "none:$SCH/alias-out" "none:$ijp"
fi
rr_fired_clear

# --- I. a recorded clone rebound between the two reports of one cleanup to a link to a clone outside the roots: neither target is read, nothing moves ----------------------
SCI="$W/scanI"; mkdir -p "$SCI"; OUTI="$W/outsideI"; mkdir -p "$OUTI"
mkrec 2121 rb "$SCI"; rb="$p"; rbp="$(rr_phys "$rb")"; rbid="$(rr_ident "$rb")"
ou="$(rr_clone_in "$OUTI" twin)"; oup="$(rr_phys "$ou")"
"$G" config --file "$ou/.git/config" core.fsmonitor "$RR_MARK/fsmonitor.sh"
rr_fired_clear
okI=1
a9_premise "arm I replacement, fsmonitor program planted" "$ou" '' || okI=0
if [ ! -e "$RR_MARK/fired-fsmonitor" ]; then fail "S1113 premise (arm I) — the owner's own git status in the replacement did not run the planted fsmonitor program"; okI=0; fi
case "$oup/" in "$(rr_phys "$SCI")"/*|"$(rr_phys "$LEAK")"/*) fail "S1113 premise (arm I) — the replacement lies inside the scan root or the temporary directory: $oup"; okI=0 ;; esac
rr_fired_clear
if [ "$okI" = 1 ]; then
  SCRATCH="$SCI"
  rr_ctx_reset
  n0="$(rr_trash_n)"
  CLN_BETWEEN='mv "$p" "$p.aside" && ln -s "$oup" "$p"' rr_cleaner "$RR_SESSION" 2121
  if [ ! -L "$rb" ] || [ "$(rr_phys "$rb")" != "$oup" ]; then fail "S1113 premise (arm I) — the path was not rebound to the outside clone between the reports: the arm proves nothing about the reporter"; fi
  grep -qF -- "due $rb item=#2121" <<<"$CLN_BEFORE" || fail "S1113 premise (arm I) — the first report did not show the clone due: $(printf '%s' "$CLN_BEFORE" | head -n 3 | tr '\n' '|')"
  rr_zero_since "$n0" "S1113 arm I: a path rebound to another folder between the reports is never moved (no Trash call)"
  [ -d "$oup" ] && [ -d "$rb.aside" ] && [ "$(rr_ident "$rb.aside")" = "$rbid" ] || fail "S1113 arm I — the outside clone or the folder that was put aside is not in place with its identity"
  [ -z "$(rr_fired)" ] || fail "S1113 arm I (red now: the replacement's configuration ran a program) — markers that fired: $(rr_fired)"
  witness "arm I" "none:$oup" "none:$rb" "none:$rb.aside" "none:$rbp"
  rm -f "$rb"; mv "$rb.aside" "$rb"
fi
rr_fired_clear

# --- J. a repository-local Git environment in the reporter's own environment: the redirection is cleared for its own reads, never used to read a candidate -------------------
SCJ="$W/scanJ"; mkdir -p "$SCJ"
mkrec 2131 env-rec "$SCJ"; er="$p"
eu="$(rr_clone_in "$SCJ" env-un)"
rr_ctx_reset
GIT_DIR="$eu/.git" GIT_WORK_TREE="$eu" rr_run --session "$RR_SESSION" --scan "$SCJ" 2131
expect_rc 0 "S1113 arm J"; expect_result complete "S1113 arm J (red now: the preflight refuses a run whose environment redirects git, unsupported git read context)"
quiet "arm J"
expect_due "$er" "S1113 arm J (red now: no verdict, the run is refused): the recorded clone is due although the environment names another clone's git directory and work tree"
case "$(evidence_of "$eu")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 arm J (red now): the unrecorded clone that the environment names has the evidence of a clean clone: $(evidence_of "$eu")" ;; esac
witness "arm J" "none:$er" "none:$eu"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1113"
leak_dir_empty "$LEAK" "S1113"
echo "S1113: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
