#!/usr/bin/env bash
# S1113 — the reporter runs git only in its own repository and reads every other repository through a view that runs none of its configuration (#1065 AC1, AC9, AC11; A108 addendum 3 rule T, P2, P10 items 1-8)
# Covers: F89, F90
#
# Rule T: git runs with a repository's own configuration only in the checkout the reporter was started in and its linked
# worktrees. A recorded clone, a directory under --scan and a role clone are untrusted input: no git process has one as its
# working directory, as -C or as a place to discover a repository from, and git reads nothing of one as configuration.
# Each arm below is a world of its own (its own scan directory and issues), run once, and reads:
#   1. every setting that names a program (core.fsmonitor, core.hooksPath, core.pager, diff.external, core.sshCommand,
#      remote.origin.uploadpack, a clean filter that an untracked .gitattributes selects) planted in an unrecorded clone and in a
#      recorded clone: no marker file is written, and every report line equals that of an unplanted twin (path and item number
#      aside); a control runs unprotected git on a copy and must fire the markers, so that the empty result proves something;
#   2. a clone at the scan root whose core.worktree names one child: the children are directories, not clones, and no marker is
#      written;
#   3. a populated submodule whose own configuration is planted: no marker, `unread:submodule`, the run complete; the same entry
#      unpopulated gives no reason;
#   4. a linked worktree of a recorded clone gives `unread:worktree`; a role clone with a linked worktree, or with a populated
#      submodule, gives `role-clone:unread`; a clean clone, a clean role clone and a clean linked worktree of the reporter's own
#      checkout give no reason (the controls of arm 8);
#   5. a `.git` that is a gitfile, a link or garbage, and a link at .git/objects or .git/HEAD: under --scan the path is a
#      directory with `unverifiable:git`; recorded it is `unverifiable:git` and the run is incomplete; a plain clone of its own run
#      is the control;
#   6. the shim's log of every git call (working directory, GIT_DIR, argv): each call names the reporter's checkout or one of its
#      worktrees, or a --git-dir under the reporter's box; ls-remote runs at most once a run, in the reporter's checkout; and no
#      file under a clone that was read changed, the index included (bytes and modification time);
#   7. a value is read as data: core.filemode, core.symlinks and core.ignorecase of a clone's own configuration cross to the view
#      (a mode-only change under core.filemode=false reads clean; a symlink checked out as a file under core.symlinks=false reads
#      clean; a tracked file renamed by letter case reads clean under core.ignorecase=true, only where the volume folds case); an
#      include.path in the clone's configuration, core.excludesFile and the other keys do not.
#   9. a linked worktree record counts HEAD and refs/heads/* of the shared repository and no other ref (P3; Review round 3): a commit that only a
#      tag, a ref under refs/custom/ or a refs/remotes/codex-role/ ref of the reporter's checkout holds leaves a clean linked worktree `due`
#      and keeps a clone (rule C counts every ref of a clone); an unpublished commit on any local branch of the repository keeps the worktree.
# The case arm of item 7 (core.ignorecase) needs a volume that folds letter case: the case says in its output whether it ran.
# Not asserted: the order of reasons beyond the tokens, the number or the order of the reporter's git calls, the wording of notes.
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
[ -x "$RR_SCRIPT" ] || fail "S1113 — role-resources.sh is missing or not executable at the repository root"
rr_marker_init

