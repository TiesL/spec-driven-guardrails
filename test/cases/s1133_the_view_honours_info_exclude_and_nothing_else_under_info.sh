#!/usr/bin/env bash
# S1133 — the view of a repository honours the ignore rules and the attributes of that repository's own git directory, info/exclude and info/attributes, and nothing else under info: a file that only info/exclude ignores gives no dirty reason for a recorded clone, an unrecorded clone and a role clone, a file that nothing ignores still does, info/exclude as a link and info as a link are not honoured, and then the account's global ignore file does not hide an untracked file that a negation in that info/exclude shows (a view names no ignore file below an info/exclude that it does not carry exactly), a regular info/attributes file is honoured, and a filter that it selects runs no program (#1065 review round 3; A108 addendum 4 Q5, rule U; addendum 6 Y2a; addendum 8 amendment 5 J38-J45 and review round 12 finding `cleanup-omitted-info-exclude-negation-hides-untracked-work`)
# Covers: F89, F90
#
# The finding: a clone that its owner's `git status --porcelain` reads clean (the live pipeline clone keeps `out/` in .git/info/exclude) reads
# `dirty` for the reporter, because the view that the reporter builds (rule T) never held info/exclude. Rule U: the view honours
# <git dir>/info/exclude. vb copies it to <view>/info/exclude when `info` is a real directory and `exclude` a regular file, neither a link; any other
# shape is not copied, which errs toward keep; nothing else under `info` is copied; the clone's own core.excludesFile does not cross (S1113 arm 7).
# A108 addendum 6 Y2a (Decision 100 = B) extends rule U to <git dir>/info/attributes, by the same shape test: it has the highest precedence of the
# attribute sources, so a view without it converts (or does not convert) a file where the account's own git does not (S1134 Red 5 holds the verdicts).
# One world, one run (the shim logs what each view held under its info directory; the Neg arms at the end are a second world and a second run):
#   - recorded clones: ignored only by info/exclude (the patterns `out/` and a file name, with files in out/ and out/deep/) -> due; the same files
#     without the patterns -> dirty; the patterns and one more untracked file that nothing ignores -> dirty; a holder whose role clone has its
#     own info/exclude -> due, and without it -> role-clone:dirty;
#   - not honoured, so dirty: info/exclude as a link to a file that holds the pattern, info as a link to a directory that holds it;
#   - honoured, so due (arm 8, flipped by Y2a, red at 6d58b47): a regular info/attributes `crlf.txt text` that makes a work-tree CRLF file clean for
#     the owner (premise: the owner's status reads clean, the twin without the attributes reads modified);
#   - an unrecorded clone with the pattern reads `reasons=none`, its twin reads `dirty`; a linked worktree of the reporter's own checkout is read in
#     place and honours the shared info/exclude;
#   - no marker (the security arm for the copy of info/attributes, "item 3" of A108 addendum 4 Q9, green at 6d58b47 and to stay green): a recorded
#     clone whose info/attributes selects a filter for a stale tracked file and whose own configuration defines that filter runs no program; the
#     control runs unprotected git on a copy of it, which does run the filter, so that an empty marker directory proves something;
#   - the witness: no view held anything under info but exclude and attributes (any other entry, or info itself as a link, is one; arm 8's clone
#     holds one more entry, extra-note, so that a copy of the whole directory is caught).
# Green by design at the base head: every arm except the three that need the copy of info/exclude (the recorded clone, the holder, the unrecorded
# clone) and arm 8, which needs the copy of info/attributes.
#
# Neg arms (A108 addendum 8 amendment 5 J38-J45, rule Z point 6 (a); Review round 12 finding `cleanup-omitted-info-exclude-negation-hides-untracked-work`, class design; red means red at c9a3ccf,
# the application code is unchanged since 9f857f5; no scenario ID is new, J45). git reads its ignore layers from the top: the .gitignore files, then <git dir>/info/exclude, then the file that
# core.excludesFile names. The first layer that holds a matching pattern decides, and a negation `!` is a match: an info/exclude that holds `!/scratch.md` shows scratch.md as untracked where the
# account's global ignore file holds `/scratch.md`. A view that does not carry that info/exclude (a link at info or at info/exclude is never copied, rule U) and still names the account's global file
# hides the file: a false `due` for untracked content that the owner's git shows. Point 6 (a): the view's ignore order is a top segment of the account's, so where info/exclude is not carried
# exactly (copied, or no entry at all at info or at info/exclude) the view's excludesFile is the empty file too. A second run, in the world of an account of its own (a home whose .gitconfig names
# an exact absolute core.excludesFile that holds `/scratch.md`, a closed system file), and one recorded clone each, otherwise due, with an untracked scratch.md. The premise of every arm is the
# account's own `git status --porcelain` in its clone (`?? scratch.md`, or nothing), a failure (`premise broken`) when it is not so:
#   - Neg 1, red: (a) info is a link to a directory whose exclude holds `!/scratch.md`; (b) info is a real directory and info/exclude is a link to a file that holds it. Premise `?? scratch.md`,
#     expected `keep ... dirty` (due at c9a3ccf: the view holds the global file beside the info/exclude that it did not copy);
#   - Neg 2, controls, green now (each name says so): (a) a real info with no exclude entry (premise nothing, due: an absent layer is exact, and the global file still crosses); (b) a regular
#     info/exclude that holds the negation (premise `?? scratch.md`, `keep ... dirty`: it is copied); (c) a regular info/exclude without it, `out/` (premise nothing, due); and, beyond J45, (d) no
#     entry at all at info (premise nothing, due: J45 names it a trap for the Developer, an absent info keeps the global file).
# U6 and U7 above stay `keep ... dirty` (J45 item 3). Not asserted: a pipe, a device or a directory at info/exclude (Neg 1's two links and Neg 2 (a) pin point 6 (a)), a dangling link (the safe
# direction either way), the precedence of info/exclude against the .gitignore files or the command line, and the advice.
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
rr_marker_init   # the marker directory and the script that the filter of the marker arm runs (clean.sh writes fired-filter)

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
crlf_clone 3408 ux-attr; U8="$p"; printf 'crlf.txt text\n' > "$U8/.git/info/attributes"; echo x > "$U8/.git/info/extra-note"   # extra-note: a copy of the whole info directory would carry it
crlf_clone 3409 ux-attr-twin; U9="$p"
mkunrec "$SC" u-ex; UN1="$p"; plant "$UN1" 'out/' 'ignored-note.txt'; untracked "$UN1"
mkunrec "$SC" u-ex-twin; UN2="$p"; untracked "$UN2"
printf 'ignored-note.txt\n' >> "$MAIN/.git/info/exclude"   # the shared info/exclude of the reporter's checkout and its linked worktrees
mkwt 3410 ux-wt; UW="$p"; echo x > "$UW/ignored-note.txt"
mkrec 3411 ux-mk "$SC"; U10="$p"   # the marker arm: info/attributes selects the filter x for the tracked file f, whose stat data is out of date, and the clone's own configuration defines x
printf 'f filter=x\n' > "$U10/.git/info/attributes"; "$G" config --file "$U10/.git/config" filter.x.clean "$RR_MARK/clean.sh"; rr_stale "$U10"
ISSUES=(3401 3402 3403 3404 3405 3406 3407 3408 3409 3410 3411)

