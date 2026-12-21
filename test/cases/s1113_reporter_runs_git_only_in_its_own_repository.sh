#!/usr/bin/env bash
# S1113 — the reporter's git runs only in its own checkout (and the linked worktrees of it) and in the physical folder of a candidate whose layout and repository identity it validated first: a refused layout (a gitfile, a link, a `.git` that git clone does not make, a link at `.git/objects` or `.git/HEAD`, a work tree that `core.worktree` moves elsewhere) is never read and never reads due, no git process discovers a repository from a folder that holds none (the scan directory or any parent), a failed read closes instead of reading clean, and a candidate's remote starts no transport (`ls-remote` runs once, in the reporter's checkout) (#1065 AC1, AC9, AC11; A108 addendum 9 "Reporter and eligibility" point 4 and its identity paragraph; rule T's view, its program-ban arms and the marker oracles of the view era are retired)
# Covers: F89, F90
#
# The oracle (witness): every git call that the shim logged in a run ran in the reporter's checkout, a linked worktree of it or the physical folder of a candidate that the arm names; an arm names
# the candidates that must be read in place (read:), may be (ok:) and must not be touched at all (none:, no call has the folder as its working directory, as -C, as --work-tree or as --git-dir);
# `ls-remote` runs at most once a run, and in the reporter's checkout; no transport command runs anywhere. Red now: the reporter reads every candidate through a view whose git directory lies in its
# own scratch box, so a call is foreign and no call runs in the candidate's folder. Red now as well: a registered linked worktree reads `due` today (arms F and I), and under addendum 9 it is
# kept `trash:not-movable-intact` (its private index and HEAD lie in the shared repository, outside the folder) while its Git evidence is still reported (arm I: no `local-commits` for a commit
# that only a non-branch ref holds, `local-commits` beside the storage keep for a commit on a branch). Everything else below is green now and named so: the verdicts of the retained layout
# guards and of the structural holds, and the closing of what cannot be read.
# Arms (each a world of its own, run once):
#   A. a clean recorded clone and a clean unrecorded clone whose `remote.origin.uploadpack` names a program: the reporter starts no transport from a candidate (no marker), ls-remote ran once, in the checkout;
#   B. a repository at the scan root whose `core.worktree` names one child: the children are directories, not clones, and no git call has the scan root or a child as folder, -C, --work-tree or --git-dir;
#   C. a recorded clone whose path is an empty directory inside a clean repository: git started there would discover the repository above and print nothing, the premise shows it; the clone is
#      `unverifiable:git`, the run incomplete, no due line, and no git call touches the folder or the scan root (no discovery from a parent, no fabricated clean result);
#   D. a recorded clone and an unrecorded clone whose `core.worktree` names a clean copy of their files, so that git in the folder prints nothing although the folder holds an untracked file (the
#      premise shows it): the root does not match the folder, the clone is kept `unverifiable:git` (the unrecorded one lists it), never due;
#   E. a failed read: every git call that reads one clone fails; that clone is kept with an `unverifiable:` reason, the run is incomplete and prints no due line;
#   F. a populated submodule, a linked worktree of a recorded clone, a role clone with a linked worktree or a populated submodule, and the clean controls (the retained Rule L guards, green now);
#   G. a `.git` that is a gitfile, a link or garbage, a link at `.git/objects` or `.git/HEAD`: under --scan the path is a directory with `unverifiable:git`, recorded it is kept `unverifiable:git` and the
#      run is incomplete, and no git call touches it; a plain clone of its own run is the control and is read in place;
#   H. settings of the clone's own configuration that git applies in the folder: `core.filemode`, `core.symlinks` and `core.ignorecase` (S1134 pins the ignore and attribute sources);
#   I. a linked worktree counts HEAD and `refs/heads/*` of the shared repository and no other ref (P3), a clone counts every ref (rule C): unchanged.
#   J. (Review round 15, `cleanup-scan-alias-crosses-git-trust-boundary`, outside W; red now) a link under --scan to a matching-origin clone that lies OUTSIDE the scan root: Decision 135 option A
#      puts the in-folder reads inside the managed clones, the launcher's children and the operator-trusted inventory roots, and says "For an inventory path outside that trust, report its available
#      filesystem/process evidence and that Git evidence is unavailable". The link is listed with `unverifiable:git` and the process evidence (`active:lsof`), no git call touches its physical
#      target and the target's own configuration runs no program; a matching clone physically inside the root is the control and is read in place;
#   K. (Review round 15, `cleanup-role-child-skips-lazy-fetch-guard`, outside W; K1 red now) the older-Git guard against lazy fetches (Git before 2.44 has no GIT_NO_LAZY_FETCH) covers the launcher's
#      role clones as it covers the holder. The git shim answers `git version` as RR_GIT_VERSION says. K1 an ordinary holder whose role clone is promisor-configured, Git 2.43.0: the holder is kept
#      with an `unverifiable:` reason, the run is incomplete and no call in the child reads its state; K2 the ordinary child under 2.43.0 (positive control), K3 the promisor child under 2.44.0
#      (this Git suppresses lazy fetches) and K4 a promisor holder under 2.43.0 (the holder guard, which already stops every child read) are green now.
#   K5/K6. (Review round 16, `cleanup-role-child-skips-lazy-fetch-guard`, outside W; both red now; A108 addendum 9 amendment 2, "Older Git") the same two worlds as K1 and K4 under GIT_CONFIG=<a
#      file with no promisor setting>. The preflight lets GIT_CONFIG through; it redirects the one command `git config` to that file, while status, remote and every other command read the repository's
#      own configuration. The guard's question is asked with `git config`, so the separate file answers "no promisor" for a repository whose own configuration has one, and the guard clears.
#      Amendment 2: omit GIT_CONFIG for that query, so that it reads the configuration the later commands use. K5 the child is promisor-configured: the holder is kept with an `unverifiable:` reason,
#      the run is incomplete and no call in the child reads its state; K6 the holder is promisor-configured: it is kept `unverifiable:git` and neither the holder nor its child is read.
#   L. (Review round 16, `cleanup-scan-alias-crosses-git-trust-boundary`, outside W; red now) the verified folder is the folder that every in-folder call enters. A scan entry is verified once
#      (inside a root, by device and inode) and then entered by path for each read, so a path that is resolved again can lead somewhere that nobody verified. Amendment 2: "An in-folder call enters the
#      verified physical path and checks that the entered directory still has the verified identity and lies within its authorized root ... A changed scan alias cannot select a new working directory."
#      The reporter's own two resolutions of an alias (in_roots, then report_unrecorded) hold no command that a test can hook, so the shim's swapafter mode replaces the verified directory itself, right
#      after the first call that reads it, by a link to a matching clean clone OUTSIDE the roots: the next in-folder call is the one that would enter the replacement. Required: no git call reads the
#      replacement, and the evidence of the entry is not the replacement's clean answer (an `unverifiable:` reason). The stable matching clone beside it is the control: read in place, clean.
# Premises (asserted, with the owner's exit status and output): arm A both clones print nothing; arm C the empty child prints nothing; arm D the clone's own git prints nothing in both clones.
# Arm J the link leads to a directory outside the scan root and the temporary directory, both clones have the origin of the checkout and print nothing, and the owner's own status in the outside
# clone runs the planted fsmonitor program; arm K the shim answers the version of the arm, the promisor setting is where the arm says (and nowhere else), and the owner's status prints nothing;
# arms K5 and K6 also that GIT_CONFIG redirects the promisor question to the separate file (it ends with 1 there, with 0 without GIT_CONFIG) while `git remote` still reads the repository's own
# configuration; arm L the three clones print nothing and have the origin of the checkout, the replacement lies outside the scan root and the temporary directory, and after the run the shim
# reports that it replaced the folder and the entry is a link to the outside clone.
# The case arm of H (core.ignorecase) needs a volume that folds letter case: the case says in its output whether it ran.
# Not asserted: the order of the calls; the form of the identity read (which rev-parse); whether a program that a clone's configuration names for status runs (Decision 135: direct in-folder Git within the
# cleanup account's trust); the wording of notes.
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
A9_CASE=S1113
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
calls_at() { # dir -> how many logged git calls read the folder dir or anything under it: by working directory, -C, --work-tree or --git-dir (either spelling), or GIT_DIR or GIT_WORK_TREE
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
witness() { # desc min [ok:dir] [read:dir] [none:dir]... -> failures unless every git call of the last run ran in the reporter's checkout, a linked worktree of it or a candidate folder named here, each read: folder had a call of its own, no none: folder was touched, ls-remote ran at least min and at most once and in the checkout, and no transport command ran
  local d="$1" min="$2" a okd="" rdd="" nnd="" wts calls bad n nm c k trc
  shift 2
  for a in "$@"; do
    case "$a" in ok:*) okd="$okd ${a#ok:}" ;; read:*) rdd="$rdd ${a#read:}" ;; none:*) nnd="$nnd ${a#none:}" ;; esac
  done
  wts="$("$G" -C "$MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | tr '\n' ' ')"   # the linked worktrees of the reporter's checkout, as git lists them now
  # shellcheck disable=SC2086
  calls="$(rr_ctx_calls "$MAIN" $wts $okd $rdd)"
  if [ -z "$calls" ]; then fail "S1113 — $d: the git shim logged no call, so the witness cannot judge (the fixture is broken)"; return 0; fi
  bad="$(awk -F'\t' '$1 == "foreign"' <<<"$calls")"
  [ -z "$bad" ] || fail "S1113 (red now: the candidates are read through a view whose git directory lies in the reporter's scratch box) — $d: git ran in a repository that is neither the reporter's own nor a candidate's own folder ($(grep -c . <<<"$bad") calls; the first: $(head -n 1 <<<"$bad" | cut -f3 | cut -c1-200))"
  for c in $rdd; do
    k="$(rr_calls_in "$c" | grep -c .)"
    [ "$k" -ge 1 ] || fail "S1113 (red now: no git process runs in the candidate's folder) — $d: no git call ran in $(basename "$c")'s own folder, yet its verdict rests on git"
  done
  for c in $nnd; do
    k="$(calls_at "$c")"
    [ "$k" = 0 ] || fail "S1113 control, green now — $d: $k git calls read $(basename "$c") (its layout or root is refused, or it is no candidate: no git may start there or be told to read it)"
  done
  n="$(awk -F'\t' '$2 == "ls-remote"' <<<"$calls" | grep -c .)"
  nm="$(rr_calls_in "$MAIN" ls-remote | grep -c .)"
  [ "$n" -le 1 ] || fail "S1113 — $d: ls-remote ran $n times in one run, once is the rule"
  [ "$n" -ge "$min" ] || fail "S1113 — $d: ls-remote did not run, and the run judges a clone against the remote tips"
  [ "$n" = "$nm" ] || fail "S1113 — $d: ls-remote ran in a repository other than the reporter's checkout ($n calls, $nm of them in the checkout): a candidate's remote starts no transport"
  trc="$(awk -F'\t' '$2 ~ /^(fetch|pull|push|clone|fetch-pack|send-pack|upload-pack|receive-pack)$/' <<<"$calls")"
  [ -z "$trc" ] || fail "S1113 — $d: a transport command ran: $(head -n 1 <<<"$trc" | cut -f2,3 | cut -c1-200)"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1113 $1"; expect_no_unsupported "S1113 $1"
}
unverifiable_any() { # path desc -> the verdict of the path is a keep whose reasons include one that begins with unverifiable:
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *reason=*unverifiable:*) ;; *) fail "$2 — expected keep with an unverifiable: reason, got: ${line//"$W"/…}" ;; esac
}
child_reads() { # dir -> the git calls of the last run that run in dir and read what is in it: the index, the refs, the objects or the work tree (a config read and the rev-parse that names the work tree and the git directory are not such a read)
  rr_calls_in "$1" | awk -F'\t' '
    { n = split($4, a, " "); i = 1
      while (i <= n) {
        if ((a[i] == "-C" || a[i] == "-c" || a[i] == "--work-tree") && i < n) i += 2
        else if (a[i] ~ /^--git-dir=|^--work-tree=|^--no-optional-locks$|^--no-replace-objects$/) i++
        else break }
      s = a[i]
      if (s ~ /^(status|stash|ls-files|for-each-ref|cat-file|rev-list|log|diff|show|merge-base|ls-tree|branch|tag|describe|grep|blame|fsck|worktree|submodule)$/) print
      else if (s == "rev-parse" && $4 ~ /--verify/) print }'
}
promisor_exit() { # clone -> the exit status of the question the reporter asks of a holder: is any promisor setting in its configuration (0: one is, 1: none)
  "$G" -C "$1" config --get-regexp '^(extensions\.partialclone|remote\..*\.promisor)$' >/dev/null 2>&1; echo $?
}