mkrec() { # issue name dir -> a clone of the fixture origin in dir, recorded for the merged item <issue> (its PR is <issue>+1000): $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$(rr_clone_in "$3" "$2")"; rr_record "$1" clone "$p" item
}
work() { # clone -> an untracked file, a commit that nothing else holds and a stash: dirty, local-commits, stash
  rr_commit "$1" work; rr_role_stash "$1"; rr_role_untracked "$1" note.txt
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
anon() { sed -e "s#$1#<P>#g" -e 's/item=#[0-9]*/item=#N/'; }   # a line without the clone's path and its item number
snap() { # clone... -> the files (bytes) and the index (bytes, size, modification time) of each clone, as text
  local c; for c in "$@"; do printf '== %s\n%s\n%s\n' "$c" "$(rr_tree_sum "$c")" "$(rr_index_sig "$c")"; done
}
witness() { # desc min -> failures unless every git call of the last run read the reporter's own repository (its checkout, or a linked worktree of it) or a view in its box; ls-remote at most once, at least min times
  local d="$1" min="$2" calls bad n far wts
  wts="$("$G" -C "$MAIN" worktree list --porcelain | sed -n 's/^worktree //p' | tr '\n' ' ')"   # the linked worktrees of the reporter's checkout, as git lists them now
  # shellcheck disable=SC2086
  calls="$(rr_ctx_calls "$MAIN" "$LEAK" $wts)"
  if [ -z "$calls" ]; then fail "S1113 — $d: the git shim logged no call, so the witness cannot judge (the fixture is broken)"; return 0; fi
  bad="$(awk -F'\t' '$1 == "foreign"' <<<"$calls")"
  [ -z "$bad" ] || fail "S1113 — $d: git read a repository other than the reporter's own or a view in its box ($(grep -c . <<<"$bad") calls; the first: $(head -n 1 <<<"$bad" | cut -f3 | cut -c1-220))"
  n="$(awk -F'\t' '$2 == "ls-remote"' <<<"$calls" | grep -c .)"
  [ "$n" -le 1 ] || fail "S1113 — $d: ls-remote ran $n times in one run, once is the rule"
  [ "$n" -ge "$min" ] || fail "S1113 — $d: ls-remote did not run, and the run judges a clone against the remote tips"
  far="$(awk -F'\t' '$2 == "ls-remote" && $1 != "own"' <<<"$calls")"
  [ -z "$far" ] || fail "S1113 — $d: ls-remote ran in a repository other than the reporter's checkout: $(head -n 1 <<<"$far" | cut -f3 | cut -c1-220)"
}
no_marker() { # desc -> a failure when a planted program ran
  local fired; fired="$(rr_fired)"
  [ -z "$fired" ] || fail "S1113 — $1: the reporter ran configuration of a repository it read (a marker was written: $fired)"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1113 $1"; expect_no_unsupported "S1113 $1"
}

# --- 1. planted configuration is never run, in an unrecorded clone and in a recorded one; each line equals its unplanted twin's -----
SC1="$W/scan1"; mkdir -p "$SC1"
mkrec 2001 rec-planted "$SC1"; rp="$p"
mkrec 2002 rec-twin "$SC1"; rt="$p"
up="$(rr_clone_in "$SC1" grp-planted)"; ut="$(rr_clone_in "$SC1" grp-twin)"
for c in "$rp" "$rt" "$up" "$ut"; do work "$c"; rr_attr_files "$c"; done
rr_plant_config "$rp/.git/config"; rr_plant_config "$up/.git/config"   # last: nothing of the fixture runs git in them afterwards
rr_fired_clear
before="$(snap "$rp" "$rt" "$up" "$ut")"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC1" 2001 2002
expect_rc 0 "S1113 arm 1"
expect_result complete "S1113 arm 1"
quiet "arm 1"
for r in dirty local-commits stash; do expect_keep "$rt" "$r" "S1113 arm 1 the unplanted recorded twin reads $r (the comparison below is not vacuous)"; done
case "$(evidence_of "$ut")" in
  *"kind=clone group=grp reasons=dirty,local-commits,stash") ;;
  *) fail "S1113 — arm 1: the unplanted unrecorded twin has not the evidence dirty,local-commits,stash as a clone: $(evidence_of "$ut")" ;;
esac
[ "$(rr_verdict "$rp" | anon "$rp")" = "$(rr_verdict "$rt" | anon "$rt")" ] \
  || fail "S1113 — arm 1: the recorded clone with planted configuration reads differently from its twin: '$(rr_verdict "$rp" | anon "$rp")' against '$(rr_verdict "$rt" | anon "$rt")'"
[ "$(rr_verdict "$up" | anon "$up")" = "$(rr_verdict "$ut" | anon "$ut")" ] \
  || fail "S1113 — arm 1: the unrecorded clone with planted configuration is listed differently from its twin: '$(rr_verdict "$up" | anon "$up")' against '$(rr_verdict "$ut" | anon "$ut")'"