# premises, shown on this git without the reporter: what the owner's own status says, and what the attribute would do
rm -rf "$W/ctl"; mkdir -p "$W/ctl"
cp -R "$U1" "$W/ctl/c1"; cp -R "$U2" "$W/ctl/c2"; cp -R "$U8" "$W/ctl/c8"; cp -R "$U9" "$W/ctl/c9"
[ -z "$("$G" -C "$W/ctl/c1" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the owner's own git status of a clone whose info/exclude holds the patterns is not clean, so the arm proves nothing"
[ -n "$("$G" -C "$W/ctl/c2" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the twin without the patterns reads clean for its owner too"
[ -z "$("$G" -C "$W/ctl/c8" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: with info/attributes holding 'crlf.txt text' the CRLF file still reads modified for its owner, so the attributes arm proves nothing: $("$G" -C "$W/ctl/c8" status --porcelain 2>&1 | head -n 1)"
[ -n "$("$G" -C "$W/ctl/c9" status --porcelain 2>&1)" ] || fail "S1133 — premise broken: the CRLF file reads clean without the attributes, so the attributes arm proves nothing"
echo "S1133 premise: the owner's own status reads the clone with the patterns in info/exclude clean, the twin without them modified; with info/attributes 'crlf.txt text' the CRLF file reads clean, without it modified"
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$U10" "$W/ctl/c10"; rr_fired_clear
rr_unprotected "$W/ctl/c10"
[ -e "$RR_MARK/fired-filter" ] || fail "S1133 control — unprotected git on a copy of the marker clone did not run the filter that its info/attributes selects: an empty marker directory would prove nothing"
echo "S1133 premise: unprotected git runs the filter that a clone's info/attributes selects (its marker is written): $([ -e "$RR_MARK/fired-filter" ] && echo yes || echo no)"
rr_fired_clear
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
expect_due "$U8" "S1133: a regular info/attributes file is honoured (A108 addendum 6 Y2a): the CRLF file that a text rule makes clean for the owner reads clean here too"
expect_keep "$U9" dirty "S1133 control: the CRLF file without the attributes reads dirty"
expect_due "$U10" "S1133: a filter that a planted info/attributes selects runs no program, and the clone reads as clean as without the file"
[ -z "$(rr_fired)" ] || fail "S1133 — a program ran on a clone that the reporter read, though no view holds a definition of it (markers written: $(rr_fired))"
ev_is "$UN1" none "S1133: an unrecorded clone whose info/exclude ignores its untracked files shows no reason"
ev_has "$UN2" dirty "S1133 control: the unrecorded twin without the patterns"
expect_due "$UW" "S1133 control: a linked worktree of the reporter's own checkout is read in place, with the shared info/exclude"
views="$(awk -F'\t' -v leak="$LEAK" 'index($1, leak "/") == 1' "$FIX/git-view.txt")"
[ -n "$views" ] || fail "S1133 — the shim logged no view of the reporter's box under its info directory, so the witness cannot judge"
extra="$(rr_view_info_extra "$LEAK" attributes)"
[ -z "$extra" ] || fail "S1133 — a view held more than info/exclude and info/attributes under info (the witness lists each: <git dir>:<name>): $(printf '%s\n' "$extra" | head -n 3 | tr '\n' ' ')"

# --- Neg: the account's global ignore file beside an info/exclude that the view cannot carry (A108 addendum 8 amendment 5 J39 point 6 (a), J45; the header has the rule) ----------------------------------
# A second world and a second run. The reporter and the premises share one account: a home whose .gitconfig names an exact absolute core.excludesFile that holds `/scratch.md`, and a closed system file
# (GIT_CONFIG_SYSTEM=/dev/null and no system attributes, as S1135 has it), so that nothing of the host's configuration reaches an arm. Each clone is a recorded clone of a merged item, otherwise due, with an
# untracked scratch.md; its premise is the account's own git status, printed and checked after the run (a failure with `premise broken` when it is not what the arm needs).
NG_HOME="$W/acct-neg"; NG_DIR="$W/neg"; NSC="$W/scan-neg"; mkdir -p "$NG_HOME" "$NG_DIR" "$NSC"
printf '/scratch.md\n' > "$NG_HOME/global-ignore"
"$G" config --file "$NG_HOME/.gitconfig" core.excludesFile "$NG_HOME/global-ignore" || fail "S1133 — the fixture could not write core.excludesFile into the configuration of the account of the Neg run"
neg_status() { # clone -> what the account's own `git status --porcelain` prints in the clone, in the account of this run (its home, a closed system file), without an optional lock
  env HOME="$NG_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0 GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1 "$G" -C "$1" status --porcelain --untracked-files=normal --ignore-submodules=all 2>&1
}
neg_flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }   # a status on one line
neg_prem() { # arm clone want -> the premise line; status 1 and a failure (premise broken) unless that status prints exactly want ('' is nothing)
  local got; got="$(neg_status "$2")"
  echo "S1133 premise ($1): the account's own git status in $(basename "$2") prints '$(neg_flat "$got")'"
  [ "$got" = "$3" ] && return 0
  fail "S1133 — premise broken ($1): the account's own git status in $(basename "$2") prints '$(neg_flat "$got")', not '$(neg_flat "$3")': the arm proves nothing about the view"
  return 1
}
neg_clone() { # issue name -> a recorded clone in the scan directory of the Neg run, otherwise due, with an untracked scratch.md: $p
  mkrec "$1" "$2" "$NSC"
  echo x > "$p/scratch.md"
}
neg_clone 3412 ng-info-link; N1A="$p"          # Neg 1 (a): .git/info is a link to a directory whose exclude holds the negation
mv "$N1A/.git/info" "$NG_DIR/info-dir"; printf '!/scratch.md\n' >> "$NG_DIR/info-dir/exclude"; ln -s "$NG_DIR/info-dir" "$N1A/.git/info"
neg_clone 3413 ng-exclude-link; N1B="$p"       # Neg 1 (b): .git/info is a real directory and .git/info/exclude is a link to a file that holds the negation
printf '!/scratch.md\n' > "$NG_DIR/exclude-file"; rm "$N1B/.git/info/exclude"; ln -s "$NG_DIR/exclude-file" "$N1B/.git/info/exclude"
neg_clone 3414 ng-no-exclude; N2A="$p"         # Neg 2 (a): .git/info is a real directory and holds no exclude entry
rm "$N2A/.git/info/exclude"
neg_clone 3415 ng-regular-negation; N2B="$p"   # Neg 2 (b): a regular .git/info/exclude that holds the negation
printf '!/scratch.md\n' >> "$N2B/.git/info/exclude"
neg_clone 3416 ng-regular-plain; N2C="$p"      # Neg 2 (c): a regular .git/info/exclude without it
printf 'out/\n' >> "$N2C/.git/info/exclude"
neg_clone 3417 ng-no-info; N2D="$p"            # Neg 2 (d), beyond J45: no entry at .git/info at all
rm -rf "$N2D/.git/info"
{ [ -L "$N1A/.git/info" ] && [ -f "$N1A/.git/info/exclude" ] && grep -qx '!/scratch.md' "$N1A/.git/info/exclude"; } || fail "S1133 — fixture: the info of ng-info-link is not a link to a directory whose exclude holds !/scratch.md"
{ [ -d "$N1B/.git/info" ] && [ ! -L "$N1B/.git/info" ] && [ -L "$N1B/.git/info/exclude" ] && grep -qx '!/scratch.md' "$N1B/.git/info/exclude"; } || fail "S1133 — fixture: the exclude of ng-exclude-link is not a link to a file that holds !/scratch.md"
{ [ -d "$N2A/.git/info" ] && [ ! -L "$N2A/.git/info" ] && [ ! -e "$N2A/.git/info/exclude" ] && [ ! -L "$N2A/.git/info/exclude" ]; } || fail "S1133 — fixture: ng-no-exclude holds an entry at info/exclude, or no real info"
{ [ -f "$N2B/.git/info/exclude" ] && [ ! -L "$N2B/.git/info/exclude" ] && grep -qx '!/scratch.md' "$N2B/.git/info/exclude"; } || fail "S1133 — fixture: the exclude of ng-regular-negation is not a regular file that holds !/scratch.md"
{ [ -f "$N2C/.git/info/exclude" ] && [ ! -L "$N2C/.git/info/exclude" ] && ! grep -q '!/scratch.md' "$N2C/.git/info/exclude"; } || fail "S1133 — fixture: the exclude of ng-regular-plain is not a regular file without the negation"
{ [ ! -e "$N2D/.git/info" ] && [ ! -L "$N2D/.git/info" ]; } || fail "S1133 — fixture: ng-no-info holds an entry at info"
rr_ctx_reset
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1; RR_HOME="$NG_HOME"   # the reporter's run and the premises share this account
rr_run --session "$RR_SESSION" --scan "$NSC" 3412 3413 3414 3415 3416 3417
unset GIT_CONFIG_SYSTEM GIT_ATTR_NOSYSTEM; RR_HOME=''
expect_rc 0 "S1133 Neg"
expect_result complete "S1133 Neg"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1133 — the reporter ran a git write or fetch in the Neg run: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1133 Neg"; expect_no_unsupported "S1133 Neg"
neg_prem "Neg 1 (a)" "$N1A" '?? scratch.md' && expect_keep "$N1A" dirty "S1133 Neg 1 (a, red at c9a3ccf: .git/info is a link to a directory whose exclude holds !/scratch.md, the account's global ignore file holds /scratch.md): its owner's git shows scratch.md as untracked, so the clone is kept for it (a view that names the global file beside an info/exclude that it did not copy hides the file: a false due)"
neg_prem "Neg 1 (b)" "$N1B" '?? scratch.md' && expect_keep "$N1B" dirty "S1133 Neg 1 (b, red at c9a3ccf: .git/info/exclude is a link to a file that holds !/scratch.md, the account's global ignore file holds /scratch.md): its owner's git shows scratch.md as untracked, so the clone is kept for it (a view that names the global file beside an info/exclude that it did not copy hides the file: a false due)"
neg_prem "Neg 2 (a) control, green now" "$N2A" '' && expect_due "$N2A" "S1133 Neg 2 (a) control, green now (a real info with no exclude entry): an absent layer is exact and the account's global file still crosses, so the clone reads clean as its owner's git reads it"
neg_prem "Neg 2 (b) control, green now" "$N2B" '?? scratch.md' && expect_keep "$N2B" dirty "S1133 Neg 2 (b) control, green now (a regular info/exclude that holds !/scratch.md): it is copied, so the view reads the negation above the global file as its owner's git does"
neg_prem "Neg 2 (c) control, green now" "$N2C" '' && expect_due "$N2C" "S1133 Neg 2 (c) control, green now (a regular info/exclude without the negation): it is copied and the account's global file still crosses, so the clone reads clean as its owner's git reads it"
neg_prem "Neg 2 (d) control, green now, beyond J45" "$N2D" '' && expect_due "$N2D" "S1133 Neg 2 (d) control, green now (no entry at info at all): an absent info is exact and keeps the account's global file, so the clone reads clean as its owner's git reads it"
views="$(awk -F'\t' -v leak="$LEAK" 'index($1, leak "/") == 1' "$FIX/git-view.txt")"
[ -n "$views" ] || fail "S1133 — the shim logged no view of the reporter's box in the Neg run, so the witness cannot judge"
extra="$(rr_view_info_extra "$LEAK" attributes)"
[ -z "$extra" ] || fail "S1133 — a view of the Neg run held more than info/exclude and info/attributes under info (the witness lists each: <git dir>:<name>): $(printf '%s\n' "$extra" | head -n 3 | tr '\n' ' ')"

expect_no_witness "S1133"
leak_dir_empty "$LEAK" "S1133"
echo "S1133: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