# --- A. a candidate's remote starts no transport ---------------------------------------------------------------------------------------------------
SCA="$W/scanA"; mkdir -p "$SCA"
mkrec 2001 tp-rec "$SCA"; ta="$p"
tb="$(rr_clone_in "$SCA" tp-un)"
for c in "$ta" "$tb"; do "$G" config --file "$c/.git/config" remote.origin.uploadpack "$RR_MARK/uploadpack.sh"; done
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$ta" "$W/ctl/clone"; rr_fired_clear; rr_unprotected "$W/ctl/clone"
[ -e "$RR_MARK/fired-uploadpack" ] || fail "S1113 premise — unprotected git ls-remote in a copy of the clone did not run the planted uploadpack: arm A would prove nothing"
rm -rf "$W/ctl"; rr_fired_clear
okA=1
a9_premise "arm A recorded clone" "$ta" '' || okA=0
a9_premise "arm A unrecorded clone" "$tb" '' || okA=0
if [ "$okA" = 1 ]; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCA" 2001
  expect_rc 0 "S1113 arm A"; expect_result complete "S1113 arm A"
  quiet "arm A"
  expect_due "$ta" "S1113 arm A control, green now: a clean recorded clone whose remote names a program is due"
  case "$(evidence_of "$tb")" in *"kind=clone group=tp reasons=none") ;; *) fail "S1113 control, green now — arm A: the clean unrecorded clone has not the evidence of a clean clone: $(evidence_of "$tb")" ;; esac
  [ -z "$(rr_fired)" ] || fail "S1113 control, green now — arm A: the reporter started a transport from a candidate (the planted uploadpack program ran: markers $(rr_fired))"
  witness "arm A" 1 "read:$ta" "read:$tb"