[ "$(evidence_of "$up" | anon "$up")" = "$(evidence_of "$ut" | anon "$ut")" ] \
  || fail "S1113 — arm 1: the unrecorded clone with planted configuration has other evidence than its twin: '$(evidence_of "$up" | anon "$up")' against '$(evidence_of "$ut" | anon "$ut")'"
no_marker "arm 1 planted configuration"
[ "$(snap "$rp" "$rt" "$up" "$ut")" = "$before" ] || fail "S1113 — arm 1: the reporter changed a file under a clone that it read (the index included)"
witness "arm 1" 1
# control: unprotected git on a copy of a planted clone does run what the reporter must not
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$rp" "$W/ctl/clone"; rr_unprotected "$W/ctl/clone"
for m in fsmonitor filter uploadpack; do
  [ -e "$RR_MARK/fired-$m" ] || fail "S1113 control — unprotected git did not run the planted $m: an empty marker directory above would prove nothing about it"
done
rm -rf "$W/ctl"; rr_fired_clear

# --- 2. a repository at the scan root is never read for its children: its core.worktree makes one of them look like a checkout ------
SC2="$W/scan2"
"$G" clone -q "$ORIGIN" "$SC2" 2>/dev/null
mkdir -p "$SC2/child-a" "$SC2/child-b"; echo x > "$SC2/child-a/note.txt"; echo y > "$SC2/child-b/note.txt"
"$G" config --file "$SC2/.git/config" core.worktree "$SC2/child-a"
rr_plant_config "$SC2/.git/config"
rr_fired_clear; rr_ctx_reset
rr_issue 2050 open
rr_run --session "$RR_SESSION" --scan "$SC2" 2050
expect_rc 0 "S1113 arm 2"
expect_result complete "S1113 arm 2"
quiet "arm 2"
for c in child-a child-b; do
  expect_unrecorded "$SC2/$c" "S1113 arm 2 $c is listed"
  case "$(evidence_of "$SC2/$c")" in *"kind=directory"*) ;; *) fail "S1113 — arm 2: $c has no .git of its own and is no checkout, yet it is not listed as a directory: $(evidence_of "$SC2/$c")" ;; esac
done
no_marker "arm 2 a repository at the scan root"
witness "arm 2" 0
# control: unprotected git in child-a (the work tree that core.worktree names) does run the planted fsmonitor
( cd "$SC2/child-a" && "$G" status --porcelain >/dev/null 2>&1 )
[ -e "$RR_MARK/fired-fsmonitor" ] || fail "S1113 control — unprotected git in the child that core.worktree names did not run the planted fsmonitor: arm 2 would prove nothing"
rr_fired_clear
# the same scan root without core.worktree: its children are directories before and after; git never looks upward from them
SC2b="$W/scan2b"
"$G" clone -q "$ORIGIN" "$SC2b" 2>/dev/null
mkdir -p "$SC2b/child-c"; echo z > "$SC2b/child-c/note.txt"
rr_plant_config "$SC2b/.git/config"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC2b" 2050
expect_rc 0 "S1113 arm 2 without core.worktree"
expect_result complete "S1113 arm 2 without core.worktree"
quiet "arm 2 without core.worktree"
case "$(evidence_of "$SC2b/child-c")" in *"kind=directory"*) ;; *) fail "S1113 — arm 2: a plain child of a scan root that is a repository must be a directory: $(evidence_of "$SC2b/child-c")" ;; esac
no_marker "arm 2 without core.worktree"
witness "arm 2 without core.worktree" 0

