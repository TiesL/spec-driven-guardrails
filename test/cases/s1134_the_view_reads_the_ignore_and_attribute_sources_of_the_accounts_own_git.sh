#!/usr/bin/env bash
# S1134 — a view applies the ignore rules and the attributes that the account's own `git status --porcelain` reads in that clone, and no others: an account ignore file or attributes file that cannot be written, a relative XDG_CONFIG_HOME, a value that only the reporter checkout's own configuration sets, and a clone whose own configuration names the key or holds an include never hide a file or a change of line endings that the account's own git shows; the account's attributes file crosses (global, system, command, default) and a clone's own info/attributes is copied (#1065 PR #1071 Review round 4 finding `cleanup-view-ignore-source-differs-from-account`; A108 addendum 6 Y2, Y2a, Y6; Decisions 99 and 100)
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
#     2. (b) red: a non-empty relative XDG_CONFIG_HOME while HOME/.config/git/ignore names the file: git's default is XDG_CONFIG_HOME/git/ignore;
#     3. (c) red: core.excludesFile, and separately core.autocrlf (a CRLF-only change), set only in the reporter checkout's own local configuration;
#     4. (d) red: the clone's own config sets core.excludesFile, or includes a file that does, while the account's global file names the untracked file;
#        the same for core.autocrlf (account true, clone false). Siblings of the same run, green: an ordinary clone with an ignored file and a CRLF clone;
#     5. controls, green: a value of scope system (GIT_CONFIG_SYSTEM) and one of scope command (GIT_CONFIG_COUNT) cross. The others are S1131 run A
#        (an absolute clean value), runs C and D (the default under HOME and under an absolute XDG_CONFIG_HOME), run B (nothing: dirty) and S1113 arm 7.
#   Conversion arms (named as the OR45 reply names them; red means red at 6d58b47):
#     Red 1  the account's own core.attributesFile names another file that holds no attributes (and, separately: a relative value that names no file, an
#            empty value, a path that holds a double quote, a path that holds a backslash) while HOME/.config/git/attributes holds `* text eol=lf`;
#     Red 2  the clone's own config sets core.attributesFile to an empty file, or includes a file that does (the twin without its own say is green);
#     Red 3  the coupling: no HOME/.config/git/attributes, account core.autocrlf=true, and the attributes file of the clone's owner holds `* -text`: the
#            clone's own config names the key, an include sets it, the account's key is a relative path to a tracked file, XDG_CONFIG_HOME is relative and
#            names a tracked file (a variant whose premise prints nothing is dropped: its git resolves the relative path elsewhere). The last variant is
#            green at 6d58b47, a control: that view names no attributes file, so its git resolves the relative default from the clone, as the owner's git
#            does; it goes red under a build that applies the clone's say, or the unknown default, to each key alone;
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
# Not asserted: a clone whose config holds an include that sets none of the four keys, how the reporter names the empty file, core.eol, a case that
# R19 names (the system attributes file, a link-shaped info/attributes, attr.tree), the order of the reasons beyond the tokens.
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
judge() { # arm clone want premise desc [drop-if-empty] -> the premise line, then the verdict: want is dirty (keep ... dirty) or due
  local arm="$1" c="$2" want="$3" prem="$4" desc="$5" got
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
    due:due\ *) ;;
    *) fail "S1134 $arm: $desc — expected $([ "$want" = dirty ] && echo 'keep ... dirty' || echo due), got: ${line//"$W"/…}" ;;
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
acct i2; mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"; A_XDG=rel-xdg
begin_run i2; mkplain i2; c="$p"
run_ok "ignore arm 2"
judge "ignore arm 2 (b)" "$c" dirty '?? scratch.md' "a relative XDG_CONFIG_HOME: the view reads HOME/.config/git/ignore, which its owner's git does not"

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
  run_ok "Red 1 ($v)"
  judge "Red 1, $v" "$c" dirty ' M crlf.txt' "the view reads HOME/.config/git/attributes although the account's core.attributesFile is set ($v)"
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
acct r3b; acfg core.autocrlf true; acfg core.attributesFile acct-attrs
begin_run r3b; mkcrlf r3b; c="$p"
run_ok "Red 3 (b)"
judge "Red 3, a relative account core.attributesFile" "$c" dirty ' M crlf.txt' "the account's core.autocrlf crosses beside a relative core.attributesFile that names a tracked file (* -text)" drop-if-empty
# Variant (c) is green at 6d58b47 by design, a control: the view of that reporter names no attributes file, so its git computes the relative default itself, from
# the work tree of the clone, and reads the clone's tracked file as the account's own git does. It goes red under a build that applies point 3 to each key alone.
acct r3c; acfg core.autocrlf true; A_XDG=rel-xdg
begin_run r3c; mkcrlf r3c; c="$p"
run_ok "Red 3 (c)"
judge "Red 3, a relative XDG_CONFIG_HOME" "$c" dirty ' M crlf.txt' "the account's core.autocrlf crosses beside a relative XDG_CONFIG_HOME whose git/attributes is a tracked file (* -text)" drop-if-empty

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

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1134"
leak_dir_empty "$LEAK" "S1134"
echo "S1134: the case ran for $SECONDS seconds"
test_done
