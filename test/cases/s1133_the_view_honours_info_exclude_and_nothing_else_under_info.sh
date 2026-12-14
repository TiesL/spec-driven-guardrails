#!/usr/bin/env bash
# S1133 — the view of a repository honours the ignore rules of that repository's own git directory, info/exclude, and nothing else under info: a file that only info/exclude ignores gives no dirty reason for a recorded clone, an unrecorded clone and a role clone, a file that nothing ignores still does, and info/exclude as a link, info as a link and an info/attributes file are not honoured (#1065 review round 3; A108 addendum 4 Q5, rule U)
# Covers: F89, F90
#
# The finding: a clone that its owner's `git status --porcelain` reads clean (the live pipeline clone keeps `out/` in .git/info/exclude) reads
# `dirty` for the reporter, because the view that the reporter builds (rule T) never held info/exclude. Rule U: the view honours
# <git dir>/info/exclude. vb copies it to <view>/info/exclude when `info` is a real directory and `exclude` a regular file, neither a link; any other
# shape is not copied, which errs toward keep; nothing else under `info` is copied; the clone's own core.excludesFile does not cross (S1113 arm 7).
# One world, one run (the shim logs what each view held under its info directory):
#   - recorded clones: ignored only by info/exclude (the patterns `out/` and a file name, with files in out/ and out/deep/) -> due; the same files
#     without the patterns -> dirty; the patterns and one more untracked file that nothing ignores -> dirty; a holder whose role clone has its
#     own info/exclude -> due, and without it -> role-clone:dirty;
#   - not honoured, so dirty: info/exclude as a link to a file that holds the pattern, info as a link to a directory that holds it; a work-tree
#     CRLF file that an info/attributes `text` rule would make clean for the owner (premise: the owner's status reads clean, the twin without the
#     attributes reads modified);
#   - an unrecorded clone with the pattern reads `reasons=none`, its twin reads `dirty`; a linked worktree of the reporter's own checkout is read in
#     place and honours the shared info/exclude;
#   - the witness: no view held anything under info but exclude (an entry such as attributes, or info itself as a link, is one).
# A marker program cannot show the attributes arm: a filter that info/attributes selects needs a definition, and no definition reaches a view
# (rule X, S1131), so the status of the CRLF file and the witness stand for it.
# Green by design at the base head: every arm except the three that need the copy (the recorded clone, the holder, the unrecorded clone).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM   # no ignore rule of the account reaches this case
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1133 — role-resources.sh is missing or not executable at the repository root"

mkrec() { # issue name dir [branch [git clone option...]] -> a clone in dir recorded for the merged item <issue> (its PR is <issue>+1000): $p
  local issue="$1" name="$2" dir="$3" br="${4:-}"; shift 3; [ "$#" -eq 0 ] || shift
  rr_issue "$issue" open; rr_pr "$(( issue + 1000 ))" closed yes "feature/$issue-x" main
  mkdir -p "$dir"; p="$dir/$name"
  if [ -n "$br" ]; then "$G" clone -q "$@" -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1133 — the fixture could not clone $br for $name"
  else p="$(rr_clone_in "$dir" "$name")"; fi
  rr_record "$issue" clone "$p" item
}
mkunrec() { # dir name -> an unrecorded clone in dir: $p
  p="$(rr_clone_in "$1" "$2")"
}
mkwt() { # issue name -> a linked worktree of the reporter's checkout on wip/726-<name>, recorded for the merged item: $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$W/wts/$2"
  "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main >/dev/null 2>&1 || { fail "S1133 — the fixture could not add the linked worktree $2 to the reporter's checkout"; return 0; }
  rr_record "$1" worktree "$p" item
}
role() { # pipeline-clone holder-issue -> a role clone made the launcher's way: $rcl
  rcl="$(rr_role_clone "$1" "$2" Developer)"
  [ -d "$rcl/.git" ] || fail "S1133 — the fixture could not make a role clone of $1"
}
plant() { # repository-work-tree pattern... -> the patterns are appended to that repository's own .git/info/exclude
  local c="$1"; shift
  printf '%s\n' "$@" >> "$c/.git/info/exclude"
}
untracked() { # work-tree -> the files that the live clone's pattern `out/` and a file pattern are meant for
  mkdir -p "$1/out/deep"; echo x > "$1/out/log.txt"; echo x > "$1/out/deep/x.txt"; echo x > "$1/ignored-note.txt"
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
ev_is() { # path reasons desc -> a failure unless the evidence line of the unrecorded clone ends in exactly these reasons
  local l; l="$(evidence_of "$1")"
  case "$l" in *" reasons=$2") ;; *) fail "S1133 — $3: the evidence of $1 is '$l', expected reasons=$2" ;; esac
}
ev_has() { # path token desc -> a failure unless the evidence line lists the token among its reasons
  local l r; l="$(evidence_of "$1")"
  if [ -z "$l" ]; then fail "S1133 — $3: no evidence line for $1"; return 0; fi
  r="$(printf '%s' "$l" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  grep -Fxq -- "$2" <<<"$r" || fail "S1133 — $3: the reasons of $1 lack $2: $l"
}