fi
rr_fired_clear

# --- B. a repository at the scan root whose core.worktree makes a child look like a checkout: the children are data, git never starts there ---------------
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
witness "arm B" 0 "none:$SCB"

# --- C. a recorded clone that is an empty directory inside a clean repository: discovery would read the repository above and print nothing ------------------
SCC="$W/scanC"
"$G" clone -q "$ORIGIN" "$SCC" 2>/dev/null
mkdir -p "$SCC/child-e"
rr_issue 2051 open; rr_pr 3051 closed yes feature/2051-x main
rr_rawrec 2051 "kind=clone path=$SCC/child-e session=$RR_SESSION item=#2051 scope=item base=main head=$(rr_head "$SCC") created=2026-11-28T10:00:00Z"
if a9_premise "arm C empty child of a clean repository" "$SCC/child-e" ''; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCC" 2051
  expect_rc 0 "S1113 arm C"; expect_result incomplete "S1113 arm C (a recorded clone that cannot be read as a clone of its own ends the run incomplete)"
  quiet "arm C"
  expect_keep "$SCC/child-e" unverifiable:git "S1113 arm C control, green now: a folder with no .git of its own is not read, whatever repository lies above it"
  expect_no_due "S1113 arm C control, green now (no fabricated clean result)"
  witness "arm C" 0 "none:$SCC"
fi

# --- D. a work tree that core.worktree moves elsewhere: git in the folder reads another directory and prints nothing ------------------------------------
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
  expect_rc 0 "S1113 arm D"; expect_result incomplete "S1113 arm D (a recorded clone whose root does not match its folder ends the run incomplete)"
  quiet "arm D"
  expect_keep "$wr" unverifiable:git "S1113 arm D (red now: the work tree that core.worktree names is not compared with the folder; the clone is read and kept for another reason): the root of git is not the folder, so the clone is refused"
  expect_no_due "S1113 arm D (no fabricated clean result)"
  case "$(evidence_of "$ud")" in *"kind=clone"*"reasons="*"unverifiable:git"*) ;; *) fail "S1113 arm D (red now: the root is not compared with the folder) — the unrecorded clone with a moved work tree must list unverifiable:git: $(evidence_of "$ud")" ;; esac
fi

# --- E. a failed read closes: every call that reads one clone fails -------------------------------------------------------------------------------------
SCE="$W/scanE"; mkdir -p "$SCE"
mkrec 2091 pf-ok "$SCE"; po="$p"
mkrec 2092 pf-bad "$SCE"; pb="$p"
rr_ctx_reset
RR_GIT_MODE=pathfail RR_FAIL_PATH="$pb" rr_run --session "$RR_SESSION" --scan "$SCE" 2091 2092
expect_rc 0 "S1113 arm E"; expect_result incomplete "S1113 arm E (a recorded clone that cannot be read ends the run incomplete)"
unverifiable_any "$pb" "S1113 arm E control, green now: a clone whose every read fails is not read as clean"
expect_no_due "S1113 arm E control, green now: an incomplete run prints no due line, the readable clone's verdict included"
expect_no_witness "S1113 arm E"; expect_no_unsupported "S1113 arm E"

# --- F. the retained structural guards: a populated submodule, a linked worktree of a clone, a role clone with a linked worktree or a populated submodule ---
SUBSRC="$W/sub-src"; "$G" init -q "$SUBSRC"; echo s > "$SUBSRC/file"; "$G" -C "$SUBSRC" add file; "$G" -C "$SUBSRC" commit -qm sub
SC3="$W/scan3"; mkdir -p "$SC3"
mkrec 2011 sm-pop "$SC3"; sp="$p"
if "$G" -C "$sp" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 \
    && "$G" -C "$sp" commit -q -m "add the submodule" && rr_push_ref "$sp" wip/726-sm-pop; then
  "$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$SC3/sm-unpop" 2>/dev/null
  rr_issue 2012 open; rr_pr 3012 closed yes feature/2012-x main; rr_record 2012 clone "$SC3/sm-unpop" item
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC3" 2011 2012
  expect_rc 0 "S1113 arm F submodule"
  expect_result complete "S1113 arm F submodule (an unread part is a plain keep reason, not a failed probe)"
  quiet "arm F submodule"
  expect_keep "$sp" unread:submodule "S1113 arm F control, green now: a populated submodule is a part of the clone that no read covers"
  expect_due "$SC3/sm-unpop" "S1113 arm F control, green now: a submodule entry that is not populated holds nothing and gives no reason"
  witness "arm F submodule" 1 "ok:$sp" "read:$SC3/sm-unpop"
else fail "S1113 — arm F: the fixture could not make a clone with a populated submodule"; fi

