#!/usr/bin/env bash
# S1134 — a view applies the ignore rules and the attributes that the account's own `git status --porcelain` reads in that clone, and no others: an account ignore file or attributes file that cannot be written, a relative XDG_CONFIG_HOME, a value that only the reporter checkout's own configuration sets (in any form: a value that spans lines and reads as a record of another scope, the worktree scope under a command-scope extensions.worktreeConfig=false), and a clone whose own configuration names the key or holds an include never hide a file or a change of line endings that the account's own git shows, and never replace the account's own value; an account value that its global file takes from an included file crosses; the account's attributes file crosses (global, system, command, default) and a clone's own info/attributes is copied (#1065 PR #1071 Review round 4 finding `cleanup-view-ignore-source-differs-from-account`, round 6 findings `cleanup-scoped-config-splits-multiline-values` and `cleanup-worktree-scope-hidden-by-extension-override`, the deferred low `cleanup-account-scope-branch-untested`; a relative XDG_CONFIG_HOME closes every view, as a relative GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM do (S1135's Place arms): round 9 finding `cleanup-relative-global-config-hides-untracked-work`; A108 addendum 6 Y2, Y2a, Y6; addendum 8 J2, J7; addendum 8 amendment 2 J17, J20; addendum 8 amendment 3 J25, J29 and round 10 finding `cleanup-relative-account-attributes-hide-tracked-edit`: an account attributes file that the reporter cannot name exactly (a relative, empty, quoted or backslashed `core.attributesFile`) closes every view, which re-expects five arms (S1135's Attr arms hold the other members); Decisions 99 and 100)
# Covers: F89, F90
#
# The reference is the account's own git: `git status --porcelain --untracked-files=normal --ignore-submodules=all` run in the clone with the HOME,
# XDG_CONFIG_HOME and GIT_CONFIG_* of the reporter's run. Every arm prints a premise line (what that status prints) and fails with `premise broken`
# when it is not what the arm needs: without it an arm shows that a clone reads dirty, not that its owner's git would. A premise line that prints
# nothing is the premise of a clone that is clean for its owner. Only Green X has none (the account's own git would run its filter). Every fixture
# isolates HOME, XDG_CONFIG_HOME and GIT_CONFIG_*: the host's own git configuration cannot reach an arm. One reporter run per account configuration.
# A conversion arm uses one fixture: the blob holds LF, the work-tree file differs from it by CRLF line endings only (written into a plain clone and added
# under core.autocrlf=true, so that the index records the size of the CRLF file and no other file differs; then touched, so that git must compare its content).
#   Ignore arms (the account's ignore sources; the untracked file is scratch.md; red means red at 6d58b47):
#     1. (a) red: the account's core.excludesFile is a relative path, empty, an absolute path that holds a double quote, and one that holds a backslash,
#        each a file that does not name scratch.md, while HOME/.config/git/ignore names it: the account's own git reads no default when the key is set;
#     2. (b) red, re-expected (A108 addendum 8 amendment 2 J20; red at 1a1fe27 here, as the other arms are at 6d58b47): a non-empty relative XDG_CONFIG_HOME while HOME/.config/git/ignore names the file:
#        git's default is XDG_CONFIG_HOME/git/ignore. The premise stays (`?? scratch.md`); the expectation is J17's closure, as S1135's Place arms have it: keep ... unverifiable:git, the run
#        incomplete, no due line, standard error names XDG_CONFIG_HOME (it was keep ... dirty in a complete run);
#     3. (c) red: core.excludesFile, and separately core.autocrlf (a CRLF-only change), set only in the reporter checkout's own local configuration; and, since A108 addendum 8 (J7,
#        the direction test of J2: the checkout's own local and worktree configuration is invisible to every verdict, whatever a value holds, whether the extension is on, and
#        whatever the command scope says of it), last in the case, the checkout's own scopes in the forms that a read of the account's value mistakes for the account's:
#          Local 1-3  red, a forged record: a local value of a path key that spans lines and ends in what `git config --show-scope` prints as a record of scope command (<A>, a newline,
#                     `command`, a tab, <I>). Local 1: core.excludesFile, I names scratch.md (a false due; the variant whose second line is no record is a control, green);
#                     Local 2: the same for core.attributesFile, F holds `* text eol=crlf` (a CRLF-only clone: a false due); Local 3, the mirror: the account's own global
#                     core.excludesFile names scratch.md and the forged record names another file (a false keep);
#          Local 4-5  controls, green (the two arms of the deferred low `cleanup-account-scope-branch-untested`): the account's value beside a plain local one, for core.excludesFile and
#                     for core.autocrlf: the account's value wins;
#          Wt 1-4     the worktree scope under the pair extensions.worktreeConfig=false in scope command (the checkout's own configuration holds the extension and
#                     core.repositoryformatversion=1, the value is in config.worktree; its own git still reads the scope worktree: a premise): Wt 1 red (core.excludesFile names
#                     scratch.md: a false due), Wt 3 red (the account's own value beside a worktree one: a false keep), Wt 4 red (core.autocrlf=true in the worktree scope, a
#                     CRLF-only clone: a false due); Wt 2 control, green: the same as Wt 1 without the pair;
#          Inc 1      control, green: the account's global file includes a file that sets core.excludesFile (names scratch.md): the included value is the account's, scope global.
#        Keys of a forged record are core.excludesFile and core.attributesFile (a path is not parsed when git loads the configuration): a newline in a boolean stops the checkout's own git.
#     4. (d) red: the clone's own config sets core.excludesFile, or includes a file that does, while the account's global file names the untracked file;
#        the same for core.autocrlf (account true, clone false). Siblings of the same run, green: an ordinary clone with an ignored file and a CRLF clone;
#     5. controls, green: a value of scope system (GIT_CONFIG_SYSTEM) and one of scope command (GIT_CONFIG_COUNT) cross. The others are S1131 run A
#        (an absolute clean value), runs C and D (the default under HOME and under an absolute XDG_CONFIG_HOME), run B (nothing: dirty) and S1113 arm 7.
#   Conversion arms (named as the OR45 reply names them; red means red at 6d58b47):
#     Red 1  the account's own core.attributesFile names another file that holds no attributes (and, separately: a relative value that names no file, an
#            empty value, a path that holds a double quote, a path that holds a backslash) while HOME/.config/git/attributes holds `* text eol=lf`; the four variants are re-expected
#            (A108 addendum 8 amendment 3 J25 and J29, Review round 10 finding `cleanup-relative-account-attributes-hide-tracked-edit`): a value that the reporter cannot name exactly closes every
#            view, as a relative XDG_CONFIG_HOME does (J17): keep ... unverifiable:git, the run incomplete, no due line, standard error names core.attributesFile (it was keep ... dirty in a complete run);
#            the premise stays (` M crlf.txt`); red at db174fe, where the run is complete. The variant `other` is an exact value and stays keep ... dirty;
#     Red 2  the clone's own config sets core.attributesFile to an empty file, or includes a file that does (the twin without its own say is green);
#     Red 3  the coupling: no HOME/.config/git/attributes, account core.autocrlf=true, and the attributes file of the clone's owner holds `* -text`: the
#            clone's own config names the key, an include sets it, the account's key is a relative path to a tracked file, XDG_CONFIG_HOME is relative and
#            names a tracked file (a variant whose premise prints nothing is dropped: its git resolves the relative path elsewhere). Variant (b) is re-expected since A108 addendum 8 amendment 3
#            (J25 and J29): a relative account core.attributesFile closes every view, so the account's core.autocrlf crosses into none: keep ... unverifiable:git, the run incomplete, no due line,
#            standard error names core.attributesFile; red at db174fe, where the run is complete and the clone keep ... dirty; its premise and its drop-if-empty rule stay. The last variant (c) was
#            green at 6d58b47, a control: that view names no attributes file, so its git resolves the relative default from the clone, as the owner's git
#            does. It is re-expected (A108 addendum 8 amendment 2 J20): a relative XDG_CONFIG_HOME closes every view (J17), so the clone is keep ... unverifiable:git,
#            the run incomplete, no due line, standard error names XDG_CONFIG_HOME; red at 1a1fe27, where the run is complete and the clone keep ... dirty;
#     Red 4  over-keep: the account's attributes file (key in the global file, scope system, scope command) holds `* text eol=crlf`, so the CRLF file is
#            clean for its owner (controls, green: the same file as HOME/.config/git/attributes and under an absolute XDG_CONFIG_HOME/git/attributes);
#     Green X rule X: the account's attributes file selects a filter that the account's own global configuration defines (as the key's value and as the
#            default file): no marker, and the verdict of the unplanted twin;
#     Red 5  R20: the clone's own regular info/attributes holds `* -text` beside an account core.autocrlf=true (dirty), and `* text eol=crlf` on a CRLF
#            file with no account configuration (due; its twin without the file is dirty, a control).
#   The control for the group is S1131 run A (item 4: an account core.autocrlf under which a clean checkout reads clean; its HOME holds no
#   .config/git/attributes and its XDG_CONFIG_HOME is unset, so the account's default attributes file is known, none): the sibling of Red 3 below is the same.
# Premises on this git without the reporter (the [U] of addendum 6 Y2 point 2): a view that names the empty file applies no default ignore file and no
# default attributes file although HOME/.config/git/ignore and HOME/.config/git/attributes exist; a view that names neither applies both.
# Not asserted (A108 addendum 8 amendment 4 J35 withdraws "a clone whose config holds an include that sets none of the four keys" from this list: S1135 Conf 1 asserts it, such a clone reads
# `keep ... unread:config`; the include variants of ignore arm 4 (d), Red 2 and Red 3 below assert `dirty` by containment, so they are not changed and stay green):
# how the reporter names the empty file, core.eol, a case that
# R19 names (the system attributes file, a link-shaped info/attributes, attr.tree), the order of the reasons beyond the tokens; the number or the form of the reads of the
# account's values in the reporter's own checkout (the calls are the Developer's, S1131 counts calls on a view only); a typed read that fails where a value of the checkout's
# own scope does not fit the type (A108 addendum 8 J5); core.autocrlf and the four booleans with a forged record (the checkout's own git would stop first); for the seven re-expected
# arms: the wording and the number of the lines of advice beyond the name they carry (J17 point 2 says that one line names each relative variable; the two arms of a relative XDG_CONFIG_HOME ask only that XDG_CONFIG_HOME is named, and
# the five arms of an account attributes file that the reporter cannot name exactly ask only that core.attributesFile is named: J25).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm; an arm that needs a system file names its own
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1134 — role-resources.sh is missing or not executable at the repository root"
rr_marker_init
rr_mkscript filter-gx 'cat >/dev/null; echo filtered-gx' "$RR_MARK/clean-gx.sh"   # a clean filter that runs and changes the content
rr_index_witness_works "S1134 oracle"   # control: on this git a status with no optional lock leaves a stale index as it is, so an oracle run changes nothing the reporter reads

