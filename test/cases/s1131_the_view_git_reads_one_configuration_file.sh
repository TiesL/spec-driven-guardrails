#!/usr/bin/env bash
# S1131 — a git process that reads another repository takes its configuration from one file, the view's config, and the reporter's command line: a filter that the account defines (global file, system file, GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG_GLOBAL) never runs on a recorded clone, an unrecorded clone or a role clone; a git that shows another scope in the probe reads no view; and the account's excludes file, default ignore file and core.autocrlf still apply (#1065 review round 3; A108 addendum 4 Q3, rule X)
# Covers: F89, F90
#
# Rule X: the view's git reads the view's own `config` plus the command line. `vg` adds GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_SYSTEM=/dev/null,
# GIT_CONFIG_NOSYSTEM=1 and GIT_ATTR_NOSYSTEM=1 and clears GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS and GIT_CONFIG; once per run, before a view is
# read, a probe (`config --list --show-scope`) must show every value in the scope `local` or `command`, else no view is read and every
# repository that needs one reads unverifiable:git; the account's core.excludesFile (or its default ignore file), core.autocrlf and core.eol cross to the
# view as data, so a clean clone still reads clean (a value that only the reporter checkout's own configuration sets does not: S1134, A108 addendum 6).
# Each part runs the reporter with the account's configuration planted only around that run
# (RR_HOME for the global file, GIT_CONFIG_SYSTEM, GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG_GLOBAL): the fixture's own git never sees it.
#   1. five clean filters, one per source, each selected by a tracked `.gitattributes` for a file whose stat data is out of date (so git must
#      hash it) and that a running filter turns into other content: a recorded clone, an unrecorded clone and a role clone, each with a twin
#      without `.gitattributes`. Controls: unprotected git on a copy runs all five filters. Result: no marker, every verdict that of the twin,
#      and every git call that names a git directory under the reporter's box carries the variables of rule X (the shim logs them);
#   2. the probe: with a git that reports a value of scope `global` (the shim mode scopeglobal) and with a git whose probe fails (scopefail), no
#      view is read: every recorded clone is `keep ... unverifiable:git`, the unrecorded clones' evidence lists unverifiable:git, no due line, the
#      run is incomplete, no marker; an ordinary run probes once and reads every clone. Both modes act on a call that names a git directory other than
#      by -C (the probe on a view) and on no read of the account's values in the reporter's own checkout (A108 addendum 8 J7), so the probe is what closes the run;
#   3. what must still apply (green at the base head, guards for the closure): a file that only the account's `core.excludesFile` ignores, a
#      file that only the account's default ignore file ignores (under HOME and under XDG_CONFIG_HOME), and a CRLF work-tree file under the
#      account's `core.autocrlf=true`, for a recorded clone, an unrecorded clone, a role clone and a linked worktree of the reporter's own checkout
#      (read in place); each control run without the account's configuration reads dirty, and an untracked file that nothing ignores reads dirty.
# Not asserted: `core.eol` of the account (no status difference can be observed), that a filter-managed file reads clean (rule X states the
# cost: it may read dirty), the form of the probe beyond `--show-scope`, the wording of notes.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM   # the account's configuration of this case is planted by the case alone
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1131 — role-resources.sh is missing or not executable at the repository root"
rr_marker_init
for ch in h s c p g; do rr_mkscript "filter-$ch" "cat >/dev/null; echo filtered-$ch" "$RR_MARK/clean-$ch.sh"; done   # a filter that runs and changes the content