SC4="$W/scan4"; mkdir -p "$SC4"
mkrec 2021 wt-clone "$SC4"; wc="$p"
"$G" -C "$wc" worktree add -q "$W/wt-of-clone" -b wip/726-wt-extra >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the clone"
mkrec 2022 rc-wt "$SC4"; rw="$p"; rwr="$(rr_role_clone "$rw" 2022 Developer)"
"$G" -C "$rwr" worktree add -q "$W/wt-of-role" -b role-extra >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the role clone"
rr_issue 2023 open; rr_pr 3023 closed yes feature/2023-x main
"$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$SC4/rc-sm" 2>/dev/null; rr_record 2023 clone "$SC4/rc-sm" item
rsr="$(rr_role_clone "$SC4/rc-sm" 2023 Developer)"
"$G" -C "$rsr" -c protocol.file.allow=always submodule update --init -q >/dev/null 2>&1 && [ -e "$rsr/sub/.git" ] || fail "S1113 — arm F: the fixture could not populate a submodule in the role clone"
mkrec 2024 ctl-clone "$SC4"; cc="$p"
mkrec 2025 ctl-rc "$SC4"; cr="$p"; rr_role_clone "$cr" 2025 Developer >/dev/null
"$G" -C "$MAIN" worktree add -q "$W/wts/ctl-wt" -b wip/726-ctl-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm F: the fixture could not add a linked worktree to the reporter's checkout"
rr_issue 2026 open; rr_pr 3026 closed yes feature/2026-x main; rr_record 2026 worktree "$W/wts/ctl-wt" item
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC4" 2021 2022 2023 2024 2025 2026
expect_rc 0 "S1113 arm F layouts"
expect_result complete "S1113 arm F layouts (an unread part is a plain keep reason)"
quiet "arm F layouts"
expect_keep "$wc" unread:worktree "S1113 arm F control, green now: a linked worktree of a recorded clone lies outside the folder: its HEAD, index and refs are not covered"
expect_keep "$rw" role-clone:unread "S1113 arm F control, green now: a linked worktree of a role clone is named on the clone that holds it"
expect_keep "$SC4/rc-sm" role-clone:unread "S1113 arm F control, green now: a populated submodule of a role clone is named on the clone that holds it"
expect_due "$cc" "S1113 arm F control, green now: a clean clone gives no reason"
expect_due "$cr" "S1113 arm F control, green now: a clean clone with a clean role clone gives no reason"
expect_keep_only "$W/wts/ctl-wt" trash:not-movable-intact "S1113 arm F (red now: a registered linked worktree reads due): a clean linked worktree of the reporter's checkout is kept trash:not-movable-intact (its private index and HEAD lie outside the folder) and its Git evidence gives no other reason"
witness "arm F layouts" 1 "ok:$wc" "ok:$rw" "ok:$SC4/rc-sm" "read:$cc" "read:$cr"

# --- G. a .git that is no real directory, and parts of .git that are links: refused, never clean, never read ----------------------------------------
SC5a="$W/scan5a"; mkdir -p "$SC5a"
"$G" clone -q --separate-git-dir "$W/sepgit-gf" "$ORIGIN" "$SC5a/gf" 2>/dev/null
"$G" clone -q "$ORIGIN" "$SC5a/lnk" 2>/dev/null; mv "$SC5a/lnk/.git" "$W/gitreal-lnk"; ln -s "$W/gitreal-lnk" "$SC5a/lnk/.git"
mkdir -p "$SC5a/junk"; printf 'not a gitfile\n' > "$SC5a/junk/.git"
rr_clone_in "$SC5a" plain-un >/dev/null
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5a" 2050
expect_rc 0 "S1113 arm G under --scan"
expect_result complete "S1113 arm G under --scan (an unrecorded path never ends the run incomplete)"
quiet "arm G under --scan"
for c in gf lnk junk; do
  expect_unrecorded "$SC5a/$c" "S1113 arm G control, green now: $c is listed"
  case "$(evidence_of "$SC5a/$c")" in *"kind=directory"*"reasons="*"unverifiable:git"*) ;; *) fail "S1113 control, green now — arm G: $c (a .git that is no real directory) must be evidence kind=directory with unverifiable:git: $(evidence_of "$SC5a/$c")" ;; esac
done
case "$(evidence_of "$SC5a/plain-un")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 control, green now — arm G: a plain unrecorded clone is evidence kind=clone with no reason: $(evidence_of "$SC5a/plain-un")" ;; esac
witness "arm G under --scan" 1 "read:$SC5a/plain-un" "none:$SC5a/gf" "none:$SC5a/lnk" "none:$SC5a/junk"
SC5b="$W/scan5b"; mkdir -p "$SC5b"
mkrec 2061 s-gitfile "$SC5b"; s1="$p"; mv "$s1/.git" "$W/sepgit-s1"; printf 'gitdir: %s\n' "$W/sepgit-s1" > "$s1/.git"
mkrec 2062 s-link "$SC5b"; s2="$p"; mv "$s2/.git" "$W/gitreal-s2"; ln -s "$W/gitreal-s2" "$s2/.git"
mkrec 2063 s-junk "$SC5b"; s3="$p"; rm -rf "$s3/.git"; printf 'garbage\n' > "$s3/.git"
mkrec 2064 s-objects "$SC5b"; s4="$p"; rr_role_link "$s4" objects
mkrec 2065 s-head "$SC5b"; s5="$p"; rr_role_link "$s5" HEAD
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5b" 2061 2062 2063 2064 2065
expect_rc 0 "S1113 arm G recorded"
expect_result incomplete "S1113 arm G recorded: a recorded clone that cannot be read as a plain clone ends the run incomplete"
for q in "$s1" "$s2" "$s3" "$s4" "$s5"; do
  expect_keep "$q" unverifiable:git "S1113 arm G control, green now: a .git or a .git/objects, .git/HEAD that is not what git clone makes is unverifiable, not clean"
  [ -e "$q" ] || fail "S1113 — arm G: the reporter removed $q"
done
witness "arm G recorded" 0 "none:$s1" "none:$s2" "none:$s3" "none:$s4" "none:$s5"
SC5c="$W/scan5c"; mkdir -p "$SC5c"
mkrec 2071 s-plain "$SC5c"; s6="$p"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5c" 2071
expect_result complete "S1113 arm G control"
expect_due "$s6" "S1113 arm G control, green now: a plain recorded clone gives no reason (a run of its own: the incomplete run above prints no due line)"
witness "arm G control" 1 "read:$s6"