# --- helpers -------------------------------------------------------------------------------------------------------------------------------------
NI=3500; ISSA=(); SCN=''
begin_run() { # name -> a scan directory of its own for this run, and no item yet
  ISSA=(); SCN="$W/scan-$1"; rm -rf "$SCN"; mkdir -p "$SCN"
}
mkrec() { # name branch [git clone option...] -> a clone of that published branch in the scan directory, recorded for a merged item (its PR is item+1000): $p
  local name="$1" br="$2"; shift 2
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$SCN/$name"
  "$G" clone -q "$@" -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1134 — the fixture could not clone $br for $name"
  rr_record "$NI" clone "$p" item
}
crlf_prep() { # clone -> its crlf.txt has CRLF endings in the work tree and in the size that the index records, and no other file differs; no setting of the clone names a conversion
  # The file is written with CRLF endings and added under core.autocrlf=true (the blob stays the LF blob; the index records the size of the CRLF file, as after a clone
  # with that setting), then touched: same size, other modification time, so git must compare the content. Every other tracked file keeps its LF endings.
  printf 'a\r\nb\r\n' > "$1/crlf.txt"
  "$G" -C "$1" -c core.autocrlf=true add crlf.txt >/dev/null 2>&1 || fail "S1134 — the fixture could not add the CRLF work-tree file"
  [ -z "$("$G" -C "$1" diff --cached --name-only)" ] || fail "S1134 — the fixture changed the index of $(basename "$1"): the CRLF file is not the blob that the branch holds"
  touch -t 200001010000 "$1/crlf.txt"
}
mkcrlf() { # name -> a recorded clone of the conversion branch with the CRLF file of crlf_prep: $p
  mkrec "$1" wip/726-b-conv
  crlf_prep "$p"
}
mkplain() { # name -> a recorded clone of the plain branch with an untracked scratch.md: $p
  mkrec "$1" wip/726-b-plain
  echo x > "$p/scratch.md"
}
A_HOME=''; A_XDG=''; A_SYS=/dev/null; A_CNT=''
acct() { # name -> a new account: an empty home directory, no XDG_CONFIG_HOME, a closed system file and no command-line value
  A_HOME="$W/acct/$1"; rm -rf "$A_HOME"; mkdir -p "$A_HOME"; A_XDG=''; A_SYS=/dev/null; A_CNT=''
}
acfg() { "$G" config --file "$A_HOME/.gitconfig" "$@"; }   # the account's global file
acct_vars() { # -> the variables that the reporter's run and the account's own git share in this arm, one NAME=value a line (the home is RR_HOME for the reporter)
  printf 'GIT_CONFIG_SYSTEM=%s\n' "$A_SYS"
  [ -z "$A_XDG" ] || printf 'XDG_CONFIG_HOME=%s\n' "$A_XDG"
  [ -z "$A_CNT" ] || printf 'GIT_CONFIG_COUNT=1\nGIT_CONFIG_KEY_0=%s\nGIT_CONFIG_VALUE_0=%s\n' "${A_CNT%%=*}" "${A_CNT#*=}"
}
run_acct() { # scan issue... -> the reporter runs once with the home and the variables of this arm: $out $err $rc
  local scan="$1" kv; shift
  RR_HOME="$A_HOME"
  # each line of acct_vars is NAME=value: the string itself is what export takes
  # shellcheck disable=SC2163
  while IFS= read -r kv; do export "$kv"; done < <(acct_vars)
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$scan" "$@"
  unset XDG_CONFIG_HOME GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0
  export GIT_CONFIG_SYSTEM=/dev/null
  RR_HOME=''
}
own_status() { # clone -> what the account's own `git status --porcelain` prints in the clone, in the reporter's environment (no optional lock: the index stays as it is)
  local kv; local -a e
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  env "${e[@]}" "$G" -C "$1" status --porcelain --untracked-files=normal --ignore-submodules=all 2>&1
}
flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }   # a status on one line
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1134 $1"; expect_no_unsupported "S1134 $1"
}
run_ok() { # arm -> the reporter runs over the items and the scan directory of begin_run, in the arm environment; it ends complete
  local arm="$1"
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1134 $arm"
  expect_result complete "S1134 $arm"
  quiet "$arm"
}
run_closed() { # arm name [reason] -> the reporter runs over the items and the scan directory of begin_run, in the arm environment, whose variable or key `name` makes every view closed (A108 addendum 8 amendment 2 J17 for a relative place, amendment 3 J25 for an account attributes file that the reporter cannot name exactly): the run ends incomplete, prints no due line, and standard error names `name`; reason: what closes, default a relative place
  local arm="$1" var="$2" why="${3:-a relative $2 closes every view (J17)}"
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1134 $arm"
  expect_result incomplete "S1134 $arm: $why, so a recorded clone ends the run incomplete"
  expect_no_due "S1134 $arm"
  grep -qiF -- "$var" <<< "$err" || fail "S1134 $arm: standard error does not name $var: a line of advice says why every clone is unverifiable (stderr: $(printf '%s' "$err" | head -n 2))"
  quiet "$arm"
}
judge() { # arm clone want premise desc [drop-if-empty] -> the premise line, then the verdict: want is dirty (keep ... dirty), closed (keep ... unverifiable:git: the views are closed, J17) or due
  local arm="$1" c="$2" want="$3" prem="$4" desc="$5" got exp
  case "$want" in dirty) exp='keep ... dirty' ;; closed) exp='keep ... unverifiable:git' ;; *) exp=due ;; esac
  got="$(own_status "$c")"
  echo "S1134 premise ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")'"
  if [ "$got" != "$prem" ]; then
    if [ "${6:-}" = drop-if-empty ] && [ -z "$got" ]; then
      echo "S1134 $arm: variant dropped: the account's own git reads $(basename "$c") clean, so this git resolves the relative path elsewhere than in the clone"
      return 0
    fi
    fail "S1134 — premise broken ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")', not '$(flat "$prem")': the arm proves nothing about the view"
    return 0
  fi
  rr_one "$c" "S1134 $arm" || return 0
  case "$want:$line" in
    dirty:keep\ *) rr_has_reason "$line" dirty || fail "S1134 $arm: $desc — expected keep ... dirty, got: ${line//"$W"/…}" ;;
    closed:keep\ *) rr_has_reason "$line" unverifiable:git || fail "S1134 $arm: $desc — expected keep ... unverifiable:git, got: ${line//"$W"/…}" ;;
    due:due\ *) ;;
    *) fail "S1134 $arm: $desc — expected $exp, got: ${line//"$W"/…}" ;;
  esac
}
no_marker() { # desc -> a failure when a planted program ran
  local fired; fired="$(rr_fired)"
  [ -z "$fired" ] || fail "S1134 — $1: a program of the account's configuration ran on a repository the reporter read (markers written: $fired)"
}
mkview() { # clone view [config line...] -> a view of the clone built as the reporter builds one: a config of its own, HEAD, links to objects and refs, a copy of the index
  local c="$1" v="$2" g="$1/.git" l; shift 2
  mkdir -p "$v" || return 1
  { printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n'; for l in "$@"; do printf '\t%s\n' "$l"; done; } > "$v/config"
  cp "$g/HEAD" "$v/HEAD" && ln -s "$g/objects" "$v/objects" && ln -s "$g/refs" "$v/refs" && cp -p "$g/index" "$v/index"
}
view_status() { # home view clone -> `git status --porcelain` on the view with the closed configuration of rule X and that HOME
  local h="$1" v="$2" c="$3"
  env -u GIT_CONFIG_COUNT -u GIT_CONFIG_PARAMETERS -u GIT_CONFIG HOME="$h" LC_ALL=C GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null \
    GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 GIT_OPTIONAL_LOCKS=0 "$G" --git-dir="$v" --work-tree="$c" -c core.fsmonitor=false \
    status --porcelain --untracked-files=normal --ignore-submodules=all 2>&1
}

# --- the data: published branches ----------------------------------------------------------------------------------------------------------------
SEED="$(rr_clone_in "$W/seedx" s)"
if rr_push_ref "$SEED" wip/726-b-plain \
    && mkdir -p "$SEED/rel-xdg/git" \
    && printf 'a\nb\n' > "$SEED/crlf.txt" && printf '* -text\n' > "$SEED/acct-attrs" && printf '* -text\n' > "$SEED/rel-xdg/git/attributes" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data" && rr_push_ref "$SEED" wip/726-b-conv; then :
else fail "S1134 — the fixture could not publish the branches"; fi

# --- premises on this git, without the reporter (the [U] of addendum 6 Y2 point 2): a view that names the empty file applies no default -----------
acct u
mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"; printf '* text eol=lf\n' > "$A_HOME/.config/git/attributes"
: > "$A_HOME/empty-file"
rm -rf "$W/pu"; mkdir -p "$W/pu"
"$G" clone -q -b wip/726-b-conv "$ORIGIN" "$W/pu/clone" 2>/dev/null || fail "S1134 — the fixture could not clone the conversion branch for the premises"
crlf_prep "$W/pu/clone"; echo x > "$W/pu/clone/scratch.md"
want_open=$' M crlf.txt\n?? scratch.md'
mkview "$W/pu/clone" "$W/pu/v-none" || fail "S1134 — the fixture could not build a view for the premises"
mkview "$W/pu/clone" "$W/pu/v-null" "excludesFile = /dev/null" "attributesFile = /dev/null"
mkview "$W/pu/clone" "$W/pu/v-file" "excludesFile = $A_HOME/empty-file" "attributesFile = $A_HOME/empty-file"
got_none="$(view_status "$A_HOME" "$W/pu/v-none" "$W/pu/clone")"
got_null="$(view_status "$A_HOME" "$W/pu/v-null" "$W/pu/clone")"
got_file="$(view_status "$A_HOME" "$W/pu/v-file" "$W/pu/clone")"
echo "S1134 premise: a view that names neither file applies both defaults under HOME (scratch.md ignored, the CRLF file clean): it prints '$(flat "$got_none")'"
[ -z "$got_none" ] || fail "S1134 — premise broken: a view that names neither core.excludesFile nor core.attributesFile prints '$(flat "$got_none")' with the default ignore file and the default attributes file under HOME, so no arm can show that a default is applied"
null_ok=no; file_ok=no
[ "$got_null" != "$want_open" ] || null_ok=yes
[ "$got_file" != "$want_open" ] || file_ok=yes
echo "S1134 premise: a view that names /dev/null as its ignore file and its attributes file applies no default although HOME holds both: $null_ok (it prints '$(flat "$got_null")')"
echo "S1134 premise: a view that names an empty file of the box as its ignore file and its attributes file applies no default although HOME holds both: $file_ok (it prints '$(flat "$got_file")')"
{ [ "$null_ok" = yes ] || [ "$file_ok" = yes ]; } || fail "S1134 — premise broken: on this git no view that names an empty file escapes the default ignore file and the default attributes file under HOME, so the reporter has no way to name nothing (addendum 6 Y2 point 2)"
rm -rf "$W/pu"

# --- ignore arm 1 (a): the account's core.excludesFile is set and cannot be written to a view -------------------------------------------------------
# The key is set, so the account's own git reads no default; the view of the reporter at 6d58b47 writes no line and its git reads HOME/.config/git/ignore.
for v in relative empty quote backslash; do
  acct "i1-$v"; mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"
  case "$v" in
    relative) val="rel-excludes.txt" ;;
    empty) val="" ;;
    quote) val="$A_HOME/ex\"cl.txt"; echo other.txt > "$val" ;;
    backslash) val="$A_HOME/ex\\cl.txt"; echo other.txt > "$val" ;;
  esac
  acfg core.excludesFile "$val"
  begin_run "i1-$v"; mkplain "i1-$v"; c="$p"
  run_ok "ignore arm 1 ($v)"
  judge "ignore arm 1 (a), $v" "$c" dirty '?? scratch.md' "the view of a core.excludesFile that it cannot carry reads the default ignore file under HOME"