# --- 3. a populated submodule is named, never run; an unpopulated entry holds nothing ---------------------------------------------
SUBSRC="$W/sub-src"; "$G" init -q "$SUBSRC"; echo s > "$SUBSRC/file"; "$G" -C "$SUBSRC" add file; "$G" -C "$SUBSRC" commit -qm sub
SC3="$W/scan3"; mkdir -p "$SC3"
mkrec 2011 sm-pop "$SC3"; sp="$p"
if "$G" -C "$sp" -c protocol.file.allow=always submodule add -q "$SUBSRC" sub >/dev/null 2>&1 \
    && "$G" -C "$sp" commit -q -m "add the submodule" && rr_push_ref "$sp" wip/726-sm-pop; then
  "$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$SC3/sm-unpop" 2>/dev/null
  rr_issue 2012 open; rr_pr 3012 closed yes feature/2012-x main; rr_record 2012 clone "$SC3/sm-unpop" item
  rr_plant_config "$sp/.git/modules/sub/config"   # the submodule's own configuration, not the superproject's
  rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$sp" "$W/ctl/clone"; rr_fired_clear; rr_unprotected "$W/ctl/clone"
  sub_premise=0; [ -e "$RR_MARK/fired-fsmonitor" ] && sub_premise=1
  rm -rf "$W/ctl"; rr_fired_clear
  [ "$sub_premise" = 1 ] || echo "S1113 arm 3: premise unverified, git status did not run the submodule's configuration on this git; the no-marker check is skipped"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SC3" 2011 2012
  expect_rc 0 "S1113 arm 3"
  expect_result complete "S1113 arm 3 an unread part is a plain keep reason, not a failed probe"
  quiet "arm 3"
  expect_keep "$sp" unread:submodule "S1113 arm 3 a populated submodule is a part of the clone that no read covers"
  expect_due "$SC3/sm-unpop" "S1113 arm 3 control: a submodule entry that is not populated holds nothing and gives no reason"
  [ "$sub_premise" = 0 ] || no_marker "arm 3 a populated submodule"
  witness "arm 3" 1
else fail "S1113 — arm 3: the fixture could not make a clone with a populated submodule"; fi

# --- 4 and 8. a linked worktree of a clone, a role clone with a linked worktree or a populated submodule; and the controls ---------
SC4="$W/scan4"; mkdir -p "$SC4"
mkrec 2021 wt-clone "$SC4"; wc="$p"
"$G" -C "$wc" worktree add -q "$W/wt-of-clone" -b wip/726-wt-extra >/dev/null 2>&1 || fail "S1113 — arm 4: the fixture could not add a linked worktree to the clone"
mkrec 2022 rc-wt "$SC4"; rw="$p"; rwr="$(rr_role_clone "$rw" 2022 Developer)"
"$G" -C "$rwr" worktree add -q "$W/wt-of-role" -b role-extra >/dev/null 2>&1 || fail "S1113 — arm 4: the fixture could not add a linked worktree to the role clone"
rr_issue 2023 open; rr_pr 3023 closed yes feature/2023-x main
"$G" clone -q -b wip/726-sm-pop "$ORIGIN" "$SC4/rc-sm" 2>/dev/null; rr_record 2023 clone "$SC4/rc-sm" item
rsr="$(rr_role_clone "$SC4/rc-sm" 2023 Developer)"
if "$G" -C "$rsr" -c protocol.file.allow=always submodule update --init -q >/dev/null 2>&1 && [ -e "$rsr/sub/.git" ]; then
  rr_plant_config "$rsr/.git/modules/sub/config"
  rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$rsr" "$W/ctl/clone"; rr_fired_clear; rr_unprotected "$W/ctl/clone"
  sub4_premise=0; [ -e "$RR_MARK/fired-fsmonitor" ] && sub4_premise=1
  rm -rf "$W/ctl"; rr_fired_clear