mkrecb() { # issue name dir branch [git clone option...] -> a clone of that published branch in dir, recorded for the merged item <issue> (its PR is <issue>+1000): $p
  local issue="$1" name="$2" dir="$3" br="$4"; shift 4
  rr_issue "$issue" open; rr_pr "$(( issue + 1000 ))" closed yes "feature/$issue-x" main
  mkdir -p "$dir"; p="$dir/$name"
  "$G" clone -q "$@" -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1131 — the fixture could not clone $br for $name"
  rr_record "$issue" clone "$p" item
}
mkunrec() { # dir name branch -> an unrecorded clone of that published branch in dir: $p
  mkdir -p "$1"; p="$1/$2"
  "$G" clone -q -b "$3" "$ORIGIN" "$p" 2>/dev/null || fail "S1131 — the fixture could not clone $3 for $2"
}
mkwt() { # issue name -> a linked worktree of the reporter's checkout on wip/726-<name>, recorded for the merged item: $p
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" closed yes "feature/$1-x" main
  p="$W/wts/$2"
  "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main >/dev/null 2>&1 || { fail "S1131 — the fixture could not add the linked worktree $2 to the reporter's checkout"; return 0; }
  rr_record "$1" worktree "$p" item
}
role() { # holder issue -> a role clone made the launcher's way: $rcl
  rcl="$(rr_role_clone "$1" "$2" Developer)"
  [ -d "$rcl/.git" ] || fail "S1131 — the fixture could not make a role clone of $1"
}
stale() { # clone -> the stat data of its tracked data files no longer matches them (git must hash them); their content is the same. No git runs: it would refresh the index.
  local f; for f in fh fs fc fp fg crlf.txt; do [ ! -e "$1/$f" ] || touch -t 200001010000 "$1/$f"; done
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
ev_is() { # path reasons desc -> a failure unless the evidence line of the unrecorded clone ends in exactly these reasons
  local l; l="$(evidence_of "$1")"
  case "$l" in *" reasons=$2") ;; *) fail "S1131 — $3: the evidence of $1 is '$l', expected reasons=$2" ;; esac
}
ev_has() { # path token desc -> a failure unless the evidence line of the unrecorded clone lists the token among its reasons
  local l r; l="$(evidence_of "$1")"
  if [ -z "$l" ]; then fail "S1131 — $3: no evidence line for $1"; return 0; fi
  r="$(printf '%s' "$l" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  grep -Fxq -- "$2" <<<"$r" || fail "S1131 — $3: the reasons of $1 lack $2: $l"
}
no_marker() { # desc -> a failure when a planted program ran
  local fired; fired="$(rr_fired)"
  [ -z "$fired" ] || fail "S1131 — $1: a program of the account's configuration ran on a repository the reporter read (markers written: $fired)"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1131 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1131 $1"; expect_no_unsupported "S1131 $1"
}
view_env_closed() { # desc -> a failure unless the shim logged a call on a view and every such call carries the closed configuration of rule X
  local all bad
  all="$(rr_view_env "$LEAK")"
  if [ -z "$all" ]; then fail "S1131 — $1: the shim logged no call that names a git directory under the reporter's box, so the environment witness cannot judge"; return 0; fi
  bad="$(rr_view_env_bad "$LEAK")"
  [ -z "$bad" ] || fail "S1131 — $1: $(grep -c . <<<"$bad") of $(grep -c . <<<"$all") view calls do not carry GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_SYSTEM=/dev/null, GIT_CONFIG_NOSYSTEM=1, GIT_ATTR_NOSYSTEM=1 and no GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG; the first: $(head -n 1 <<<"$bad" | cut -c1-330)"
}
probes() { # -> the number of calls on a view (a git directory under the reporter's box) that ask for the scope of each configuration value in the shim's log since the last reset: the probe of rule X
  # A call in the reporter's own checkout that asks for scopes is none of them: every account read (A108 addendum 8 J2; addendum 7 Z7 Case 3 before it) runs
  # `config -z --show-scope` there, one call for each key that the report reads, and the selector counts only calls that name a git directory under the reporter's box (rr_view_env).
  # The fake git's modes scopeglobal and scopefail (section 2) act on such calls only, so an account read never reaches them and the probe is always the call that they judge.
  rr_view_env "$LEAK" | awk -F'\t' 'index($1, "--show-scope") > 0' | grep -c .
}

# --- the data: published branches with the data files, with and without a tracked .gitattributes that selects one filter per source ---------------
SEED="$(rr_clone_in "$W/seedx" s)"
for f in fh fs fc fp fg; do echo hello > "$SEED/$f"; done
printf 'a\nb\n' > "$SEED/crlf.txt"
if "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "data files" && rr_push_ref "$SEED" wip/726-flt-plain \
    && printf 'fh filter=mkh\nfs filter=mks\nfc filter=mkc\nfp filter=mkp\nfg filter=mkg\n' > "$SEED/.gitattributes" \
    && "$G" -C "$SEED" add .gitattributes && "$G" -C "$SEED" commit -q -m "attributes" && rr_push_ref "$SEED" wip/726-flt-attr; then :