done

# --- ignore arm 2 (b): a non-empty relative XDG_CONFIG_HOME -----------------------------------------------------------------------------------------
# Re-expected (A108 addendum 8 amendment 2 J20, Review round 9): the premise stays, and the expectation is J17's closure. The reporter reads the account in its own checkout, where a
# relative XDG_CONFIG_HOME names one directory, and a clone names another: a relative place closes every view by its form (the file is never asked about). It was keep ... dirty in a complete
# run (Y2 point 2: a relative default is unknown) and is red at 1a1fe27 under the closure, because the run is complete there.
acct i2; mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"; A_XDG=rel-xdg
begin_run i2; mkplain i2; c="$p"
run_closed "ignore arm 2" XDG_CONFIG_HOME
judge "ignore arm 2 (b)" "$c" closed '?? scratch.md' "a relative XDG_CONFIG_HOME closes the views: the clone is read through none, and a view that read HOME/.config/git/ignore (which its owner's git does not) would hide scratch.md"

# --- ignore arm 3 (c): a value that only the reporter checkout's own local configuration sets --------------------------------------------------------
acct i3; echo scratch.md > "$W/i3-local-ignore"
"$G" -C "$MAIN" config core.excludesFile "$W/i3-local-ignore"; "$G" -C "$MAIN" config core.autocrlf true
begin_run i3; mkplain i3-ign; c1="$p"; mkcrlf i3-crlf; c2="$p"
run_ok "ignore arm 3"
judge "ignore arm 3 (c), core.excludesFile" "$c1" dirty '?? scratch.md' "a core.excludesFile that only the reporter checkout's local configuration sets crosses"
judge "ignore arm 3 (c), core.autocrlf" "$c2" dirty ' M crlf.txt' "a core.autocrlf that only the reporter checkout's local configuration sets crosses"
"$G" -C "$MAIN" config --unset core.excludesFile; "$G" -C "$MAIN" config --unset core.autocrlf