else fail "S1113 — arm 4: the fixture could not populate a submodule in the role clone"; fi
mkrec 2024 ctl-clone "$SC4"; cc="$p"
mkrec 2025 ctl-rc "$SC4"; cr="$p"; rr_role_clone "$cr" 2025 Developer >/dev/null
"$G" -C "$MAIN" worktree add -q "$W/wts/ctl-wt" -b wip/726-ctl-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm 8: the fixture could not add a linked worktree to the reporter's checkout"
rr_issue 2026 open; rr_pr 3026 closed yes feature/2026-x main; rr_record 2026 worktree "$W/wts/ctl-wt" item
rr_fired_clear; rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC4" 2021 2022 2023 2024 2025 2026
expect_rc 0 "S1113 arms 4 and 8"
expect_result complete "S1113 arms 4 and 8 (an unread part is a plain keep reason)"
quiet "arms 4 and 8"
expect_keep "$wc" unread:worktree "S1113 arm 4 a linked worktree of a recorded clone lies outside the view: its HEAD, index and refs are not read"
expect_keep "$rw" role-clone:unread "S1113 arm 4 a linked worktree of a role clone is named on the clone that holds it"
expect_keep "$SC4/rc-sm" role-clone:unread "S1113 arm 4 a populated submodule of a role clone is named on the clone that holds it"
[ "${sub4_premise:-0}" = 0 ] || no_marker "arm 4 a role clone with a populated submodule"
[ "${sub4_premise:-0}" = 1 ] || echo "S1113 arm 4: premise unverified, git status did not run the submodule's configuration on this git; the no-marker check is skipped"
expect_due "$cc" "S1113 arm 8 control: a clean clone gives no reason"
expect_due "$cr" "S1113 arm 8 control: a clean clone with a clean role clone gives no reason"
expect_due "$W/wts/ctl-wt" "S1113 arm 8 control: a clean linked worktree of the reporter's checkout gives no reason"
witness "arms 4 and 8" 1

# --- 5. a .git that is no real directory, and parts of .git that are links: unverifiable, never clean -----------------------------
SC5a="$W/scan5a"; mkdir -p "$SC5a"
"$G" clone -q --separate-git-dir "$W/sepgit-gf" "$ORIGIN" "$SC5a/gf" 2>/dev/null
"$G" clone -q "$ORIGIN" "$SC5a/lnk" 2>/dev/null; mv "$SC5a/lnk/.git" "$W/gitreal-lnk"; ln -s "$W/gitreal-lnk" "$SC5a/lnk/.git"
mkdir -p "$SC5a/junk"; printf 'not a gitfile\n' > "$SC5a/junk/.git"
rr_clone_in "$SC5a" plain-un >/dev/null
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5a" 2050
expect_rc 0 "S1113 arm 5 under --scan"
expect_result complete "S1113 arm 5 under --scan (an unrecorded path never ends the run incomplete)"
quiet "arm 5 under --scan"
for c in gf lnk junk; do
  expect_unrecorded "$SC5a/$c" "S1113 arm 5 $c is listed"
  case "$(evidence_of "$SC5a/$c")" in *"kind=directory"*"reasons="*"unverifiable:git"*) ;; *) fail "S1113 — arm 5: $c (a .git that is no real directory) must be evidence kind=directory with unverifiable:git: $(evidence_of "$SC5a/$c")" ;; esac
done
case "$(evidence_of "$SC5a/plain-un")" in *"kind=clone"*"reasons=none") ;; *) fail "S1113 — arm 5 control: a plain unrecorded clone is evidence kind=clone with no reason: $(evidence_of "$SC5a/plain-un")" ;; esac
witness "arm 5 under --scan" 1
SC5b="$W/scan5b"; mkdir -p "$SC5b"
mkrec 2061 s-gitfile "$SC5b"; s1="$p"; mv "$s1/.git" "$W/sepgit-s1"; printf 'gitdir: %s\n' "$W/sepgit-s1" > "$s1/.git"
mkrec 2062 s-link "$SC5b"; s2="$p"; mv "$s2/.git" "$W/gitreal-s2"; ln -s "$W/gitreal-s2" "$s2/.git"
mkrec 2063 s-junk "$SC5b"; s3="$p"; rm -rf "$s3/.git"; printf 'garbage\n' > "$s3/.git"
mkrec 2064 s-objects "$SC5b"; s4="$p"; rr_role_link "$s4" objects
mkrec 2065 s-head "$SC5b"; s5="$p"; rr_role_link "$s5" HEAD
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC5b" 2061 2062 2063 2064 2065
expect_rc 0 "S1113 arm 5 recorded"
expect_result incomplete "S1113 arm 5 recorded: a recorded clone that cannot be read as a plain clone ends the run incomplete"
for q in "$s1" "$s2" "$s3" "$s4" "$s5"; do
  expect_keep "$q" unverifiable:git "S1113 arm 5 recorded: a .git or a .git/objects, .git/HEAD that is not what git clone makes is unverifiable, not clean"
  [ -e "$q" ] || fail "S1113 — arm 5: the reporter removed $q"