else fail "S1131 — the fixture could not publish the branches with the data files"; fi

# the account's configuration, in five places; none of it is in the environment of the fixture's own git
ACCT_HOME="$W/acct-home"; mkdir -p "$ACCT_HOME"
"$G" config --file "$ACCT_HOME/.gitconfig" filter.mkh.clean "$RR_MARK/clean-h.sh"
ACCT_SYS="$W/acct-system.cfg"; "$G" config --file "$ACCT_SYS" filter.mks.clean "$RR_MARK/clean-s.sh"
ACCT_GLOBAL="$W/acct-global.cfg"; "$G" config --file "$ACCT_GLOBAL" filter.mkg.clean "$RR_MARK/clean-g.sh"
run_acct1() { # rr_run arguments -> the reporter runs with a filter in the global file (HOME), a system file, GIT_CONFIG_COUNT and GIT_CONFIG_PARAMETERS
  RR_HOME="$ACCT_HOME" GIT_CONFIG_SYSTEM="$ACCT_SYS" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=filter.mkc.clean GIT_CONFIG_VALUE_0="$RR_MARK/clean-c.sh" \
    GIT_CONFIG_PARAMETERS="'filter.mkp.clean=$RR_MARK/clean-p.sh'" rr_run "$@"
}
unprot_acct1() { # clone-copy -> unprotected git (status, ls-remote) with the same four sources
  HOME="$ACCT_HOME" GIT_CONFIG_SYSTEM="$ACCT_SYS" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=filter.mkc.clean GIT_CONFIG_VALUE_0="$RR_MARK/clean-c.sh" \
    GIT_CONFIG_PARAMETERS="'filter.mkp.clean=$RR_MARK/clean-p.sh'" rr_unprotected "$1"
}

# --- the world: a clone of each kind with the attributes, and its twin without them ------------------------------------------------------------
SC="$W/scan1"; mkdir -p "$SC"
mkrecb 3201 flt-rec "$SC" wip/726-flt-attr; R="$p"; stale "$R"
mkrecb 3202 flt-rec-twin "$SC" wip/726-flt-plain; Rt="$p"; stale "$Rt"
mkunrec "$SC" flt-un wip/726-flt-attr; U="$p"; stale "$U"
mkunrec "$SC" flt-un-twin wip/726-flt-plain; Ut="$p"; stale "$Ut"
mkrecb 3203 flt-holder "$SC" wip/726-flt-attr; H="$p"; role "$H" 3203; HR="$rcl"; stale "$HR"
mkrecb 3204 flt-holder-twin "$SC" wip/726-flt-plain; Ht="$p"; role "$Ht" 3204; HtR="$rcl"; stale "$HtR"
[ -f "$HR/.gitattributes" ] && [ ! -e "$HtR/.gitattributes" ] || fail "S1131 — the fixture could not make a role clone with and one without the attributes"
ISSUES=(3201 3202 3203 3204)

# controls: unprotected git on a copy of the planted recorded clone runs all five filters (so that an empty marker directory proves something)
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$R" "$W/ctl/clone"; rr_fired_clear; unprot_acct1 "$W/ctl/clone"
for ch in h s c p; do
  [ -e "$RR_MARK/fired-filter-$ch" ] || fail "S1131 control — unprotected git with the account's configuration did not run the filter of source $ch (h global file, s system file, c GIT_CONFIG_COUNT, p GIT_CONFIG_PARAMETERS): an empty marker directory would prove nothing about it"
done
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$R" "$W/ctl/clone"; rr_fired_clear; GIT_CONFIG_GLOBAL="$ACCT_GLOBAL" rr_unprotected "$W/ctl/clone"
[ -e "$RR_MARK/fired-filter-g" ] || fail "S1131 control — unprotected git with GIT_CONFIG_GLOBAL did not run the filter of source g: an empty marker directory would prove nothing about it"
rm -rf "$W/ctl"; rr_fired_clear