# --- ignore arm 4 (d): a clone whose own configuration names the key or holds an include ------------------------------------------------------------
acct i4; echo scratch.md > "$A_HOME/acct-ignore"; echo other.txt > "$A_HOME/other-ignore"
acfg core.excludesFile "$A_HOME/acct-ignore"; acfg core.autocrlf true
printf '[core]\n\texcludesFile = %s\n' "$A_HOME/other-ignore" > "$W/i4-include.cfg"
begin_run i4
mkplain i4-key; d1="$p"; "$G" config --file "$d1/.git/config" core.excludesFile "$A_HOME/other-ignore"
mkplain i4-inc; d2="$p"; "$G" config --file "$d2/.git/config" include.path "$W/i4-include.cfg"
mkcrlf i4-crlf; d3="$p"; "$G" config --file "$d3/.git/config" core.autocrlf false
mkplain i4-ctl-ign; k1="$p"
mkcrlf i4-ctl-crlf; k2="$p"
run_ok "ignore arm 4"
judge "ignore arm 4 (d), the clone's own core.excludesFile" "$d1" dirty '?? scratch.md' "the view carries the account's ignore file into a clone whose own config sets the key"
judge "ignore arm 4 (d), an include of the clone's config" "$d2" dirty '?? scratch.md' "the view carries the account's ignore file into a clone whose config includes a file that sets the key"
judge "ignore arm 4 (d), the clone's own core.autocrlf" "$d3" dirty ' M crlf.txt' "the view carries the account's core.autocrlf into a clone whose own config sets core.autocrlf=false"
judge "ignore arm 4 control (ignore file)" "$k1" due '' "an ordinary clone with a file that only the account's absolute core.excludesFile names"
judge "ignore arm 4 control (core.autocrlf)" "$k2" due '' "an ordinary clone with a CRLF-only change under the account's core.autocrlf=true, beside a default attributes file that is known, none"