# --- the data: one published branch whose only file has LF endings in the index; a CRLF checkout of it changes that file and no other ------------------
SEED="$(rr_clone_in "$W/seedu" s)"
if "$G" -C "$SEED" checkout -q --orphan u-crlf-only 2>/dev/null && "$G" -C "$SEED" rm -rfq . >/dev/null 2>&1 \
    && printf 'a\nb\n' > "$SEED/crlf.txt" && "$G" -C "$SEED" add crlf.txt >/dev/null 2>&1 \
    && "$G" -C "$SEED" commit -q -m "a file with LF endings" && rr_push_ref "$SEED" wip/726-u-crlf; then :
else fail "S1133 — the fixture could not publish the branch with the data file"; fi
crlf_clone() { # issue name -> a recorded clone whose crlf.txt has CRLF endings in the work tree and in the index's size; no setting of the clone says so: $p
  # Cloned with core.autocrlf=true (the index records the size of the CRLF file), the key removed again, the file touched (same size, other
  # modification time) so that git has to compare its content: a CRLF file against an LF blob is modified unless an attribute or a setting says otherwise.
  mkrec "$1" "$2" "$SC" wip/726-u-crlf -c core.autocrlf=true
  "$G" -C "$p" config --unset core.autocrlf
  grep -q $'\r' "$p/crlf.txt" || fail "S1133 — the fixture could not check out a work-tree file with CRLF line endings"
  touch -t 200001010000 "$p/crlf.txt"
}

# --- the world ----------------------------------------------------------------------------------------------------------------------------------------
SC="$W/scan-u"; mkdir -p "$SC" "$W/pat"
mkrec 3401 ux-rec "$SC"; U1="$p"; plant "$U1" 'out/' 'ignored-note.txt'; untracked "$U1"
mkrec 3402 ux-twin "$SC"; U2="$p"; untracked "$U2"
mkrec 3403 ux-extra "$SC"; U3="$p"; plant "$U3" 'out/' 'ignored-note.txt'; untracked "$U3"; echo x > "$U3/not-ignored.txt"
mkrec 3404 ux-holder "$SC"; U4="$p"; role "$U4" 3404; plant "$rcl" 'out/' 'ignored-note.txt'; untracked "$rcl"
mkrec 3405 ux-holder-twin "$SC"; U5="$p"; role "$U5" 3405; untracked "$rcl"
mkrec 3406 ux-link-file "$SC"; U6="$p"
echo ignored-note.txt > "$W/pat/exclude-file"; rm "$U6/.git/info/exclude"; ln -s "$W/pat/exclude-file" "$U6/.git/info/exclude"; echo x > "$U6/ignored-note.txt"
mkrec 3407 ux-link-info "$SC"; U7="$p"
mv "$U7/.git/info" "$W/pat/info-dir"; echo ignored-note.txt >> "$W/pat/info-dir/exclude"; ln -s "$W/pat/info-dir" "$U7/.git/info"; echo x > "$U7/ignored-note.txt"
crlf_clone 3408 ux-attr; U8="$p"; printf 'crlf.txt text\n' > "$U8/.git/info/attributes"
crlf_clone 3409 ux-attr-twin; U9="$p"
mkunrec "$SC" u-ex; UN1="$p"; plant "$UN1" 'out/' 'ignored-note.txt'; untracked "$UN1"
mkunrec "$SC" u-ex-twin; UN2="$p"; untracked "$UN2"
printf 'ignored-note.txt\n' >> "$MAIN/.git/info/exclude"   # the shared info/exclude of the reporter's checkout and its linked worktrees
mkwt 3410 ux-wt; UW="$p"; echo x > "$UW/ignored-note.txt"
ISSUES=(3401 3402 3403 3404 3405 3406 3407 3408 3409 3410)