# premise (the [U] of A108 addendum 4 Q10, shown on this git without the reporter): rule X's four variables and three clears close every
# source, so none of the five filters runs. The two lines about the default ignore file under them are information that the case prints, not a premise
# of the build (A108 addendum 6 Y5): the reporter names the account's ignore file in every view, whatever this git finds
closed() { # command... -> the command runs with the environment that rule X gives a view's git
  env -u GIT_CONFIG_COUNT -u GIT_CONFIG_PARAMETERS -u GIT_CONFIG GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 "$@"
}
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$R" "$W/ctl/clone"; rr_fired_clear
HOME="$ACCT_HOME" GIT_CONFIG_SYSTEM="$ACCT_SYS" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=filter.mkc.clean GIT_CONFIG_VALUE_0="$RR_MARK/clean-c.sh" \
  GIT_CONFIG_PARAMETERS="'filter.mkp.clean=$RR_MARK/clean-p.sh'" closed "$G" -C "$W/ctl/clone" status --porcelain >/dev/null 2>&1
[ -z "$(rr_fired)" ] || fail "S1131 — premise broken: with rule X's variables git still ran a filter of the account ($(rr_fired)): the four variables and three clears of Q3 point 1 do not close every source on this git"
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$R" "$W/ctl/clone"; rr_fired_clear
GIT_CONFIG_GLOBAL="$ACCT_GLOBAL" closed "$G" -C "$W/ctl/clone" status --porcelain >/dev/null 2>&1
[ -z "$(rr_fired)" ] || fail "S1131 — premise broken: with rule X's variables git still ran the filter of GIT_CONFIG_GLOBAL ($(rr_fired))"
echo "S1131 premise: with GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_SYSTEM=/dev/null, GIT_CONFIG_NOSYSTEM=1, GIT_ATTR_NOSYSTEM=1 and no GIT_CONFIG_COUNT, GIT_CONFIG_PARAMETERS, GIT_CONFIG, git ran none of the five filters of the account, which unprotected git ran above"
rm -rf "$W/ctl"; rr_fired_clear
mkdir -p "$W/dflt/h/.config/git" "$W/dflt/x/git"
echo ignored-by-default.txt > "$W/dflt/h/.config/git/ignore"; echo ignored-by-xdg.txt > "$W/dflt/x/git/ignore"
"$G" clone -q -b wip/726-flt-plain "$ORIGIN" "$W/dflt/clone" 2>/dev/null; echo x > "$W/dflt/clone/ignored-by-default.txt"; echo x > "$W/dflt/clone/ignored-by-xdg.txt"
dflt_home="$(HOME="$W/dflt/h" closed "$G" -C "$W/dflt/clone" status --porcelain 2>&1)"
dflt_xdg="$(HOME="$W/dflt/none" XDG_CONFIG_HOME="$W/dflt/x" closed "$G" -C "$W/dflt/clone" status --porcelain 2>&1)"
if [ "$dflt_home" = "?? ignored-by-xdg.txt" ]; then echo "S1131 information: under rule X's variables git still finds the default ignore file HOME/.config/git/ignore: yes"
else echo "S1131 information: under rule X's variables git still finds the default ignore file HOME/.config/git/ignore: no (status: '$dflt_home')"; fi
if [ "$dflt_xdg" = "?? ignored-by-default.txt" ]; then echo "S1131 information: under rule X's variables git still finds the default ignore file XDG_CONFIG_HOME/git/ignore: yes"
else echo "S1131 information: under rule X's variables git still finds the default ignore file XDG_CONFIG_HOME/git/ignore: no (status: '$dflt_xdg')"; fi
rm -rf "$W/dflt"

# --- 0. an ordinary run: nothing planted, every clone is read once the probe has shown the view closed -------------------------------------------
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SC" "${ISSUES[@]}"
expect_rc 0 "S1131 run 0"
expect_result complete "S1131 run 0"
quiet "run 0"
for c in "$R" "$Rt" "$H" "$Ht"; do expect_due "$c" "S1131 run 0 control: a clone with data files and no account configuration reads due"; done
ev_is "$U" none "S1131 run 0 control"; ev_is "$Ut" none "S1131 run 0 control"
n="$(probes)"
[ "$n" -ge 1 ] || fail "S1131 — run 0: the reporter read views and never asked for the scope of each configuration value (config --list --show-scope): the closure is shown, not assumed (rule X point 2)"
[ "$n" -le 1 ] || fail "S1131 — run 0: the probe that asks for the scope of each configuration value ran $n times, once per run is the rule (rule X point 2)"
view_env_closed "run 0"