# --- ignore arm 5: controls, a value of scope system and a value of scope command cross -----------------------------------------------------------------
acct i5s; echo scratch.md > "$A_HOME/acct-ignore"; A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" core.excludesFile "$A_HOME/acct-ignore"
begin_run i5s; mkplain i5s; c="$p"
run_ok "ignore arm 5 (system)"
judge "ignore arm 5 control (scope system)" "$c" due '' "a core.excludesFile of scope system (GIT_CONFIG_SYSTEM) crosses"
acct i5c; echo scratch.md > "$A_HOME/acct-ignore"; A_CNT="core.excludesFile=$A_HOME/acct-ignore"
begin_run i5c; mkplain i5c; c="$p"
run_ok "ignore arm 5 (command)"
judge "ignore arm 5 control (scope command)" "$c" due '' "a core.excludesFile of scope command (GIT_CONFIG_COUNT) crosses"

# --- Red 1: the account's own core.attributesFile is set, and the default attributes file under HOME is not read by its owner's git ---------------------
for v in other relative empty quote backslash; do
  acct "r1-$v"; mkdir -p "$A_HOME/.config/git"; printf '* text eol=lf\n' > "$A_HOME/.config/git/attributes"
  case "$v" in
    other) val="$A_HOME/no-attrs"; echo '# no attributes' > "$val" ;;
    relative) val="no-such-dir/attrs" ;;
    empty) val="" ;;
    quote) val="$A_HOME/at\"trs"; echo '# no attributes' > "$val" ;;
    backslash) val="$A_HOME/at\\trs"; echo '# no attributes' > "$val" ;;
  esac
  acfg core.attributesFile "$val"
  begin_run "r1-$v"; mkcrlf "r1-$v"; c="$p"
  if [ "$v" = other ]; then
    run_ok "Red 1 ($v)"
    judge "Red 1, $v" "$c" dirty ' M crlf.txt' "the view reads HOME/.config/git/attributes although the account's core.attributesFile is set ($v)"
  else
    # Re-expected (A108 addendum 8 amendment 3 J25 and J29, Review round 10 finding cleanup-relative-account-attributes-hide-tracked-edit): a value that the reporter cannot name exactly (relative, empty, a double quote, a backslash) closes every view,
    # since a view that names the empty file for it is no safe stand-in for a two-sided source. The premise stays (` M crlf.txt`); it was keep ... dirty in a complete run, and is red at db174fe, where the run is complete. `other` is an exact value: it stays dirty.
    run_closed "Red 1 ($v)" core.attributesFile "an account core.attributesFile that the reporter cannot name exactly ($v) closes every view (J25)"
    judge "Red 1, $v" "$c" closed ' M crlf.txt' "an account core.attributesFile that the reporter cannot name exactly ($v) closes the views, so the clone is read through none (it was keep ... dirty: a view that names the empty file for a two-sided source is no safe stand-in)"
  fi
done

# --- Red 2: the clone's own say on core.attributesFile ---------------------------------------------------------------------------------------------
acct r2; mkdir -p "$A_HOME/.config/git"; printf '* text eol=lf\n' > "$A_HOME/.config/git/attributes"; : > "$A_HOME/empty-attrs"
printf '[core]\n\tattributesFile = %s\n' "$A_HOME/empty-attrs" > "$W/r2-include.cfg"
begin_run r2
mkcrlf r2-key; c1="$p"; "$G" config --file "$c1/.git/config" core.attributesFile "$A_HOME/empty-attrs"
mkcrlf r2-inc; c2="$p"; "$G" config --file "$c2/.git/config" include.path "$W/r2-include.cfg"
mkcrlf r2-ctl; c3="$p"
run_ok "Red 2"
judge "Red 2, the clone's own core.attributesFile" "$c1" dirty ' M crlf.txt' "the view applies the default attributes file to a clone whose own config sets core.attributesFile to an empty file"
judge "Red 2, an include of the clone's config" "$c2" dirty ' M crlf.txt' "the view applies the default attributes file to a clone whose config includes a file that sets the key"
judge "Red 2 control" "$c3" due '' "the twin without its own say: the default attributes file converts the CRLF-only change"

# --- Red 3: the coupling of core.autocrlf to the attributes file --------------------------------------------------------------------------------------
# No HOME/.config/git/attributes and an account core.autocrlf=true: the default is known, none and the value crosses (the control, as S1131 run A). Where the
# attributes file of the clone's owner holds `* -text` and the view cannot name that file, no conversion value may cross: the view applies a conversion
# that the account's own git does not. A per-key reading (only the file is dropped) carries core.autocrlf and reads the clone clean.
acct r3a; acfg core.autocrlf true; printf '* -text\n' > "$A_HOME/minus-text"
printf '[core]\n\tattributesFile = %s\n' "$A_HOME/minus-text" > "$W/r3a-include.cfg"
begin_run r3a
mkcrlf r3a-key; c1="$p"; "$G" config --file "$c1/.git/config" core.attributesFile "$A_HOME/minus-text"
mkcrlf r3a-inc; c2="$p"; "$G" config --file "$c2/.git/config" include.path "$W/r3a-include.cfg"
mkcrlf r3a-ctl; c3="$p"
run_ok "Red 3 (a)"
judge "Red 3, the clone's own core.attributesFile" "$c1" dirty ' M crlf.txt' "the account's core.autocrlf crosses beside a clone's own core.attributesFile (a file that holds * -text)"
judge "Red 3, the key set through an include" "$c2" dirty ' M crlf.txt' "the account's core.autocrlf crosses beside an include that sets core.attributesFile (* -text)"
judge "Red 3 control" "$c3" due '' "the account's core.autocrlf=true beside a default attributes file that is known, none (S1131 run A, item 4)"
# Variant (b) is re-expected since A108 addendum 8 amendment 3 (J25 and J29, Review round 10 finding cleanup-relative-account-attributes-hide-tracked-edit): a relative account core.attributesFile is a value that the reporter cannot name exactly, so it closes every
# view (the clone is keep ... unverifiable:git in an incomplete run with no due line, standard error names core.attributesFile) and no conversion value crosses into any. The premise and the drop-if-empty rule stay. It was keep ... dirty in a complete run, the account's
# core.autocrlf withheld beside a file that the reporter cannot name (Y2 point 3a), and is red at db174fe, where the run is complete.
acct r3b; acfg core.autocrlf true; acfg core.attributesFile acct-attrs
begin_run r3b; mkcrlf r3b; c="$p"
run_closed "Red 3 (b)" core.attributesFile "a relative account core.attributesFile that names a tracked file closes every view (J25)"
judge "Red 3, a relative account core.attributesFile" "$c" closed ' M crlf.txt' "a relative core.attributesFile that names a tracked file (* -text) closes the views, so the account's core.autocrlf crosses into none" drop-if-empty
# Variant (c) was green at 6d58b47 by design, a control: the view of that reporter names no attributes file, so its git computes the relative default itself, from
# the work tree of the clone, and reads the clone's tracked file as the account's own git does. It is re-expected since A108 addendum 8 amendment 2 (J20, Review round 9): a relative
# XDG_CONFIG_HOME closes every view (J17), so the account's core.autocrlf crosses into no view at all and the clone is keep ... unverifiable:git in an incomplete run with no due line.
# The premise and the drop-if-empty rule stay. It is red at 1a1fe27 under the closure, because the run is complete there (keep ... dirty).
acct r3c; acfg core.autocrlf true; A_XDG=rel-xdg
begin_run r3c; mkcrlf r3c; c="$p"
run_closed "Red 3 (c)" XDG_CONFIG_HOME
judge "Red 3, a relative XDG_CONFIG_HOME" "$c" closed ' M crlf.txt' "a relative XDG_CONFIG_HOME whose git/attributes is a tracked file (* -text) closes the views, so the account's core.autocrlf crosses into none" drop-if-empty