# --- H. the clone's own settings that git applies in its folder: the three booleans cross, as git itself reads them -------------------------------------
SC7="$W/scan7"; mkdir -p "$SC7"
mkrec 2031 fm-off "$SC7"; fo="$p"; "$G" -C "$fo" config core.filemode false; chmod +x "$fo/f"
mkrec 2032 fm-ctl "$SC7"; fc="$p"; "$G" -C "$fc" config core.filemode true; chmod +x "$fc/f"
lc="$(rr_clone_in "$W/sy-src" mk)"; ln -s f "$lc/lnk"; "$G" -C "$lc" add lnk; "$G" -C "$lc" commit -q -m link; rr_push_ref "$lc" with-link
rr_issue 2035 open; rr_pr 3035 closed yes feature/2035-x main
"$G" clone -q -c core.symlinks=false -b with-link "$ORIGIN" "$SC7/sy-off" 2>/dev/null; rr_record 2035 clone "$SC7/sy-off" item; sy="$SC7/sy-off"
mkrec 2036 plain "$SC7"; pl="$p"
ic=""
if rr_case_folds "$W"; then
  mkrec 2037 ic-case "$SC7"; ic="$p"; "$G" -C "$ic" config core.ignorecase true; mv "$ic/f" "$ic/f.tmp"; mv "$ic/f.tmp" "$ic/F"
  echo "S1113 case arms: ran"
else echo "S1113 case arms: skipped (case-sensitive volume)"; fi
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC7" 2031 2032 2035 2036 2037
expect_rc 0 "S1113 arm H"
expect_result complete "S1113 arm H"
quiet "arm H"
expect_due "$fo" "S1113 arm H control, green now: core.filemode=false of the clone's own configuration applies, a mode-only change reads clean"
expect_keep "$fc" dirty "S1113 arm H control, green now: the same mode-only change under core.filemode=true reads dirty"
expect_due "$sy" "S1113 arm H control, green now: core.symlinks=false of the clone's own configuration applies, a symlink checked out as a file reads clean"
expect_due "$pl" "S1113 arm H control, green now: a clean clone gives no reason"
[ -z "$ic" ] || expect_due "$ic" "S1113 arm H control, green now: core.ignorecase=true applies, a tracked file renamed by letter case reads clean"
witness "arm H" 1 "read:$fo" "read:$fc" "read:$sy" "read:$pl" ${ic:+"read:$ic"}

# --- I. a linked worktree counts HEAD and refs/heads/* of the shared repository, never its tags, role refs or other refs (P3); a clone counts every ref -----
"$G" -C "$MAIN" worktree add -q "$W/wts/tag-wt" -b wip/726-tag-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm I: the fixture could not add a linked worktree to the reporter's checkout"
rr_issue 2095 open; rr_pr 3095 closed yes feature/2095-x main; rr_record 2095 worktree "$W/wts/tag-wt" item
for cls in refs/tags/only-tag refs/custom/held refs/remotes/codex-role/2095/run; do
  rr_commit "$MAIN" "held only by $cls"; held="$("$G" -C "$MAIN" rev-parse HEAD)"
  "$G" -C "$MAIN" update-ref "$cls" "$held" && "$G" -C "$MAIN" reset -q --hard origin/main \
    || fail "S1113 — arm I: the fixture could not move the commit that only $cls holds off the branch of the reporter's checkout"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" 2095
  expect_rc 0 "S1113 arm I $cls"
  expect_result complete "S1113 arm I $cls"
  quiet "arm I $cls"
  expect_keep_only "$W/wts/tag-wt" trash:not-movable-intact "S1113 arm I (red now: a registered linked worktree reads due): a commit that only $cls of the shared repository holds is no commit of a linked worktree (its counted set is HEAD and refs/heads/*), so the evidence names no local-commits and the one reason is trash:not-movable-intact"
  "$G" -C "$MAIN" update-ref -d "$cls"
done
SC9="$W/scan9"; mkdir -p "$SC9"; C9=(); k=0
for cls in refs/tags/only-tag refs/custom/held refs/remotes/codex-role/2095/run; do   # controls: the same ref in a clone keeps it (rule C counts every ref of a clone)
  k=$((k + 1)); mkrec "$((2100 + k))" "ref-clone-$k" "$SC9"; c="$p"; C9[$k]="$c"
  rr_commit "$c" "held only by $cls"; held="$("$G" -C "$c" rev-parse HEAD)"
  "$G" -C "$c" update-ref "$cls" "$held" && "$G" -C "$c" reset -q --hard origin/main \
    || fail "S1113 — arm I: the fixture could not move the commit that only $cls holds off the branch of the clone"
done
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC9" 2101 2102 2103
expect_rc 0 "S1113 arm I clones"
expect_result complete "S1113 arm I clones"
quiet "arm I clones"
expect_keep "${C9[1]}" local-commits "S1113 arm I control, green now: a commit that only a tag of the clone holds keeps the clone (rule C)"
expect_keep "${C9[2]}" local-commits "S1113 arm I control, green now: a commit that only a ref under refs/custom/ of the clone holds keeps the clone (rule C)"
expect_keep "${C9[3]}" local-commits "S1113 arm I control, green now: a commit that only a refs/remotes/codex-role/ ref of the clone holds keeps the clone (rule C)"
"$G" -C "$MAIN" worktree add -q "$W/wts/own-wt" -b wip/726-own-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm I: the fixture could not add a second linked worktree to the reporter's checkout"
rr_commit "$W/wts/own-wt" "own work"
rr_issue 2096 open; rr_pr 3096 closed yes feature/2096-x main; rr_record 2096 worktree "$W/wts/own-wt" item
rr_ctx_reset
rr_run --session "$RR_SESSION" 2095 2096
expect_rc 0 "S1113 arm I branches"
expect_result complete "S1113 arm I branches"
quiet "arm I branches"
expect_keep "$W/wts/own-wt" local-commits "S1113 arm I control, green now: a commit on the worktree's own branch is counted (HEAD)"
expect_keep "$W/wts/tag-wt" local-commits "S1113 arm I control, green now: an unpublished commit on another local branch of the shared repository is counted (refs/heads/*), so a clean worktree is kept for it while that branch exists"
expect_keep "$W/wts/own-wt" trash:not-movable-intact "S1113 arm I (red now: a registered linked worktree reads without the storage keep): the Git evidence is still reported beside the keep for its storage"
expect_keep "$W/wts/tag-wt" trash:not-movable-intact "S1113 arm I (red now: a registered linked worktree reads without the storage keep): the Git evidence is still reported beside the keep for its storage"