done
witness "arm 5 recorded" 0
SC5c="$W/scan5c"; mkdir -p "$SC5c"
mkrec 2071 s-plain "$SC5c"; s6="$p"
rr_run --session "$RR_SESSION" --scan "$SC5c" 2071
expect_result complete "S1113 arm 5 control"
expect_due "$s6" "S1113 arm 5 control: a plain recorded clone gives no reason (a run of its own: the incomplete run above prints no due line)"

# --- 7. a value is read as data: the three booleans cross, an include and every other key do not ---------------------------------
SC7="$W/scan7"; mkdir -p "$SC7"
mkrec 2031 fm-off "$SC7"; fo="$p"; "$G" -C "$fo" config core.filemode false; chmod +x "$fo/f"
mkrec 2032 fm-ctl "$SC7"; fc="$p"; "$G" -C "$fc" config core.filemode true; chmod +x "$fc/f"
mkrec 2033 fm-inc "$SC7"; fi="$p"; "$G" -C "$fi" config core.filemode true; chmod +x "$fi/f"
printf '[core]\n\tfilemode = false\n\tfsmonitor = %s\n' "$RR_MARK/fsmonitor.sh" > "$W/inc.cfg"
"$G" config --file "$fi/.git/config" include.path "$W/inc.cfg"
mkrec 2034 ex-cfg "$SC7"; fe="$p"; echo ignored-note.txt > "$W/excl.txt"; "$G" config --file "$fe/.git/config" core.excludesFile "$W/excl.txt"; echo x > "$fe/ignored-note.txt"
lc="$(rr_clone_in "$W/sy-src" mk)"; ln -s f "$lc/lnk"; "$G" -C "$lc" add lnk; "$G" -C "$lc" commit -q -m link; rr_push_ref "$lc" with-link
rr_issue 2035 open; rr_pr 3035 closed yes feature/2035-x main
"$G" clone -q -c core.symlinks=false -b with-link "$ORIGIN" "$SC7/sy-off" 2>/dev/null; rr_record 2035 clone "$SC7/sy-off" item; sy="$SC7/sy-off"
mkrec 2036 plain "$SC7"; pl="$p"
ic=""
if rr_case_folds "$W"; then
  mkrec 2037 ic-case "$SC7"; ic="$p"; "$G" -C "$ic" config core.ignorecase true; mv "$ic/f" "$ic/f.tmp"; mv "$ic/f.tmp" "$ic/F"
  echo "S1113 case arms: ran"
else echo "S1113 case arms: skipped (case-sensitive volume)"; fi
rr_fired_clear; rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC7" 2031 2032 2033 2034 2035 2036 2037
expect_rc 0 "S1113 arm 7"
expect_result complete "S1113 arm 7"
quiet "arm 7"
expect_due "$fo" "S1113 arm 7 core.filemode=false of the clone's own configuration crosses: a mode-only change reads clean"
expect_keep "$fc" dirty "S1113 arm 7 control: the same mode-only change under core.filemode=true reads dirty"
expect_keep "$fi" dirty "S1113 arm 7 an include.path in the clone's configuration changes nothing: the filemode of the included file does not apply"
expect_keep "$fe" dirty "S1113 arm 7 core.excludesFile does not cross: an untracked file that only it ignores reads dirty"
expect_due "$sy" "S1113 arm 7 core.symlinks=false of the clone's own configuration crosses: a symlink checked out as a file reads clean"
expect_due "$pl" "S1113 arm 7 control: a clean clone gives no reason"
[ -z "$ic" ] || expect_due "$ic" "S1113 arm 7 core.ignorecase=true crosses: a tracked file renamed by letter case reads clean"
no_marker "arm 7 an include in a clone's configuration"
witness "arm 7" 1