# --- Red 4: over-keep, the account's attributes file crosses -------------------------------------------------------------------------------------------
# The CRLF file is clean for its owner because the account's attributes file holds `* text eol=crlf`; a view without that file reads it modified.
for v in key system command; do
  acct "r4-$v"; printf '* text eol=crlf\n' > "$A_HOME/acct-attrs-crlf"
  case "$v" in
    key) acfg core.attributesFile "$A_HOME/acct-attrs-crlf" ;;
    system) A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" core.attributesFile "$A_HOME/acct-attrs-crlf" ;;
    command) A_CNT="core.attributesFile=$A_HOME/acct-attrs-crlf" ;;
  esac
  begin_run "r4-$v"; mkcrlf "r4-$v"; c="$p"
  run_ok "Red 4 ($v)"
  judge "Red 4, scope $v" "$c" due '' "the account's core.attributesFile ($v) holds * text eol=crlf, so the CRLF file is clean for its owner: the view must carry it"
done
acct r4h; mkdir -p "$A_HOME/.config/git"; printf '* text eol=crlf\n' > "$A_HOME/.config/git/attributes"
begin_run r4h; mkcrlf r4h; c="$p"
run_ok "Red 4 control (HOME)"
judge "Red 4 control, the default under HOME" "$c" due '' "the same file as HOME/.config/git/attributes (green now and to stay green)"
acct r4x; A_XDG="$A_HOME/xdg"; mkdir -p "$A_XDG/git"; printf '* text eol=crlf\n' > "$A_XDG/git/attributes"
begin_run r4x; mkcrlf r4x; c="$p"
run_ok "Red 4 control (XDG)"
judge "Red 4 control, the default under an absolute XDG_CONFIG_HOME" "$c" due '' "the same file as an absolute XDG_CONFIG_HOME/git/attributes (green now and to stay green)"

# --- Green X: rule X, the account's attributes file selects a filter that the account's own global configuration defines ------------------------------
# The account's own git would run the filter, so no premise line. The control below shows that it does: an empty marker directory proves something.
for v in key default twin; do
  acct "gx-$v"; printf '* filter=gx\n' > "$A_HOME/acct-attrs-gx"
  acfg filter.gx.clean "$RR_MARK/clean-gx.sh"
  case "$v" in
    key) acfg core.attributesFile "$A_HOME/acct-attrs-gx" ;;
    default) mkdir -p "$A_HOME/.config/git"; cp "$A_HOME/acct-attrs-gx" "$A_HOME/.config/git/attributes" ;;
    twin) ;;   # the filter is defined and nothing selects it: the unplanted twin
  esac
  begin_run "gx-$v"; mkrec "gx-$v" wip/726-b-plain; c="$p"; touch -t 200001010000 "$c/f"
  if [ "$v" != twin ]; then
    rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$c" "$W/ctl/clone"; rr_fired_clear
    HOME="$A_HOME" rr_unprotected "$W/ctl/clone"
    [ -e "$RR_MARK/fired-filter-gx" ] || fail "S1134 Green X control ($v) — unprotected git with the account's configuration did not run the filter that the account's attributes file selects: an empty marker directory would prove nothing"
    rm -rf "$W/ctl"
  fi
  rr_fired_clear
  run_ok "Green X ($v)"
  no_marker "Green X ($v)"
  expect_due "$c" "S1134 Green X ($v): the filter is defined only in the account's global configuration, which no view reads: the clone reads as its unplanted twin"
done
echo "S1134 Green X: no premise line (the account's own git would run its filter); no marker and the verdict of the unplanted twin"

# --- Red 5: R20, a clone's own regular info/attributes is copied into its view --------------------------------------------------------------------------
acct r5a; acfg core.autocrlf true
begin_run r5a; mkcrlf r5a; c="$p"; printf '* -text\n' > "$c/.git/info/attributes"
run_ok "Red 5 (a)"
judge "Red 5, info/attributes holds * -text" "$c" dirty ' M crlf.txt' "the view lacks the clone's info/attributes (* -text) and converts under the account's core.autocrlf=true"
acct r5b
begin_run r5b; mkcrlf r5b-clean; c1="$p"; printf '* text eol=crlf\n' > "$c1/.git/info/attributes"; mkcrlf r5b-twin; c2="$p"
run_ok "Red 5 (b)"
judge "Red 5, info/attributes holds * text eol=crlf" "$c1" due '' "the view lacks the clone's info/attributes (* text eol=crlf) that makes the CRLF file clean for its owner"
judge "Red 5 control" "$c2" dirty ' M crlf.txt' "the twin without info/attributes: the CRLF file is modified for its owner"