# --- J. a link under --scan to a matching-origin clone OUTSIDE the scan root: no in-folder read of a path outside the trust (Review round 15, cleanup-scan-alias-crosses-git-trust-boundary) ----
# Decision 135 option A: in-folder Git is for managed clones, launcher children and operator-trusted inventory roots; "For an inventory path outside that trust, report its available
# filesystem/process evidence and that Git evidence is unavailable". Red now: scan_kind follows the link, reads its origin as data and calls it a clone, and report_unrecorded runs git
# status in the physical target, where the target's own configuration runs its programs. The control is a matching clone that lies physically inside the root: read in place, green now.
SCJ="$W/scanJ"; mkdir -p "$SCJ"; OUTJ="$W/outsideJ"; mkdir -p "$OUTJ"
oj="$(rr_clone_in "$OUTJ" gate)"; ojp="$(rr_phys "$oj")"
ij="$(rr_clone_in "$SCJ" inside)"; ijp="$(rr_phys "$ij")"
ln -s "$oj" "$SCJ/alias-out"
okJ=1
if [ ! -L "$SCJ/alias-out" ] || [ ! -d "$SCJ/alias-out" ] || [ "$(rr_phys "$SCJ/alias-out")" != "$ojp" ]; then fail "S1113 premise (arm J) — the entry under the scan root is not a link to the outside clone"; okJ=0; fi
case "$ojp/" in "$(rr_phys "$SCJ")"/*|"$(rr_phys "$LEAK")"/*) fail "S1113 premise (arm J) — the target of the link lies inside the scan root or the temporary directory: $ojp"; okJ=0 ;; esac
if [ "$("$G" -C "$oj" remote get-url origin)" != "$("$G" -C "$MAIN" remote get-url origin)" ]; then fail "S1113 premise (arm J) — the outside clone's origin is not the origin of the checkout: the link would not be a clone of this repository"; okJ=0; fi
a9_premise "arm J outside clone" "$oj" '' || okJ=0
a9_premise "arm J inside clone" "$ij" '' || okJ=0
"$G" config --file "$oj/.git/config" core.fsmonitor "$RR_MARK/fsmonitor.sh"
rr_fired_clear
a9_premise "arm J outside clone, fsmonitor program planted" "$oj" '' || okJ=0
if [ ! -e "$RR_MARK/fired-fsmonitor" ]; then fail "S1113 premise (arm J) — the owner's own git status in the outside clone did not run the planted fsmonitor program, so a read of it would show nothing"; okJ=0; fi
rr_fired_clear
if [ "$okJ" = 1 ]; then
  rr_ctx_reset
  RR_LSOF_MODE=hit RR_LSOF_HIT="$ojp" rr_run --session "$RR_SESSION" --scan "$SCJ" 2050
  expect_rc 0 "S1113 arm J"; expect_result complete "S1113 arm J (an unrecorded path never ends the run incomplete)"
  quiet "arm J"
  expect_unrecorded "$SCJ/alias-out" "S1113 arm J control, green now: the link is an entry of the scan root and is listed"
  evj="$(evidence_of "$SCJ/alias-out")"
  case "$evj" in *"reasons="*unverifiable:git*) ;; *) fail "S1113 arm J (red now: the link is read as a clone and its physical target is read in place) — the Git evidence of a path outside the trusted root must be unavailable (unverifiable:git): ${evj//"$W"/…}" ;; esac
  case "$evj" in *"reasons="*active:lsof*) ;; *) fail "S1113 arm J — the process evidence stays available beside the unavailable Git evidence (active:lsof: a process stands in the target): ${evj//"$W"/…}" ;; esac
  [ "$(calls_at "$ojp")" = 0 ] || fail "S1113 arm J (red now: git runs in the physical target of the link) — $(calls_at "$ojp") git calls read ${ojp//"$W"/…}, a folder outside the scan root: the first is $(rr_calls_in "$ojp" | head -n 1 | cut -f4 | cut -c1-120)"
  [ "$(calls_at "$SCJ/alias-out")" = 0 ] || fail "S1113 arm J — a git call names the link itself ($(calls_at "$SCJ/alias-out") calls)"
  [ -z "$(rr_fired)" ] || fail "S1113 arm J (red now: the configuration of a folder outside the trusted root ran a program) — markers that fired: $(rr_fired)"
  case "$(evidence_of "$ij")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 arm J control, green now — the matching clone inside the root is read in place and reads clean: $(evidence_of "$ij")" ;; esac
  [ "$(rr_calls_in "$ijp" | grep -c .)" -ge 1 ] || fail "S1113 arm J control, green now — no git call ran in the clone inside the root: its evidence rests on git"
fi
rr_fired_clear

# --- K. the older-Git guard against lazy fetches covers the launcher's role clones (Review round 15, cleanup-role-child-skips-lazy-fetch-guard) -------------------------------------
# A Git before 2.44 has no GIT_NO_LAZY_FETCH, so the reporter reads a holder only when no promisor setting stands in its configuration (git_evidence). The holder's role clones (the launcher's
# clones inside its git directory) are read in place as well: status, stash, index, refs and objects, and a promisor-configured child could fetch on any of them. The shim answers `git version`
# as RR_GIT_VERSION says, so each arm names the Git it meets on any machine. K1 is red now; K2-K4 are controls and green now.
KN=2149
k_arm() { # name git-version holder-promisor(yes|no) child-promisor(yes|no) -> $kh (the holder, recorded for a merged item), $kcp (the physical folder of its role clone), $KN; the premises are asserted, returns 1 when one is broken
  local name="$1" ver="$2" hp="$3" cp="$4" gv want ok=1
  KN=$((KN + 1)); SCK="$W/scanK-$name"; mkdir -p "$SCK"
  mkrec "$KN" "k-$name" "$SCK"; kh="$p"
  kc="$(rr_role_clone "$kh" "$KN" Developer)" || { fail "S1113 — arm K $name: the fixture could not make the role clone"; return 1; }
  kcp="$(rr_phys "$kc")"
  [ "$cp" != yes ] || "$G" -C "$kc" config remote.origin.promisor true
  [ "$hp" != yes ] || "$G" -C "$kh" config remote.origin.promisor true
  gv="$(RR_GIT_VERSION="$ver" "$W/bin/git" version)"
  if [ "$gv" != "git version $ver" ]; then fail "S1113 premise (arm K $name) — the git shim does not answer 'git version $ver': '$gv'"; ok=0; fi
  want=1; [ "$hp" != yes ] || want=0
  if [ "$(promisor_exit "$kh")" != "$want" ]; then fail "S1113 premise (arm K $name) — the promisor question about the holder ends with $(promisor_exit "$kh"), expected $want (holder promisor: $hp)"; ok=0; fi
  want=1; [ "$cp" != yes ] || want=0
  if [ "$(promisor_exit "$kc")" != "$want" ]; then fail "S1113 premise (arm K $name) — the promisor question about the role clone ends with $(promisor_exit "$kc"), expected $want (child promisor: $cp)"; ok=0; fi
  case "$kcp" in "$(rr_phys "$kh")/.git/sdg-runs/"*/clone) ;; *) fail "S1113 premise (arm K $name) — the role clone is not at the launcher's position inside the holder's git directory: $kcp"; ok=0 ;; esac
  a9_premise "arm K $name holder" "$kh" '' || ok=0
  a9_premise "arm K $name role clone" "$kc" '' || ok=0
  [ "$ok" = 1 ]
}
if k_arm K1 2.43.0 no yes; then
  rr_ctx_reset
  RR_GIT_VERSION=2.43.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K1"
  quiet "arm K1"
  expect_result incomplete "S1113 arm K1 (red now: the child's promisor setting is never asked, so the holder reads due): a promisor-configured launcher child under a Git that cannot suppress lazy fetches makes the run incomplete"
  unverifiable_any "$kh" "S1113 arm K1 (red now: the holder reads due): the holder of a promisor-configured launcher child is kept with an unverifiable: reason"
  [ -z "$(child_reads "$kcp")" ] || fail "S1113 arm K1 (red now: the child is read before its promisor setting is looked at) — $(child_reads "$kcp" | grep -c .) git calls read the child's state, the first: $(child_reads "$kcp" | head -n 1 | cut -f4 | cut -c1-100)"