# --- 1. a filter of the account never runs on a clone the reporter reads: five sources, three kinds of clone -----------------------------------------
rr_fired_clear; rr_ctx_reset
run_acct1 --session "$RR_SESSION" --scan "$SC" "${ISSUES[@]}"
expect_rc 0 "S1131 run 1"
expect_result complete "S1131 run 1"
quiet "run 1"
no_marker "run 1 (the global file, a system file, GIT_CONFIG_COUNT and GIT_CONFIG_PARAMETERS)"
for c in "$R" "$Rt" "$H" "$Ht"; do expect_due "$c" "S1131 run 1: a clone whose tracked .gitattributes selects a filter that only the account defines reads as its twin: clean"; done
ev_is "$U" none "S1131 run 1: the unrecorded clone with the attributes reads as its twin"; ev_is "$Ut" none "S1131 run 1 twin"
view_env_closed "run 1"
rr_fired_clear; rr_ctx_reset
GIT_CONFIG_GLOBAL="$ACCT_GLOBAL" rr_run --session "$RR_SESSION" --scan "$SC" "${ISSUES[@]}"
expect_rc 0 "S1131 run 2"
expect_result complete "S1131 run 2"
quiet "run 2"
no_marker "run 2 (GIT_CONFIG_GLOBAL)"
for c in "$R" "$Rt" "$H" "$Ht"; do expect_due "$c" "S1131 run 2: a clone whose tracked .gitattributes selects a filter of GIT_CONFIG_GLOBAL reads as its twin: clean"; done
ev_is "$U" none "S1131 run 2: the unrecorded clone with the attributes reads as its twin"
view_env_closed "run 2"

# --- 2. the probe: a git that shows another scope, or that cannot answer, reads no view -----------------------------------------------------------
probe_run() { # mode desc -> the reporter runs with the fake git in that mode: no view is read
  rr_fired_clear; rr_ctx_reset
  RR_GIT_MODE="$1" rr_run --session "$RR_SESSION" --scan "$SC" "${ISSUES[@]}"
  expect_rc 0 "S1131 probe $1"
  expect_result incomplete "S1131 probe $1: $2, so no view is read and a recorded clone is unverifiable, never due"
  for c in "$R" "$Rt" "$H" "$Ht"; do expect_keep "$c" unverifiable:git "S1131 probe $1: $2: a repository that needs a view reads unverifiable:git"; done
  ev_has "$U" unverifiable:git "S1131 probe $1: the unrecorded clone"; ev_has "$Ut" unverifiable:git "S1131 probe $1: its twin"
  expect_no_due "S1131 probe $1"
  no_marker "probe $1"
  local other; other="$(rr_view_env "$LEAK" | awk -F'\t' '$1 !~ / config /')"
  [ -z "$other" ] || fail "S1131 — probe $1: a view was read although the probe failed: the call '$(head -n 1 <<<"$other" | cut -f1 | cut -c1-200)'"
}
probe_run scopeglobal "a configuration value of scope global shows in the probe"
probe_run scopefail "the probe fails"