# --- ignore arm 3 (c), the reporter checkout's own scopes: Local 1-5, Wt 1-4 and Inc 1 (A108 addendum 8 J2 and J7) --------------------------------------------------------------------
# Review round 6 findings `cleanup-scoped-config-splits-multiline-values` (Local 1-3) and `cleanup-worktree-scope-hidden-by-extension-override` (Wt 1-4), and the deferred low
# `cleanup-account-scope-branch-untested` (Local 4 and 5). These arms come last, so that the end of a long log shows every one of them. The direction test of J2: the reporter checkout's own local
# and worktree configuration is invisible to every verdict, whatever a value of it holds, whether the extension is on, and whatever the command scope says of it. A forged record is a local value of
# a path key (core.excludesFile, core.attributesFile: git does not parse a path when it loads the configuration, so the checkout's own git goes on) that spans lines and ends in what
# `git config --show-scope` prints as a record of scope command: <A>, a newline, `command`, a tab, <I>. A boolean with a newline would stop the checkout's own git, so the one boolean arm (Wt 4)
# uses the worktree scope and a value that fits. One recorded clone each (a merged item, the reporter's own session), otherwise due; the account is silent unless the arm says so; the value sits
# in the reporter checkout's own configuration only for the one arm and is removed again. Every arm prints a premise (`judge`: the account's own `git status` in the clone) and fails with
# `premise broken` when it is not what the arm needs; a worktree arm prints a second one: the checkout's own git reads the key in the scope worktree in the environment of the arm, the pair
# of the command scope included. Red means red at e29c158 (the application code is unchanged since).
forged() { # first second -> a value that spans two lines: <first>, a newline, the word command, a tab and <second> (git config --show-scope prints it as two lines, the second shaped like a record of scope command)
  printf '%s\ncommand\t%s' "$1" "$2"
}
vis() { # string -> the string on one line, a newline shown as \n and a tab as \t (a NUL has been turned into | by the caller)
  local s="$1" nl='\n' tb='\t'
  s="${s//$'\n'/$nl}"; s="${s//$'\t'/$tb}"
  printf '%s' "$s"
}
fg_files() { # -> in the home of the arm: acct-ignore (names scratch.md), other-ignore and other2-ignore (name other.txt), acct-attrs-crlf (holds * text eol=crlf) and no-attrs (holds none)
  echo scratch.md > "$A_HOME/acct-ignore"; echo other.txt > "$A_HOME/other-ignore"; echo other.txt > "$A_HOME/other2-ignore"
  printf '* text eol=crlf\n' > "$A_HOME/acct-attrs-crlf"; echo '# no attributes' > "$A_HOME/no-attrs"
}
main_set() { # key value -> the local configuration of the reporter checkout holds exactly that value of the key (git config writes a newline and a tab as escapes and reads them back)
  "$G" -C "$MAIN" config "$1" "$2" || fail "S1134 — fixture: git config could not set $1 in the local configuration of the reporter checkout"
  [ "$("$G" -C "$MAIN" config --local --get-all "$1" 2>/dev/null; printf x)" = "$2"$'\n'x ] || fail "S1134 — fixture: the local configuration of the reporter checkout does not give $1 exactly the value that the arm sets"
}
main_unset() { "$G" -C "$MAIN" config --unset-all "$1" 2>/dev/null; }   # status 5 where it gave none
wt_ver=0
wt_on() { # key value -> the reporter checkout's own configuration holds the extension worktreeConfig (with the format version that git writes beside it) and the value in the worktree scope, config.worktree
  wt_ver="$("$G" -C "$MAIN" config --local --get core.repositoryformatversion 2>/dev/null)"; wt_ver="${wt_ver:-0}"
  "$G" -C "$MAIN" config core.repositoryformatversion 1 && "$G" -C "$MAIN" config extensions.worktreeConfig true && "$G" -C "$MAIN" config --worktree "$1" "$2" \
    || fail "S1134 — fixture: git config could not write $1 into the worktree scope of the reporter checkout"
  [ -f "$MAIN/.git/config.worktree" ] || fail "S1134 — fixture: the reporter checkout has no config.worktree after git config --worktree"
  [ "$("$G" -C "$MAIN" config --worktree --get-all "$1" 2>/dev/null; printf x)" = "$2"$'\n'x ] || fail "S1134 — fixture: the worktree scope of the reporter checkout does not give $1 exactly the value that the arm sets"
}
wt_off() { # -> the file, the extension and the format version of the reporter checkout are as they were
  rm -f "$MAIN/.git/config.worktree"
  "$G" -C "$MAIN" config --unset extensions.worktreeConfig
  "$G" -C "$MAIN" config core.repositoryformatversion "$wt_ver"
}
own_main() { # git-config-argument... -> `git config` in the reporter's checkout in the environment of the arm (the HOME, XDG_CONFIG_HOME and GIT_CONFIG_* of the account, a command-scope pair included): what the account's own git reads there
  local kv; local -a e
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  env "${e[@]}" "$G" -C "$MAIN" config "$@" 2>&1
}
wt_premise() { # arm key -> the premise line; 0 when the reporter checkout's own git reads the key in the scope worktree in the environment of the arm (the pair of the command scope included), else a failure and 1
  local arm="$1" key="$2" got
  got="$(own_main --show-scope --get-all "$key")"
  echo "S1134 premise ($arm): the reporter checkout's own git reads $key as '$(vis "$got")' (command-scope pair: ${A_CNT:-none})"
  case $'\n'"$got" in *$'\n'worktree$'\t'*) return 0 ;; esac
  fail "S1134 — premise broken ($arm): the reporter checkout's own git does not read $key in the scope worktree with extensions.worktreeConfig=true in its configuration and the pair '${A_CNT:-none}': the arm proves nothing about the reader's treatment of the worktree scope (A108 addendum 8 J7)"
  return 1
}
info_bytes() { # key -> information, from the reporter's checkout in the environment of the arm: what `git config -z --show-scope --get-all <key>` prints (a NUL shown as |, a newline as \n, a tab as \t) and the same call without -z
  local z n
  z="$(own_main -z --show-scope --get-all "$1" | tr '\0' '|')"
  n="$(own_main --show-scope --get-all "$1")"
  echo "S1134 information: git config -z --show-scope --get-all $1 prints (a NUL shown as |): '$(vis "$z")'"
  echo "S1134 information: git config --show-scope --get-all $1 prints: '$(vis "$n")'"
}
echo "S1134 information: $("$G" --version)"

# Local 1 (red, a false due) and its variant (a control, green): core.excludesFile. The forged record names an ignore file I that names scratch.md; its own owner's git shows `?? scratch.md`.
acct l1; fg_files
main_set core.excludesFile "$(forged "$A_HOME/other-ignore" "$A_HOME/acct-ignore")"
info_bytes core.excludesFile
begin_run l1; mkplain l1; c="$p"
run_ok "Local 1"
judge "Local 1 (core.excludesFile = <A>, a newline, command, a tab, <I>; I names scratch.md)" "$c" dirty '?? scratch.md' "a local value that spans lines and reads as a record of scope command is the reporter checkout's own, so the account has no core.excludesFile: the untracked file that its owner's git shows must keep the clone"
main_unset core.excludesFile
acct l1v; fg_files
main_set core.excludesFile "$(printf '%s\nfoo' "$A_HOME/other-ignore")"
begin_run l1v; mkplain l1v; c="$p"
run_ok "Local 1 variant"
judge "Local 1 control, green now (core.excludesFile = <A>, a newline, foo: the second line is no record)" "$c" dirty '?? scratch.md' "the local value is the checkout's own, whatever it holds: the account has no core.excludesFile, so the untracked file keeps the clone"
main_unset core.excludesFile