fi
if k_arm K2 2.43.0 no no; then
  rr_ctx_reset
  RR_GIT_VERSION=2.43.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K2"; expect_result complete "S1113 arm K2"
  quiet "arm K2"
  expect_due "$kh" "S1113 arm K2 control, green now: an ordinary launcher child gives no reason under a Git that cannot suppress lazy fetches"
  [ "$(rr_calls_in "$kcp" status | grep -c .)" -ge 1 ] || fail "S1113 arm K2 control, green now — no git status ran in the ordinary child: the holder's verdict must rest on reading it"
fi
if k_arm K3 2.44.0 no yes; then
  rr_ctx_reset
  RR_GIT_VERSION=2.44.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K3"; expect_result complete "S1113 arm K3"
  quiet "arm K3"
  expect_due "$kh" "S1113 arm K3 control, green now: a Git that suppresses lazy fetches (2.44) reads a promisor-configured child as before"
  [ "$(rr_calls_in "$kcp" status | grep -c .)" -ge 1 ] || fail "S1113 arm K3 control, green now — no git status ran in the promisor child under Git 2.44.0: the guard is for an older Git only"
fi
if k_arm K4 2.43.0 yes no; then
  rr_ctx_reset
  RR_GIT_VERSION=2.43.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K4"; expect_result incomplete "S1113 arm K4 (a recorded clone that cannot be read ends the run incomplete)"
  quiet "arm K4"
  expect_keep "$kh" unverifiable:git "S1113 arm K4 control, green now: a promisor-configured holder under a Git that cannot suppress lazy fetches is not read"
  [ -z "$(child_reads "$kcp")" ] || fail "S1113 arm K4 control, green now — the holder is refused, yet its role clone was read: $(child_reads "$kcp" | head -n 1 | cut -f4 | cut -c1-100)"
fi

# --- K5/K6. GIT_CONFIG redirects `git config` alone: the guard asks the configuration that the later reads use (Review round 16, cleanup-role-child-skips-lazy-fetch-guard) ------------
# The preflight lets GIT_CONFIG through (it is one of the variables that the reporter accepts). Git applies it to the command `git config` only: that command reads the one file, and every other command
# reads the repository's own configuration. The older-Git guard (lazy_safe) asks `git config --get-regexp` whether a promisor setting stands in the folder, so a file with no such setting answers "none" for a
# folder whose own configuration has one, and the reads that follow (status, refs, objects) are then free to fetch lazily. K5 and K6 are K1 and K4 under that variable; both are red now.
GCF="$W/gitconfig-without-promisor"; : > "$GCF"
gc_premise() { # clone arm -> 0 when GIT_CONFIG redirects the promisor question about the clone to the empty file (exit 1 there, exit 0 without it) and `git remote` still reads the clone's own configuration
  local c="$1" arm="$2" with without url want ok=1
  with="$(GIT_CONFIG="$GCF" "$G" -C "$c" config --get-regexp '^(extensions\.partialclone|remote\..*\.promisor)$' >/dev/null 2>&1; echo $?)"
  without="$(promisor_exit "$c")"
  url="$(GIT_CONFIG="$GCF" "$G" -C "$c" remote get-url origin 2>/dev/null)"; want="$("$G" -C "$c" remote get-url origin 2>/dev/null)"
  echo "S1113 premise ($arm): the promisor question about $(basename "$c") ends with $without without GIT_CONFIG and with $with under GIT_CONFIG=<empty file>; git remote get-url origin under it prints '${url//"$W"/…}'"
  if [ "$without" != 0 ]; then fail "S1113 premise ($arm) — the promisor question about the clone ends with $without without GIT_CONFIG, expected 0: the promisor setting is not in the clone's own configuration"; ok=0; fi
  if [ -z "$want" ] || [ "$url" != "$want" ]; then fail "S1113 premise ($arm) — under GIT_CONFIG=<empty file> git remote get-url origin does not print what the clone's own configuration says ('${url//"$W"/…}', expected '${want//"$W"/…}')"; ok=0; fi
  if [ "$ok" = 1 ] && [ "$with" != 1 ]; then echo "S1113 arm $arm: skipped (this git does not send \`git config\` to the file that GIT_CONFIG names: it ends with $with there, so no file can hide a promisor setting from the guard)"; return 1; fi
  [ "$ok" = 1 ]
}
if k_arm K5 2.43.0 no yes && gc_premise "$kc" "K5 role clone"; then
  rr_ctx_reset
  GIT_CONFIG="$GCF" RR_GIT_VERSION=2.43.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K5"
  quiet "arm K5"
  expect_result incomplete "S1113 arm K5 (red now: the guard's question is answered by the GIT_CONFIG file, so the child's own promisor setting is never seen and the holder reads due): a promisor-configured launcher child, with a GIT_CONFIG file that omits the setting, under a Git that cannot suppress lazy fetches, makes the run incomplete"
  unverifiable_any "$kh" "S1113 arm K5 (red now: the holder reads due): the holder of a promisor-configured launcher child is kept with an unverifiable: reason although GIT_CONFIG names a file with no promisor setting"
  [ -z "$(child_reads "$kcp")" ] || fail "S1113 arm K5 (red now: the child is read although its own configuration has a promisor setting) — $(child_reads "$kcp" | grep -c .) git calls read the child's state under GIT_CONFIG, the first: $(child_reads "$kcp" | head -n 1 | cut -f4 | cut -c1-100)"