# premises, shown on this git without the reporter: what the owner's own status says, and what the attribute would do
rm -rf "$W/ctl"; mkdir -p "$W/ctl"
cp -R "$U1" "$W/ctl/c1"; cp -R "$U2" "$W/ctl/c2"; cp -R "$U8" "$W/ctl/c8"; cp -R "$U9" "$W/ctl/c9"
[ -z "$("$G" -C "$W/ctl/c1" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the owner's own git status of a clone whose info/exclude holds the patterns is not clean, so the arm proves nothing"
[ -n "$("$G" -C "$W/ctl/c2" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the twin without the patterns reads clean for its owner too"
[ -z "$("$G" -C "$W/ctl/c8" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: with info/attributes holding 'crlf.txt text' the CRLF file still reads modified for its owner, so the attributes arm proves nothing: $("$G" -C "$W/ctl/c8" status --porcelain 2>&1 | head -n 1)"
[ -n "$("$G" -C "$W/ctl/c9" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the CRLF file reads clean without the attributes, so the attributes arm proves nothing"
echo "S1133 premise: the owner's own status reads the clone with the patterns in info/exclude clean, the twin without them modified; with info/attributes 'crlf.txt text' the CRLF file reads clean, without it modified"
rm -rf "$W/ctl"; mkdir -p "$W/ctl/gi"
"$G" clone -q "$ORIGIN" "$W/ctl/gi/c" 2>/dev/null; mkdir -p "$W/ctl/gi/c/d"; echo '*' > "$W/ctl/gi/c/d/.gitignore"; echo x > "$W/ctl/gi/c/d/file"
gi="$("$G" -C "$W/ctl/gi/c" status --porcelain 2>&1)"
if [ -z "$gi" ]; then echo "S1133 premise: a .gitignore that holds * hides its own directory from git status: yes (R13, accepted: not asserted against the reporter)"
else echo "S1133 premise: a .gitignore that holds * hides its own directory from git status: no (status: '$gi')"; fi
rm -rf "$W/ctl"

# --- the run ------------------------------------------------------------------------------------------------------------------------------------------
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC" "${ISSUES[@]}"
expect_rc 0 "S1133"
expect_result complete "S1133"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1133 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1133"; expect_no_unsupported "S1133"
expect_due "$U1" "S1133: a file that only info/exclude ignores (the patterns out/ and a file name, files in out/ and out/deep/) does not make a recorded clone dirty: its owner's status reads it clean"
expect_keep "$U2" dirty "S1133 control: the same files without the patterns make the clone dirty"
expect_keep "$U3" dirty "S1133 control: with the patterns, one more untracked file that nothing ignores still makes the clone dirty"
expect_due "$U4" "S1133: a role clone whose own info/exclude ignores its untracked files gives its holder no reason"
expect_keep "$U5" role-clone:dirty "S1133 control: the same files in a role clone without the patterns give its holder role-clone:dirty"
expect_keep "$U6" dirty "S1133: info/exclude as a link is not honoured (any other shape is not copied, which errs toward keep)"
expect_keep "$U7" dirty "S1133: info as a link is not honoured (the whole directory is not copied)"
expect_keep "$U8" dirty "S1133: an info/attributes file is not honoured: the CRLF file that a text rule would make clean for the owner reads dirty here (nothing else under info is copied)"
expect_keep "$U9" dirty "S1133 control: the CRLF file without the attributes reads dirty"
ev_is "$UN1" none "S1133: an unrecorded clone whose info/exclude ignores its untracked files shows no reason"
ev_has "$UN2" dirty "S1133 control: the unrecorded twin without the patterns"
expect_due "$UW" "S1133 control: a linked worktree of the reporter's own checkout is read in place, with the shared info/exclude"
views="$(awk -F'\t' -v leak="$LEAK" 'index($1, leak "/") == 1' "$FIX/git-view.txt")"
[ -n "$views" ] || fail "S1133 — the shim logged no view of the reporter's box under its info directory, so the witness cannot judge"
extra="$(rr_view_info_extra "$LEAK")"
[ -z "$extra" ] || fail "S1133 — a view held more than info/exclude under info (the witness lists each: <git dir>:<name>): $(printf '%s\n' "$extra" | head -n 3 | tr '\n' ' ')"

expect_no_witness "S1133"
leak_dir_empty "$LEAK" "S1133"
test_done