# Local 2 (red, a false due): the conversion sources. F holds `* text eol=crlf`, so a view that names it converts the CRLF-only file clean, which its owner's git (no attributes file) does not.
acct l2; fg_files
main_set core.attributesFile "$(forged "$A_HOME/no-attrs" "$A_HOME/acct-attrs-crlf")"
begin_run l2; mkcrlf l2; c="$p"
run_ok "Local 2"
judge "Local 2 (core.attributesFile = <A>, a newline, command, a tab, <F>; F holds * text eol=crlf)" "$c" dirty ' M crlf.txt' "a local value that spans lines and reads as a record of scope command is the reporter checkout's own, so the account has no core.attributesFile: the CRLF-only change that its owner's git shows must keep the clone"
main_unset core.attributesFile

# Local 3 (red, a false keep): the mirror. The account's own global core.excludesFile is I (names scratch.md), so its owner's git shows nothing; the forged record names another file.
acct l3; fg_files; acfg core.excludesFile "$A_HOME/acct-ignore"
main_set core.excludesFile "$(forged "$A_HOME/other-ignore" "$A_HOME/other2-ignore")"
begin_run l3; mkplain l3; c="$p"
run_ok "Local 3"
judge "Local 3 (the account's global core.excludesFile names scratch.md; the local value = <A>, a newline, command, a tab, <I2>, I2 names nothing)" "$c" due '' "the account's own value wins beside a local value that spans lines: a forged record must not replace it, so the file that its owner's git ignores does not keep the clone"
main_unset core.excludesFile

# Local 4 and Local 5 (controls, green: the two arms of the deferred low `cleanup-account-scope-branch-untested`): the account's value beside a plain local one wins.
acct l4; fg_files; acfg core.excludesFile "$A_HOME/acct-ignore"
main_set core.excludesFile "$A_HOME/other-ignore"
begin_run l4; mkplain l4; c="$p"
run_ok "Local 4"
judge "Local 4 control, green now (the account's global core.excludesFile names scratch.md; a plain local value names nothing)" "$c" due '' "the account's value wins beside a local one of the same key: its owner's git ignores the file"
main_unset core.excludesFile
acct l5; acfg core.autocrlf true
main_set core.autocrlf false
begin_run l5; mkcrlf l5; c="$p"
run_ok "Local 5"
judge "Local 5 control, green now (the account's global core.autocrlf=true; the local value is false)" "$c" due '' "the account's value wins beside a local one of the same key: its owner's git converts and reads the CRLF-only change clean"
main_unset core.autocrlf

# Wt 1 (red, a false due), Wt 3 (red, a false keep), Wt 4 (red, the conversion sources) and Wt 2 (a control, green: the same as Wt 1 without the pair). The reporter checkout's own configuration holds
# the extension, so its own git reads config.worktree (the repository's own file decides, whatever the command line says); the account's command scope sets extensions.worktreeConfig=false, which is
# all that the reporter's own question about the extension sees, so a reader that tells the worktree scope by that question takes a worktree value for the account's.
WTPAIR="extensions.worktreeConfig=false"
acct w1; fg_files; A_CNT="$WTPAIR"
wt_on core.excludesFile "$A_HOME/acct-ignore"
begin_run w1; mkplain w1; c="$p"
run_ok "Wt 1"
if wt_premise "Wt 1" core.excludesFile; then
  judge "Wt 1 (core.excludesFile in the worktree scope names scratch.md; the account's command scope sets extensions.worktreeConfig=false)" "$c" dirty '?? scratch.md' "a value of config.worktree is the reporter checkout's own whatever the command scope says of the extension, so the account has no core.excludesFile: the untracked file that its owner's git shows must keep the clone"
fi
wt_off
acct w2; fg_files
wt_on core.excludesFile "$A_HOME/acct-ignore"
begin_run w2; mkplain w2; c="$p"
run_ok "Wt 2"
if wt_premise "Wt 2 control" core.excludesFile; then
  judge "Wt 2 control, green now (the same as Wt 1 without the pair)" "$c" dirty '?? scratch.md' "a value of config.worktree is the reporter checkout's own: the account has no core.excludesFile, so the untracked file keeps the clone"
fi
wt_off
acct w3; fg_files; A_CNT="$WTPAIR"; acfg core.excludesFile "$A_HOME/acct-ignore"
wt_on core.excludesFile "$A_HOME/other-ignore"
begin_run w3; mkplain w3; c="$p"
run_ok "Wt 3"
if wt_premise "Wt 3" core.excludesFile; then
  judge "Wt 3 (the account's global core.excludesFile names scratch.md; the worktree scope holds another file; the pair)" "$c" due '' "the account's own value wins beside a value of config.worktree: its owner's git ignores the file, so it does not keep the clone"
fi
wt_off
acct w4; A_CNT="$WTPAIR"
wt_on core.autocrlf true
begin_run w4; mkcrlf w4; c="$p"
run_ok "Wt 4"
if wt_premise "Wt 4" core.autocrlf; then
  judge "Wt 4 (core.autocrlf=true in the worktree scope; the account silent; the pair)" "$c" dirty ' M crlf.txt' "a core.autocrlf of config.worktree is the reporter checkout's own: the account has none, so the CRLF-only change that its owner's git shows must keep the clone"
fi
wt_off

# Inc 1 (a control, green): the one assumption of J2 that no arm has tested. The account's global file includes a file that sets core.excludesFile; git gives an included value the label of the file that
# includes it (recalled), so a read that takes the label of each record finds the account's own scope. The premise prints the label; a label other than global stops the build (OR19).
acct inc1; fg_files
printf '[core]\n\texcludesFile = %s\n' "$A_HOME/acct-ignore" > "$A_HOME/included.cfg"
acfg include.path "$A_HOME/included.cfg"
inc_n="$(own_main --show-scope --get-all core.excludesFile)"
echo "S1134 information (Inc 1): the label of a value that the account's global file takes from an included file: git config --show-scope --get-all core.excludesFile prints '$(vis "$inc_n")'"
info_bytes core.excludesFile
case "$inc_n" in "global"$'\t'"$A_HOME/acct-ignore") ;; *) fail "S1134 — premise broken (Inc 1): an included value of the account's global file does not carry the label global (A108 addendum 8 J2, the one untested assumption: an included value carries the label of the file that includes it): git prints '$(vis "$inc_n")'" ;; esac
begin_run inc1; mkplain inc1; c="$p"
run_ok "Inc 1"
judge "Inc 1 control, green now (core.excludesFile named by a file that the account's global file includes)" "$c" due '' "an included value is the account's: its owner's git ignores the file, so it does not keep the clone"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1134"
leak_dir_empty "$LEAK" "S1134"
echo "S1134: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