fi
if k_arm K6 2.43.0 yes no && gc_premise "$kh" "K6 holder"; then
  rr_ctx_reset
  GIT_CONFIG="$GCF" RR_GIT_VERSION=2.43.0 rr_run --session "$RR_SESSION" --scan "$SCK" "$KN"
  expect_rc 0 "S1113 arm K6"
  quiet "arm K6"
  expect_result incomplete "S1113 arm K6 (red now: the holder's promisor setting is hidden from the guard by GIT_CONFIG): a promisor-configured holder, with a GIT_CONFIG file that omits the setting, under a Git that cannot suppress lazy fetches, makes the run incomplete"
  expect_keep "$kh" unverifiable:git "S1113 arm K6 (red now: the holder reads due): a promisor-configured holder is not read although GIT_CONFIG names a file with no promisor setting"
  khp="$(rr_phys "$kh")"
  [ -z "$(child_reads "$khp")" ] || fail "S1113 arm K6 (red now: the holder is read although its own configuration has a promisor setting) — $(child_reads "$khp" | grep -c .) git calls read the holder's state under GIT_CONFIG, the first: $(child_reads "$khp" | head -n 1 | cut -f4 | cut -c1-100)"
  [ -z "$(child_reads "$kcp")" ] || fail "S1113 arm K6 (red now: the refused holder's role clone is read) — $(child_reads "$kcp" | grep -c .) git calls read the child's state, the first: $(child_reads "$kcp" | head -n 1 | cut -f4 | cut -c1-100)"
fi

# --- L. the verified folder is the folder that every in-folder call enters (Review round 16, cleanup-scan-alias-crosses-git-trust-boundary; amendment 2 "Directory identity and evidence") ----------
# in_roots proves that a scan entry lies inside a root, by device and inode; the evidence is then read by calls that enter the entry's physical path one after another (gx: cd -P, then git). Amendment 2:
# an in-folder call checks, once it has entered the directory, that it still has the verified identity and lies within its authorized root; "a changed scan alias cannot select a new working directory".
# The two resolutions of the alias (in_roots, report_unrecorded) run no command between them, so no test can change the alias exactly there. The shim's swapafter mode replaces the verified directory
# right after the first call that reads it, by a link to a matching clean clone outside the roots: the next call is the one that would enter the replacement. Red now: every later call enters it.
SCL="$W/scanL"; mkdir -p "$SCL"; OUTL="$W/outsideL"; mkdir -p "$OUTL"; ASL="$W/asideL"; mkdir -p "$ASL"
lsw="$(rr_clone_in "$SCL" swapped)"; lswp="$(rr_phys "$lsw")"
lst="$(rr_clone_in "$SCL" stable)"; lstp="$(rr_phys "$lst")"
lou="$(rr_clone_in "$OUTL" twin)"; loup="$(rr_phys "$lou")"
SWM="$W/swap-mark-L"; rm -f "$SWM"
okL=1
case "$loup/" in "$(rr_phys "$SCL")"/*|"$(rr_phys "$LEAK")"/*) fail "S1113 premise (arm L) — the replacement clone lies inside the scan root or the temporary directory: $loup"; okL=0 ;; esac
for c in "$lsw" "$lst" "$lou"; do
  if [ "$("$G" -C "$c" remote get-url origin)" != "$("$G" -C "$MAIN" remote get-url origin)" ]; then fail "S1113 premise (arm L) — the origin of $(basename "$c") is not the origin of the checkout: it would not be a clone of this repository"; okL=0; fi
  a9_premise "arm L $(basename "$c")" "$c" '' || okL=0
done
if [ "$okL" = 1 ]; then
  rr_ctx_reset
  RR_GIT_MODE=swapafter RR_SWAP_DIR="$lswp" RR_SWAP_ASIDE="$ASL/swapped" RR_SWAP_TO="$loup" RR_SWAP_MARK="$SWM" rr_run --session "$RR_SESSION" --scan "$SCL" 2050
  expect_rc 0 "S1113 arm L"; expect_result complete "S1113 arm L (an unrecorded path never ends the run incomplete)"
  quiet "arm L"
  if [ "$(cat "$SWM" 2>/dev/null)" != swapped ] || [ ! -L "$lswp" ] || [ "$(rr_phys "$lswp")" != "$loup" ]; then
    fail "S1113 premise (arm L) — the shim did not replace the verified folder by a link to the outside clone (mark: '$(cat "$SWM" 2>/dev/null)'): the arm proves nothing about the reporter"
  else
    echo "S1113 premise (arm L): after its first call in ${lswp//"$W"/…} the shim moved the folder aside and put a link to ${loup//"$W"/…} in its place"
    expect_unrecorded "$SCL/swapped" "S1113 arm L control, green now: the entry is listed"
    [ "$(calls_at "$loup")" = 0 ] || fail "S1113 arm L (red now: every in-folder call enters the verified path again, and the path now leads to a clone outside the roots) — $(calls_at "$loup") git calls read ${loup//"$W"/…}, the first: $(rr_calls_in "$loup" | head -n 1 | cut -f4 | cut -c1-120)"
    evl="$(evidence_of "$SCL/swapped")"
    case "$evl" in *"reasons="*unverifiable:*) ;; *) fail "S1113 arm L (red now: the replacement's clean answer stands as the evidence of the verified folder) — once the folder is no longer the verified one, its Git evidence is unavailable (an unverifiable: reason): ${evl//"$W"/…}" ;; esac
    expect_unrecorded "$SCL/stable" "S1113 arm L control, green now: the stable clone is listed"
    case "$(evidence_of "$SCL/stable")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 arm L control, green now — the stable matching clone inside the root is read in place and reads clean: $(evidence_of "$SCL/stable")" ;; esac
    [ "$(rr_calls_in "$lstp" | grep -c .)" -ge 1 ] || fail "S1113 arm L control, green now — no git call ran in the stable clone inside the root: its evidence rests on git"
  fi
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1113"
leak_dir_empty "$LEAK" "S1113"
echo "S1113: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