# --- 9. a linked worktree counts HEAD and refs/heads/* of the shared repository, never its tags, role refs or other refs (P3, review round 3) ------
# `git worktree remove` loses no ref of the repository, so a commit that only a shared tag, a ref of a tool's own namespace or a role branch that was
# fetched into the reporter's checkout (refs/remotes/codex-role/...) holds is no commit of the worktree. A clone counts every ref (rule C).
"$G" -C "$MAIN" worktree add -q "$W/wts/tag-wt" -b wip/726-tag-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm 9: the fixture could not add a linked worktree to the reporter's checkout"
rr_issue 2091 open; rr_pr 3091 closed yes feature/2091-x main; rr_record 2091 worktree "$W/wts/tag-wt" item
for cls in refs/tags/only-tag refs/custom/held refs/remotes/codex-role/2091/run; do
  rr_commit "$MAIN" "held only by $cls"; held="$("$G" -C "$MAIN" rev-parse HEAD)"
  "$G" -C "$MAIN" update-ref "$cls" "$held" && "$G" -C "$MAIN" reset -q --hard origin/main \
    || fail "S1113 — arm 9: the fixture could not move the commit that only $cls holds off the branch of the reporter's checkout"
  rr_ctx_reset
  rr_run --session "$RR_SESSION" 2091
  expect_rc 0 "S1113 arm 9 $cls"
  expect_result complete "S1113 arm 9 $cls"
  quiet "arm 9 $cls"
  expect_due "$W/wts/tag-wt" "S1113 arm 9 a commit that only $cls of the shared repository holds is no commit of a linked worktree: removing the worktree loses no ref (its counted set is HEAD and refs/heads/*)"
  "$G" -C "$MAIN" update-ref -d "$cls"
done
SC9="$W/scan9"; mkdir -p "$SC9"; C9=(); k=0
for cls in refs/tags/only-tag refs/custom/held refs/remotes/codex-role/2091/run; do   # controls: the same ref in a clone keeps it (rule C counts every ref of a clone)
  k=$((k + 1)); mkrec "$((2100 + k))" "ref-clone-$k" "$SC9"; c="$p"; C9[$k]="$c"
  rr_commit "$c" "held only by $cls"; held="$("$G" -C "$c" rev-parse HEAD)"
  "$G" -C "$c" update-ref "$cls" "$held" && "$G" -C "$c" reset -q --hard origin/main \
    || fail "S1113 — arm 9: the fixture could not move the commit that only $cls holds off the branch of the clone"
done
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC9" 2101 2102 2103
expect_rc 0 "S1113 arm 9 clones"
expect_result complete "S1113 arm 9 clones"
quiet "arm 9 clones"
expect_keep "${C9[1]}" local-commits "S1113 arm 9 control: a commit that only a tag of the clone holds keeps the clone (rule C)"
expect_keep "${C9[2]}" local-commits "S1113 arm 9 control: a commit that only a ref under refs/custom/ of the clone holds keeps the clone (rule C)"
expect_keep "${C9[3]}" local-commits "S1113 arm 9 control: a commit that only a refs/remotes/codex-role/ ref of the clone holds keeps the clone (rule C)"
"$G" -C "$MAIN" worktree add -q "$W/wts/own-wt" -b wip/726-own-wt origin/main >/dev/null 2>&1 || fail "S1113 — arm 9: the fixture could not add a second linked worktree to the reporter's checkout"
rr_commit "$W/wts/own-wt" "own work"
rr_issue 2092 open; rr_pr 3092 closed yes feature/2092-x main; rr_record 2092 worktree "$W/wts/own-wt" item
rr_ctx_reset
rr_run --session "$RR_SESSION" 2091 2092
expect_rc 0 "S1113 arm 9 branches"
expect_result complete "S1113 arm 9 branches"
quiet "arm 9 branches"
expect_keep "$W/wts/own-wt" local-commits "S1113 arm 9 control: a commit on the worktree's own branch is counted (HEAD)"
expect_keep "$W/wts/tag-wt" local-commits "S1113 arm 9 control: an unpublished commit on another local branch of the shared repository is counted (refs/heads/*), so a clean worktree is kept while that branch exists"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1113 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1113"
leak_dir_empty "$LEAK" "S1113"
test_done