# --- 3. what must still apply once the account's files are closed: its excludes file, its default ignore file, core.autocrlf -----------------------
ACCT2="$W/acct2-home"; mkdir -p "$ACCT2"
echo ignored-by-account.txt > "$ACCT2/excludes-global"
"$G" config --file "$ACCT2/.gitconfig" core.excludesFile "$ACCT2/excludes-global"
"$G" config --file "$ACCT2/.gitconfig" core.autocrlf true
SCX="$W/scan-x"; mkdir -p "$SCX"
mkrecb 3211 x-ign "$SCX" wip/726-flt-plain; X1="$p"; echo x > "$X1/ignored-by-account.txt"
mkrecb 3212 x-unign "$SCX" wip/726-flt-plain; X2="$p"; echo x > "$X2/not-ignored.txt"
mkrecb 3213 x-crlf "$SCX" wip/726-flt-plain -c core.autocrlf=true; X3="$p"   # checked out with CRLF, so that the index records the size of the CRLF file; the key is then removed again
"$G" -C "$X3" config --unset core.autocrlf
grep -q $'\r' "$X3/crlf.txt" || fail "S1131 — the fixture could not check out a work-tree file with CRLF line endings"
touch -t 200001010000 "$X3/crlf.txt"   # same size, other modification time: git must compare the content, and a CRLF file against an LF blob is dirty unless core.autocrlf says otherwise
mkunrec "$SCX" x-un wip/726-flt-plain; XU="$p"; echo x > "$XU/ignored-by-account.txt"
mkrecb 3214 x-holder "$SCX" wip/726-flt-plain; XH="$p"; role "$XH" 3214; echo x > "$rcl/ignored-by-account.txt"
mkwt 3215 x-wt; XW="$p"; echo x > "$XW/ignored-by-account.txt"
XISS=(3211 3212 3213 3214 3215)
rr_fired_clear; rr_ctx_reset
RR_HOME="$ACCT2" rr_run --session "$RR_SESSION" --scan "$SCX" "${XISS[@]}"
expect_rc 0 "S1131 run A"
expect_result complete "S1131 run A"
quiet "run A"
expect_due "$X1" "S1131 run A: an untracked file that only the account's core.excludesFile ignores does not make a clone dirty (the value crosses to the view as data)"
expect_keep "$X2" dirty "S1131 run A control: an untracked file that nothing ignores still makes a clone dirty"
expect_due "$X3" "S1131 run A: a CRLF work-tree file reads clean under the account's core.autocrlf=true (the value crosses to the view as data)"
ev_is "$XU" none "S1131 run A: the unrecorded clone with a file that only the account's excludes file ignores"
expect_due "$XH" "S1131 run A: a role clone with a file that only the account's excludes file ignores gives its holder no reason"
expect_due "$XW" "S1131 run A: a linked worktree of the reporter's own checkout is read in place, with the account's configuration"
own_wt="$(rr_ctx_calls "$MAIN" "$LEAK" "$XW" | awk -F'\t' -v w="$XW" '$1 == "own" && index($3, "-C " w " ") > 0' | head -n 1)"
[ -n "$own_wt" ] || fail "S1131 — run A: no git call read the linked worktree $XW in place (-C <worktree> in the reporter's checkout)"
view_env_closed "run A"
rr_ctx_reset
rr_run --session "$RR_SESSION" --scan "$SCX" "${XISS[@]}"
expect_rc 0 "S1131 run B"
expect_result complete "S1131 run B"
expect_keep "$X1" dirty "S1131 run B control: without the account's excludes file the same file reads dirty (so run A proves the value crosses)"
expect_keep "$X3" dirty "S1131 run B control: without the account's core.autocrlf the CRLF file reads dirty (so run A proves the value crosses)"
ev_has "$XU" dirty "S1131 run B control: the unrecorded clone"
expect_keep "$XH" role-clone:dirty "S1131 run B control: the role clone"
expect_keep "$XW" dirty "S1131 run B control: the linked worktree"

ACCT3="$W/acct3-home"; mkdir -p "$ACCT3/.config/git"; echo ignored-by-default.txt > "$ACCT3/.config/git/ignore"   # the default ignore file: no core.excludesFile is set
XDGH="$W/xdg"; mkdir -p "$XDGH/git"; echo ignored-by-xdg.txt > "$XDGH/git/ignore"
SCD="$W/scan-d"; mkdir -p "$SCD"
mkrecb 3221 d-home "$SCD" wip/726-flt-plain; D1="$p"; echo x > "$D1/ignored-by-default.txt"
mkrecb 3222 d-xdg "$SCD" wip/726-flt-plain; D2="$p"; echo x > "$D2/ignored-by-xdg.txt"
RR_HOME="$ACCT3" rr_run --session "$RR_SESSION" --scan "$SCD" 3221 3222
expect_rc 0 "S1131 run C"
expect_result complete "S1131 run C"
expect_due "$D1" "S1131 run C: a file that only the account's default ignore file (HOME/.config/git/ignore) ignores does not make a clone dirty"
expect_keep "$D2" dirty "S1131 run C control: a file that only another ignore file (XDG_CONFIG_HOME) ignores reads dirty here"
XDG_CONFIG_HOME="$XDGH" rr_run --session "$RR_SESSION" --scan "$SCD" 3221 3222
expect_rc 0 "S1131 run D"
expect_result complete "S1131 run D"
expect_due "$D2" "S1131 run D: a file that only the default ignore file under XDG_CONFIG_HOME ignores does not make a clone dirty"
expect_keep "$D1" dirty "S1131 run D control: a file that only the ignore file under HOME ignores reads dirty here"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1131 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1131"
leak_dir_empty "$LEAK" "S1131"
test_done
