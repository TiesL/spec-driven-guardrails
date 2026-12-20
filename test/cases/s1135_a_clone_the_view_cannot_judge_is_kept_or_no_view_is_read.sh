#!/usr/bin/env bash
# S1135 — the environment that selects what git reads closes the whole run before any repository is read, and git's own answer decides everything else: a repository-local variable that is set, whatever its value (`GIT_INDEX_FILE` first), or that git's own list names (`git rev-parse --local-env-vars`, asked once), closes with exit 0, the standard output exactly `result=incomplete` and one line of standard error with `unverifiable:git` that names each blocking variable once and prints neither a value nor a raw record; a list that is empty, failed, not whole, or holds a record that is no name (a space, a digit first, an `=`, a CR, a high byte, and a NUL byte at the start, in the middle or at the end: J55) closes the same way; the inputs that J48 carries, and the attribute selectors that the view needed and the account's own git does not (`GIT_ATTR_GLOBAL`, `GIT_ATTR_SYSTEM`, `GIT_ATTR_NOSYSTEM` in any spelling), close nothing (#1065 AC1, AC4, AC6, AC10, AC12; A108 addendum 8 amendment 6 J46-J51 and addendum 9 J55, falsifier 83; Review round 13 finding `cleanup-alternate-index-hides-staged-work`, round 14 finding `cleanup-git-inventory-nul-accepted`; deferred lows `cleanup-env-diagnostic-contract-underasserted` and `cleanup-status-premise-exit-unasserted`)
# Covers: F89, F90
#
# A108 addendum 9 retires the view: git runs in the folder it judges, with that folder's own and the account's inherited configuration. This case keeps the
# Env family of the environment preflight and drops every arm that asked what a view reads (Skip, Tree, Case, Cmd, Place, Attr, Conf, Own, Pipe, Pre and the
# GIT_CONFIG arms); the account's own settings are S1134's, the call shape is S1131's.
# Two recorded clones, env-k (the published branch wip/726-s-idx: tracked.txt) and env-p (the plain branch), both clean for their owner's git, so that a run that
# closes holds both and a control reads both `due`. Every arm prints one line (git version, selectors, exit, report, calls).
#   Env 1  the alternate index (the finding): premise asserted (exit 0 and output of the owner's git, with and without the selector); the run closes; the paired control is due.
#   Env 2  one selector a run, each a name that the floor or J48 closes, with a plausible value; Env 3 the evasions (set and empty, relative, the default spelled out);
#          Env 4 two selectors at once, each named once; Env 5 a valid shallow file, the second premise; all of them close with the full contract below.
#   Env 6  git's own list through the fake git (RR_GIT_MODE=inventory): a fresh valid name that is set (closes) and not set (a control: asked once, first, then read), a failed
#          call, a list that is not whole, an empty one, and three malformed records.
#   Env 7  carried inputs (controls, green now): both clones due, complete, nothing closes. Env 8 (red now: the view closed on them) the three attribute selectors that git itself
#          takes, GIT_ATTR_GLOBAL, GIT_ATTR_SYSTEM and GIT_ATTR_NOSYSTEM=maybe, with the owner's git as the premise (exit 0, empty output): both clones due, complete.
#   Nul    (J55, falsifier 83; the reporter of round 14 read the list through a command substitution, which drops a NUL byte: `GIT_SDG_NUL_HEAD` NUL `SDGNULTAIL` joined into
#          one valid name that nothing sets) the fake git prints git's own list and then one record with a NUL at the start, in the middle, at the end, or alone, or with a CR or a
#          high byte: the premise proves the exact bytes and exit 0 of the shim; the run closes with the contract below, with no repository, discovery or registry call after the one
#          inventory call; the well-formed unset name is the control (Env 6b); nothing is left in the case-local temporary directory.
# The contract of a closing arm (every one): exit 0; the standard output byte for byte `result=incomplete` and one newline; the standard error exactly one whole line, with `unverifiable:git`,
# naming each blocking variable the arm gives once, holding no value and no raw input of the arm; no due line; the number of inventory calls the arm gives and no other git call; no call of the
# hosting service, no process listing and no lock search; the case-local temporary directory empty afterwards (the reporter's private scratch is cleaned on this exit too).
# Not asserted: the wording of the diagnostic beyond `unverifiable:git` and the names; the form of the call of git's list beyond `rev-parse` and `--local-env-vars` among its words; what this
# git does with a selector of a policy arm (Env 2, 3 and 4 hold on a git that ignores it; only Env 1 and Env 5 print what git does with theirs).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1135 — role-resources.sh is missing or not executable at the repository root"

# --- helpers -------------------------------------------------------------------------------------------------------------------------------------
NI=3600; ISSA=(); SCN=''
A_HOME="$W/acct/env"; mkdir -p "$A_HOME"   # the account: an empty home directory (no global configuration), a closed system file
begin_run() { ISSA=(); SCN="$W/scan-$1"; rm -rf "$SCN"; mkdir -p "$SCN"; }
mkrec() { # name branch -> a clone of that published branch in the scan directory, recorded for a merged item (its PR is item+1000): $p
  local name="$1" br="$2"
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$SCN/$name"
  "$G" clone -q -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1135 — the fixture could not clone $br for $name"
  rr_record "$NI" clone "$p" item
}
flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1135 $1"; expect_no_unsupported "S1135 $1"
}
own_git() { # clone [NAME=value]... -- git-args... -> $own_out (standard output and error together) and $own_rc of the account's own git in the clone, in the reporter's environment plus the variables given
  local c="$1"; local -a e
  shift
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do e+=("$1"); shift; done
  [ "$#" -eq 0 ] || shift
  own_out="$(env -u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM "${e[@]}" "$G" -C "$c" "$@" 2>"$FIX/own-err")"; own_rc=$?
  own_err="$(cat "$FIX/own-err")"
}

# --- the data: published branches ----------------------------------------------------------------------------------------------------------------
SEED="$(rr_clone_in "$W/seedx" s)"
BASE_SHA="$(rr_head "$SEED")"
seed_branch() { "$G" -C "$SEED" checkout -q "$BASE_SHA" 2>/dev/null && "$G" -C "$SEED" checkout -q -B "$1" 2>/dev/null; }   # a new branch off the base commit, checked out
if rr_push_ref "$SEED" wip/726-s-plain "$BASE_SHA" \
    && seed_branch b-idx && printf 'original\n' > "$SEED/tracked.txt" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "a tracked file for the Env arms" && rr_push_ref "$SEED" wip/726-s-idx; then :
else fail "S1135 — the fixture could not publish the branches"; fi

# --- the Env arms ----------------------------------------------------------------------------------------------------------------------------------
EVFX="$W/envfx"; rm -rf "$EVFX"; mkdir -p "$EVFX/quarantine" "$EVFX/objects" "$EVFX/no-templates" "$EVFX/no-ceiling" || fail "S1135 — the fixture could not make $EVFX"
: > "$EVFX/graft"; : > "$EVFX/attr-global"; : > "$EVFX/attr-system"
GITV="$("$G" --version)"; GITV="${GITV#git version }"
unset RR_GIT_MODE RR_INV_ACTION   # the fake git acts only where an arm names a mode
begin_run env
mkrec env-k wip/726-s-idx; EK="$p"
mkrec env-p wip/726-s-plain; EP="$p"
{ [ "$(cat "$EK/tracked.txt" 2>/dev/null)" = original ] && [ -d "$EK/.git/info" ]; } || fail "S1135 — fixture: env-k lacks tracked.txt with the content 'original' or an info directory"
ENV_BASE="$(compgen -e | grep -E '^(GIT_|RR_)' | LC_ALL=C sort | tr '\n' ' ')"   # the exported GIT_ and RR_ variables before the first arm: no arm may leave one behind or take one away
is_inv() { # arguments of a git call as one string -> 0 when it is the call that asks git for its repository-local names: rev-parse and --local-env-vars among the words
  case " $1 " in *" rev-parse "*) case " $1 " in *" --local-env-vars "*) return 0 ;; esac ;; esac
  return 1
}
word_count() { printf '%s\n' "$2" | tr -c 'A-Za-z0-9_\n' ' ' | tr ' ' '\n' | grep -cx -- "$1"; }   # how many times the word stands in the text as a whole word
ids() { printf '%s\n' "$1" | cut -c1-12 | tr '\n' ' '; }
env_show() { local s='' kv; for kv in "$@"; do s="$s${s:+ }${kv//"$W"/…}"; done; printf '%s' "${s:-<none>}"; }
env_first_repo_call() { awk -F'\t' '$4 !~ /(^| )rev-parse( |$)/ || $4 !~ /(^| )--local-env-vars( |$)/ { print substr($4, 1, 70); exit }' "$FIX/git-ctx.txt"; }
env_leak_check() { # arm -> a failure when the arm left a GIT_ or RR_ variable behind or took one away, or the case's two baseline values changed
  local now; now="$(compgen -e | grep -E '^(GIT_|RR_)' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$now" = "$ENV_BASE" ] || fail "S1135 Env $1 — fixture: the exported GIT_ and RR_ variables of the case are '$now' after the arm, they were '$ENV_BASE' before the arms"
  { [ "${GIT_ATTR_NOSYSTEM-<unset>}" = 1 ] && [ "${GIT_CONFIG_SYSTEM-<unset>}" = /dev/null ]; } || fail "S1135 Env $1 — fixture: GIT_ATTR_NOSYSTEM or GIT_CONFIG_SYSTEM is not at the baseline of the case after the arm"
}
env_run() { # [NAME=value]... -> the reporter runs once over the items of begin_run with those variables exported for this run only: $out $err $rc, and of the run's logs $n_all calls of the fake git, $n_inv of them the inventory, $n_repo the others, $n_due due lines
  local kv
  for kv in "$@"; do
    # shellcheck disable=SC2163
    export "$kv"
  done
  rr_ctx_reset; : > "$FIX/calls.jsonl"; : > "$FIX/lsof-calls.txt"; : > "$FIX/find-calls.txt"
  RR_HOME="$A_HOME"
  rr_run --session "$RR_SESSION" --scan "$SCN" "${ISSA[@]}" </dev/null
  RR_HOME=''
  for kv in "$@"; do unset "${kv%%=*}"; done
  export GIT_ATTR_NOSYSTEM=1
  n_all="$(awk 'END { print NR }' "$FIX/git-ctx.txt")"
  n_inv="$(awk -F'\t' '$4 ~ /(^| )rev-parse( |$)/ && $4 ~ /(^| )--local-env-vars( |$)/ { n++ } END { print n + 0 }' "$FIX/git-ctx.txt")"
  n_repo=$((n_all - n_inv))
  n_due="$(printf '%s\n' "$out" | grep -c '^due ')"
}
env_closed() { # arm want-inventory-calls blocking-names distinctive-values once|any [NAME=value]... -> the reporter runs once with those variables set and the run closes before any repository is read (J47 points 1 and 2, J55): one failure line for every condition that does not hold
  local arm="$1" winv="$2" names="$3" novals="$4" times="$5" bad='' n v c shown nl sz; shift 5
  env_run "$@"
  shown="${out//"$W"/…}"
  echo "S1135 Env $arm: git $GITV; selectors $(env_show "$@"); reporter exit $rc, report '$(flat "$shown" | cut -c1-90)', due lines $n_due, inventory calls $n_inv, repository calls $n_repo"
  [ "$rc" = 0 ] || bad="$bad; exit $rc, not 0"
  printf 'result=incomplete\n' > "$FIX/want-stdout"
  cmp -s "$FIX/stdout" "$FIX/want-stdout" || bad="$bad; the standard output is not exactly result=incomplete and one newline ($(wc -c < "$FIX/stdout" | tr -d ' ') bytes: '$(flat "$(head -c 60 "$FIX/stdout" | tr -d '\0')")')"
  [ "$n_due" = 0 ] || bad="$bad; $n_due due lines"
  nl="$(wc -l < "$FIX/stderr" | tr -d ' ')"; sz="$(wc -c < "$FIX/stderr" | tr -d ' ')"
  { [ "$nl" = 1 ] && [ "$sz" = $(( ${#err} + 1 )) ]; } || bad="$bad; standard error is not exactly one whole line ($nl newlines, $sz bytes: '$(flat "${err//"$W"/…}" | cut -c1-330)')"
  c="$(printf '%s\n' "$err" | grep -c 'unverifiable:git')"
  [ "$c" = 1 ] || bad="$bad; $c lines of standard error carry unverifiable:git, not one"
  # shellcheck disable=SC2086
  for n in $names; do
    c="$(word_count "$n" "$err")"
    if [ "$times" = once ]; then [ "$c" = 1 ] || bad="$bad; standard error names $n $c times, not once"
    else [ "$c" -ge 1 ] || bad="$bad; standard error does not name $n"; fi
  done
  # shellcheck disable=SC2086
  for v in $novals; do
    case "$out"$'\n'"$err" in *"$v"*) bad="$bad; the value or raw record $v is printed" ;; esac
  done
  for v in "$@"; do   # every selector value of the arm that is long enough to tell, whatever the arm lists in novals: none of it may be printed (cleanup-env-diagnostic-contract-underasserted)
    case "$v" in RR_*) continue ;; esac
    [ "${#v}" -ge 8 ] || continue
    case "${v#*=}" in ''|?|??|???) continue ;; esac
    case "$out"$'\n'"$err" in *"${v#*=}"*) bad="$bad; the value of ${v%%=*} is printed" ;; esac
  done
  [ "$n_inv" = "$winv" ] || bad="$bad; $n_inv inventory calls, not $winv"
  [ "$n_repo" = 0 ] || bad="$bad; $n_repo repository calls, not 0 (the first: $(env_first_repo_call))"
  [ ! -s "$FIX/calls.jsonl" ] || bad="$bad; the hosting service was read ($(wc -l < "$FIX/calls.jsonl" | tr -d ' ') calls)"
  [ ! -s "$FIX/lsof-calls.txt" ] || bad="$bad; the process listing was run"
  [ ! -s "$FIX/find-calls.txt" ] || bad="$bad; a lock search was run"
  [ -z "$(ls -A "$LEAK" 2>/dev/null)" ] || bad="$bad; the case-local temporary directory holds $(ls -A "$LEAK" | head -n 3 | tr '\n' ' ')"
  [ -z "$bad" ] || fail "S1135 Env $arm: ${bad#; }"
  env_leak_check "$arm"
}
env_unnamed() { # arm name... -> a failure for each name that standard error of the last run names: a variable that is not set in the run blocks nothing
  local arm="$1" n; shift
  for n in "$@"; do [ "$(word_count "$n" "$err")" = 0 ] || fail "S1135 Env $arm: standard error names $n, which is not set in this run"; done
}
env_carried() { # arm inventory(yes|no) [NAME=value]... -> control: the reporter runs once with those variables set and reads both clones as it does without them, due and complete; with yes it also asserts that git's list of names was asked for once, as the first call (red now)
  local arm="$1" inv="$2" bad='' badinv='' c first rs; shift 2
  env_run "$@"
  rs="$(printf '%s\n' "$out" | grep '^result=' | tr '\n' ' ')"; rs="${rs% }"
  echo "S1135 Env $arm: git $GITV; selectors $(env_show "$@"); reporter exit $rc, due lines $n_due, report line '${rs:-<none>}', inventory calls $n_inv, repository calls $n_repo"
  [ "$rc" = 0 ] || bad="$bad; exit $rc, not 0"
  [ "$(printf '%s\n' "$out" | grep -cx 'result=complete')" = 1 ] || bad="$bad; the report does not hold one result=complete line"
  for c in "$EK" "$EP"; do
    case "$(rr_verdict "$c" | head -n 1)" in due\ *) ;; *) bad="$bad; $(basename "$c") is not due: '$(rr_verdict "$c" | head -n 1 | cut -c1-90)'" ;; esac
  done
  [ "$(printf '%s\n' "$err" | grep -c 'unverifiable:git')" = 0 ] || bad="$bad; standard error carries unverifiable:git: $(printf '%s' "$err" | head -n 1 | cut -c1-120)"
  [ "$n_repo" -gt 0 ] || bad="$bad; no repository was read"
  [ -z "$(ls -A "$LEAK" 2>/dev/null)" ] || bad="$bad; the case-local temporary directory holds $(ls -A "$LEAK" | head -n 3 | tr '\n' ' ')"
  [ -z "$bad" ] || fail "S1135 Env $arm: ${bad#; }"
  if [ "$inv" = yes ]; then
    [ "$n_inv" = 1 ] || badinv="$badinv; git was asked for its list of variable names $n_inv times, not once"
    first="$(awk -F'\t' 'NR == 1 { print $4 }' "$FIX/git-ctx.txt")"
    is_inv "$first" || badinv="$badinv; the first git call is '${first:0:60}', not the list of names"
    [ -z "$badinv" ] || fail "S1135 Env $arm (the inventory of names, red at 22452d2): ${badinv#; }"
  fi
  quiet "Env $arm"
  env_leak_check "$arm"
}

# Env 1: the alternate index (the finding). env-k holds a distinct blob only in .git/info/draft-index, an index that git itself wrote, and its work-tree file is back at the content of HEAD: the account's own git, with the selector, reports `MM tracked.txt`;
# the default index says nothing. The reporter is given the same absolute selection. The paired control leaves the selector alone: the file under info does not hold the clone back (rule L lists info), both clones are due.
EIDX="$EK/.git/info/draft-index"; EV_PREM=yes
env GIT_INDEX_FILE="$EIDX" "$G" -C "$EK" read-tree HEAD >/dev/null 2>&1 || { fail "S1135 — the fixture could not read HEAD into the alternate index of env-k"; EV_PREM=no; }
printf 'staged\n' > "$EK/tracked.txt"
env GIT_INDEX_FILE="$EIDX" "$G" -C "$EK" add tracked.txt >/dev/null 2>&1 || { fail "S1135 — the fixture could not stage tracked.txt in the alternate index of env-k"; EV_PREM=no; }
printf 'original\n' > "$EK/tracked.txt"
b_head="$("$G" -C "$EK" rev-parse HEAD:tracked.txt 2>&1)"
own_git "$EK" -- ls-files -s -- tracked.txt; b_def="$(awk '{ print $2 }' <<<"$own_out")"; x_ld=$own_rc
own_git "$EK" "GIT_INDEX_FILE=$EIDX" -- ls-files -s -- tracked.txt; b_alt="$(awk '{ print $2 }' <<<"$own_out")"; x_la=$own_rc
own_git "$EK" -- status --porcelain --untracked-files=normal --ignore-submodules=all; s_def="$own_out"; x_sd=$own_rc
own_git "$EK" "GIT_INDEX_FILE=$EIDX" -- status --porcelain --untracked-files=normal --ignore-submodules=all; s_alt="$own_out"; x_sa=$own_rc
echo "S1135 premise (Env 1): git $GITV; selector GIT_INDEX_FILE=${EIDX//"$W"/…}; the account's own git status in env-k: default index exit $x_sd prints '$(flat "$s_def")', alternate index exit $x_sa prints '$(flat "$s_alt")'; blobs of tracked.txt: HEAD ${b_head:0:12}, default index ${b_def:0:12} (ls-files exit $x_ld), alternate index ${b_alt:0:12} (ls-files exit $x_la)"
bad=''
{ [ "$x_sd" = 0 ] && [ "$x_sa" = 0 ]; } || bad="$bad; status exits $x_sd with the default index and $x_sa with the alternate, not 0 and 0"
[ -z "$s_def" ] || bad="$bad; the default index shows '$(flat "$s_def")', not nothing"
[ "$s_alt" = 'MM tracked.txt' ] || bad="$bad; the alternate index shows '$(flat "$s_alt")', not 'MM tracked.txt'"
{ [ "$x_ld" = 0 ] && [ "$x_la" = 0 ]; } || bad="$bad; ls-files exits $x_ld and $x_la, not 0 and 0"
{ [ -n "$b_head" ] && [ "$b_def" = "$b_head" ]; } || bad="$bad; the default index names blob '${b_def:0:12}', not the committed blob '${b_head:0:12}'"
{ [ -n "$b_alt" ] && [ "$b_alt" != "$b_head" ]; } || bad="$bad; the alternate index names '${b_alt:0:12}', not a blob other than the committed one"
if [ -n "$bad" ] || [ "$EV_PREM" = no ]; then
  fail "S1135 — premise broken (Env 1): ${bad#; }: the arm proves nothing about the reporter"
else
  env_closed "1 (alternate index, red at 22452d2: the default index says nothing, the owner's git reads the alternate; the report is a false due)" 0 GIT_INDEX_FILE '' any "GIT_INDEX_FILE=$EIDX"
  env_carried "1 control, green now (the same clone, the selector unset: the file under info holds nothing back)" no
  { [ -d "$EK" ] && [ -f "$EIDX" ]; } || fail "S1135 Env 1 control: the clone or its alternate index is gone after the run"
fi

# Env 2: one selector in each run, each of them a name that the floor or J48 closes, with a value that is a plausible one. The arms are policy only: a selector that this git ignores still closes (J50). No git call is made at all.
EV_TABLE=(
  "GIT_DIR|GIT_DIR=$MAIN/.git"
  "GIT_COMMON_DIR|GIT_COMMON_DIR=$MAIN/.git"
  "GIT_WORK_TREE|GIT_WORK_TREE=$MAIN"
  "GIT_IMPLICIT_WORK_TREE|GIT_IMPLICIT_WORK_TREE=0"
  "GIT_OBJECT_DIRECTORY (the object directory of the reporter's checkout)|GIT_OBJECT_DIRECTORY=$MAIN/.git/objects"
  "GIT_OBJECT_DIRECTORY (another, empty directory)|GIT_OBJECT_DIRECTORY=$EVFX/objects"
  "GIT_ALTERNATE_OBJECT_DIRECTORIES|GIT_ALTERNATE_OBJECT_DIRECTORIES=$ORIGIN/objects"
  "GIT_GRAFT_FILE|GIT_GRAFT_FILE=$EVFX/graft"
  "GIT_REPLACE_REF_BASE (the default prefix)|GIT_REPLACE_REF_BASE=refs/replace/"
  "GIT_NAMESPACE|GIT_NAMESPACE=sdg-env-ns"
  "GIT_REFERENCE_BACKEND (reftable)|GIT_REFERENCE_BACKEND=reftable"
  "GIT_REF_PARANOIA (1)|GIT_REF_PARANOIA=1"
  "GIT_COMMIT_GRAPH_PARANOIA (0)|GIT_COMMIT_GRAPH_PARANOIA=0"
  "GIT_NO_LAZY_FETCH (0)|GIT_NO_LAZY_FETCH=0"
  "GIT_QUARANTINE_PATH|GIT_QUARANTINE_PATH=$EVFX/quarantine"
  "GIT_TEST_SDG_ENV_ARM (a test-only name that no git knows)|GIT_TEST_SDG_ENV_ARM=1"
  "GIT_TEST_DEFAULT_HASH (a test-only name that git knows)|GIT_TEST_DEFAULT_HASH=sha1"
)
for row in "${EV_TABLE[@]}"; do
  sel="${row#*|}"
  env_closed "2 ${row%%|*}" 0 "${sel%%=*}" '' any "$sel"
done

# Env 3: the evasions. A selector counts as present when it is set and empty, when its value is relative, and when it names what git would use anyway (J47 point 1, falsifier 71; (77) stands).
EV_ODD=(
  "GIT_INDEX_FILE, set and empty|GIT_INDEX_FILE="
  "GIT_DIR, set and empty|GIT_DIR="
  "GIT_NAMESPACE, set and empty|GIT_NAMESPACE="
  "GIT_DIR, relative: the git directory of the reporter's checkout|GIT_DIR=.git"
  "GIT_INDEX_FILE, relative: the default index of the reporter's checkout|GIT_INDEX_FILE=.git/index"
  "GIT_INDEX_FILE, absolute: the default index of the reporter's checkout|GIT_INDEX_FILE=$MAIN/.git/index"
  "GIT_WORK_TREE, relative: the reporter's checkout|GIT_WORK_TREE=."
)
for row in "${EV_ODD[@]}"; do
  sel="${row#*|}"
  env_closed "3 ${row%%|*}" 0 "${sel%%=*}" '' any "$sel"
done

# Env 4: two selectors at once. The one diagnostic names each blocking variable once and prints neither value; a variable that is not set (GIT_DIR, GIT_COMMON_DIR, GIT_WORK_TREE) is not named.
env_closed "4 (two selectors at once: GIT_INDEX_FILE and GIT_NAMESPACE; each named once, neither value printed)" 0 "GIT_INDEX_FILE GIT_NAMESPACE" "sdg-env-index-marker sdg-env-namespace-marker" once \
  "GIT_INDEX_FILE=$EVFX/sdg-env-index-marker" "GIT_NAMESPACE=sdg-env-namespace-marker"
env_unnamed "4 (two selectors at once)" GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE

# Env 5: a valid shallow file, the second read premise. The file names HEAD of env-k: the account's own git, with the selector, traverses HEAD alone, and by default HEAD and its parent. Both rev-list calls exit 0.
ESH="$EVFX/shallow"; EHEAD="$("$G" -C "$EK" rev-parse HEAD 2>&1)"; EPAR="$("$G" -C "$EK" rev-parse HEAD^ 2>&1)"
printf '%s\n' "$EHEAD" > "$ESH"
own_git "$EK" -- rev-list HEAD; t_def="$own_out"; x_td=$own_rc
own_git "$EK" "GIT_SHALLOW_FILE=$ESH" -- rev-list HEAD; t_sh="$own_out"; x_ts=$own_rc
echo "S1135 premise (Env 5): git $GITV; selector GIT_SHALLOW_FILE=${ESH//"$W"/…} (the one line ${EHEAD:0:12}); the account's own git rev-list HEAD in env-k: default exit $x_td traverses $(ids "$t_def"), with the override exit $x_ts traverses $(ids "$t_sh"); the parent is ${EPAR:0:12}"
bad=''
{ [ "$x_td" = 0 ] && [ "$x_ts" = 0 ]; } || bad="$bad; rev-list exits $x_td by default and $x_ts with the override, not 0 and 0"
{ [ "$(printf '%s\n' "$t_def" | grep -c .)" = 2 ] && grep -qx -- "$EPAR" <<<"$t_def"; } || bad="$bad; the default traversal is '$(ids "$t_def")', not HEAD and its parent ${EPAR:0:12}"
[ "$t_sh" = "$EHEAD" ] || bad="$bad; the traversal with the override is '$(ids "$t_sh")', not HEAD alone"
if [ -n "$bad" ]; then
  fail "S1135 — premise broken (Env 5): ${bad#; }: the arm proves nothing about the reporter"
else
  env_closed "5 (a valid shallow file: the owner's git does not traverse the parent)" 0 GIT_SHALLOW_FILE '' any "GIT_SHALLOW_FILE=$ESH"
fi

# Env 6: git's own list of the names of its repository-local variables (J47 point 1, falsifier 73). The fake git (RR_GIT_MODE=inventory) adds one valid name that this git does not list, or makes the one call fail or return what is no list. The arms allow exactly that one call
# before closing; the control with no selector uses the real list and must read both clones, and must have asked for the list once, as the first call. The seam is checked first, at every head: only this check shows that the arms below are red for the reporter and not for the fake git.
shim_inv() { # action git-args... -> $shim_out (standard output) and $shim_rc of the fake git in mode inventory with that action; standard error is dropped
  local sact="$1"; shift
  shim_out="$(env RR_GIT_MODE=inventory RR_INV_ACTION="$sact" "$W/bin/git" "$@" 2>/dev/null)"; shim_rc=$?
}
real_list="$("$G" rev-parse --local-env-vars 2>/dev/null)"; real_rc=$?
bad=''
{ [ "$real_rc" = 0 ] && [ -n "$real_list" ]; } || bad="$bad; this git's own list: exit $real_rc and ${#real_list} bytes"
shim_inv '' rev-parse --local-env-vars
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; no action: exit $shim_rc, and the list is not git's own"
for sact in extra=GIT_SDG_FRESH_SELECTOR 'bad=GIT_BAD NAME' bad=9GIT_BAD bad=GIT_BAD=1; do
  shim_inv "$sact" rev-parse --local-env-vars
  { [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list"$'\n'"${sact#*=}" ]; } || bad="$bad; $sact: exit $shim_rc, and the list is not git's own followed by '${sact#*=}'"
done
shim_inv fail rev-parse --local-env-vars
{ [ "$shim_rc" = 1 ] && [ -z "$shim_out" ]; } || bad="$bad; fail: exit $shim_rc and ${#shim_out} bytes, not 1 and none"
shim_inv failout rev-parse --local-env-vars
{ [ "$shim_rc" = 1 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; failout: exit $shim_rc, and the list is not git's own"
shim_inv empty rev-parse --local-env-vars
{ [ "$shim_rc" = 0 ] && [ -z "$shim_out" ]; } || bad="$bad; empty: exit $shim_rc and ${#shim_out} bytes, not 0 and none"
shim_inv fail -C "$MAIN" rev-parse --show-toplevel
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$MAIN" ]; } || bad="$bad; a call that is not the list, with the action fail: exit $shim_rc, '${shim_out:0:60}'"
shim_out="$(env RR_INV_ACTION=fail "$W/bin/git" rev-parse --local-env-vars 2>/dev/null)"; shim_rc=$?
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; no mode, with an action set: exit $shim_rc, and the list is not git's own"
if [ -n "$bad" ]; then fail "S1135 — fixture: the fake git in mode inventory does not act as the Env 6 arms need: ${bad#; }"
else echo "S1135 information (Env 6 seam): the fake git in mode inventory acts as documented on the call that lists git's $(printf '%s\n' "$real_list" | grep -c .) names of repository-local variables (no action, extra, three malformed records, fail, failout, empty) and on no other call, and without the mode it acts on none"; fi
INV_FRESH=GIT_SDG_FRESH_SELECTOR
env_closed "6a (a valid name that git does not list, listed through the fake git, and set)" 1 "$INV_FRESH" '' any RR_GIT_MODE=inventory "RR_INV_ACTION=extra=$INV_FRESH" "$INV_FRESH=sdg-env-fresh-value"
env_carried "6b control (the same name listed, not set: its absence is green)" yes RR_GIT_MODE=inventory "RR_INV_ACTION=extra=$INV_FRESH"
env_closed "6c (the call of the list fails: exit 1, nothing printed)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=fail
env_closed "6d (the call prints git's own list and then ends with status 1)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=failout
env_closed "6e (the call prints nothing and ends with status 0)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=empty
env_closed "6f (a record that holds a space)" 1 '' 'GIT_BAD' any RR_GIT_MODE=inventory "RR_INV_ACTION=bad=GIT_BAD NAME"
env_closed "6g (a record that starts with a digit)" 1 '' '9GIT_BAD' any RR_GIT_MODE=inventory RR_INV_ACTION=bad=9GIT_BAD
env_closed "6h (a record that holds =)" 1 '' 'GIT_BAD=1' any RR_GIT_MODE=inventory RR_INV_ACTION=bad=GIT_BAD=1
env_carried "6i control (no selector, git's real list)" yes

# Env 7: the inputs that J48 carries (controls, green now: no arm may close). The names of the floor that J48 does not close are the first three, one run each; the others are selectors of J48 outside the floor, and the spellings of GIT_ATTR_NOSYSTEM that J48 accepted.
EV_CARRIED=(
  "GIT_CONFIG_PARAMETERS='sdg.envarm'='1'"
  "GIT_NO_REPLACE_OBJECTS=1"
  "GIT_PREFIX=sub/"
  "GIT_CEILING_DIRECTORIES=$EVFX/no-ceiling"
  "GIT_DISCOVERY_ACROSS_FILESYSTEM=1"
  "GIT_LITERAL_PATHSPECS=1"
  "GIT_GLOB_PATHSPECS=1"
  "GIT_NOGLOB_PATHSPECS=1"
  "GIT_ICASE_PATHSPECS=1"
  "GIT_INDEX_VERSION=2"
  "GIT_DEFAULT_HASH=sha1"
  "GIT_DEFAULT_REF_FORMAT=files"
  "GIT_TEMPLATE_DIR=$EVFX/no-templates"
  "GIT_REFLOG_ACTION=sdg-env-arm"
  "GIT_OPTIONAL_LOCKS=1"
)
for row in "${EV_CARRIED[@]}"; do
  env_carried "7 ${row%%=*} control, green now (carried by J48)" no "$row"
done
for v in '' 0 false true no yes off on TRUE Off; do
  env_carried "7 GIT_ATTR_NOSYSTEM='$v' control, green now (a spelling that J48 accepted)" no "GIT_ATTR_NOSYSTEM=$v"
done

# Env 8 (A108 addendum 9: the view's stops for GIT_ATTR_GLOBAL, GIT_ATTR_SYSTEM and GIT_ATTR_NOSYSTEM go away; red now, the view closes on each): git's own answer decides. The premise of each arm is the owner's git in both clones with the selector:
# exit 0 and no output (asserted, not only printed); the run then reads both clones, due and complete, without `unverifiable:git`. `maybe` is no Boolean: this git takes it as true, and the premise says so for the git that runs.
env_git_fails() { # arm NAME=value... -> the reporter runs once with those variables; git's own answer in each clone is a failure with nothing on standard output, so the run reads both clones and keeps each for unverifiable:git: incomplete, no due line, exit 0 (not the early close of the preflight)
  local arm="$1" bad='' c l; shift
  env_run "$@"
  echo "S1135 Env $arm: git $GITV; selectors $(env_show "$@"); reporter exit $rc, due lines $n_due, inventory calls $n_inv, repository calls $n_repo, report '$(flat "$(printf '%s\n' "${out//"$W"/…}" | cut -c1-70)" | cut -c1-200)'"
  [ "$rc" = 0 ] || bad="$bad; exit $rc, not 0"
  [ "$(printf '%s\n' "$out" | grep -cx 'result=incomplete')" = 1 ] || bad="$bad; the report does not hold one result=incomplete line"
  [ "$n_due" = 0 ] || bad="$bad; $n_due due lines"
  [ "$n_repo" -gt 0 ] || bad="$bad; no repository was read: git's own answer was not applied"
  for c in "$EK" "$EP"; do
    l="$(rr_verdict "$c" | head -n 1)"
    case "$l" in keep\ *) rr_has_reason "$l" unverifiable:git || bad="$bad; $(basename "$c") is kept for another reason: '$(printf '%s' "${l//"$W"/…}" | cut -c1-110)'" ;; *) bad="$bad; $(basename "$c") has no keep line: '$(printf '%s' "${l//"$W"/…}" | cut -c1-90)'" ;; esac
  done
  [ -z "$bad" ] || fail "S1135 Env $arm: ${bad#; }"
  env_leak_check "$arm"
}
for row in "GIT_ATTR_GLOBAL=$EVFX/attr-global" "GIT_ATTR_SYSTEM=$EVFX/attr-system" "GIT_ATTR_NOSYSTEM=maybe"; do
  bad=''; nok=0; nfail=0
  for c in "$EK" "$EP"; do
    own_git "$c" "$row" -- status --porcelain=v1 --untracked-files=normal
    echo "S1135 premise (Env 8 ${row%%=*}): git $GITV; the account's own git status in $(basename "$c") with $(env_show "$row"): exit $own_rc prints '$(flat "$own_out")' on standard output and '$(flat "$own_err")' on standard error"
    if [ -n "$own_out" ]; then bad="$bad; in $(basename "$c") exit $own_rc and '$(flat "$own_out")' on standard output, not nothing"
    elif [ "$own_rc" = 0 ]; then nok=$((nok + 1))
    else nfail=$((nfail + 1)); fi
  done
  # git's own answer decides: a git that takes the value (exit 0 and nothing printed) reads both clones clean; a git that dies on it (this git does on `maybe`: bad boolean environment value) fails each read
  if [ -n "$bad" ] || { [ "$nok" != 2 ] && [ "$nfail" != 2 ]; }; then fail "S1135 — premise broken (Env 8 ${row%%=*}): ${bad#; }${bad:+: }the two clones do not get the same answer from the account's own git (clean: $nok, failed: $nfail): the arm proves nothing about the reporter"
  elif [ "$nok" = 2 ]; then env_carried "8 ${row%%=*} (red now: git's own answer is clean, the run must not close)" no "$row"
  else env_git_fails "8 ${row%%=*} (red now: git's own answer is a failure per clone, the preflight must not close the run before git is asked)" "$row"; fi
done
env_leak_check "8 (after the last arm)"

# Nul (J55, falsifier 83, finding cleanup-git-inventory-nul-accepted; red at the round 14 code: a command substitution drops the NUL, so `GIT_SDG_NUL_HEAD` and `SDGNULTAIL` join into one valid name, GIT_SDG_NUL_HEADSDGNULTAIL, which nothing sets). Premise: the fake git's raw standard output and status.
NUL_A=GIT_SDG_NUL_HEAD; NUL_B=SDGNULTAIL
nul_premise() { # arm A B -> the fake git (mode inventory, action nul=A|B) ends with status 0 and its standard output is git's own list followed by exactly A, one NUL byte, B and one newline; a failure otherwise
  local arm="$1" a="$2" b="$3" rawc want_n rc2
  env RR_GIT_MODE=inventory "RR_INV_ACTION=nul=$a|$b" "$W/bin/git" rev-parse --local-env-vars > "$FIX/shim-raw" 2>/dev/null; rc2=$?
  printf '%s\0%s\n' "$a" "$b" > "$FIX/want-tail"
  want_n="$(wc -c < "$FIX/want-tail" | tr -d ' ')"
  rawc="$(tail -c "$want_n" "$FIX/shim-raw" | od -An -c | tr -s ' ' | tr -d '\n')"
  echo "S1135 premise (Nul $arm): the fake git ends with status $rc2; its last $want_n bytes are:$rawc"
  [ "$rc2" = 0 ] || { fail "S1135 — premise broken (Nul $arm): the fake git ends with status $rc2, not 0"; return 1; }
  tail -c "$want_n" "$FIX/shim-raw" | cmp -s - "$FIX/want-tail" || { fail "S1135 — premise broken (Nul $arm): the last $want_n bytes of the fake git's output are not '$a', NUL, '$b' and a newline"; return 1; }
  [ "$(tr -cd '\0' < "$FIX/want-tail" | wc -c | tr -d ' ')" = 1 ] || { fail "S1135 — premise broken (Nul $arm): the expected bytes do not hold exactly one NUL"; return 1; }
  [ "$(tr -cd '\0' < "$FIX/shim-raw" | wc -c | tr -d ' ')" = 1 ] || { fail "S1135 — premise broken (Nul $arm): the fake git's output does not hold exactly one NUL byte"; return 1; }
  return 0
}
nul_arm() { # arm A B -> the premise, then the run closes with the contract of a closing arm and one inventory call; the would-be joined name is not set (nothing exports it)
  local arm="$1" a="$2" b="$3" vals=''
  nul_premise "$arm" "$a" "$b" || return 0
  [ "${#a}" -lt 4 ] || vals="$a"
  [ "${#b}" -lt 4 ] || vals="$vals${vals:+ }$b"
  env_closed "Nul $arm (a NUL byte inside one record of git's list; the joined name is unset)" 1 '' "$vals" any RR_GIT_MODE=inventory "RR_INV_ACTION=nul=$a|$b"
}
nul_arm "1 (in the middle: A NUL B; red at the round 14 code: the joined name is valid and unset, the run reads both clones)" "$NUL_A" "$NUL_B"
nul_arm "2 (at the start: NUL B; red at the round 14 code: the joined name is B)" "" "$NUL_B"
nul_arm "3 (at the end: A NUL; red at the round 14 code: the joined name is A)" "$NUL_A" ""
nul_arm "4 (alone: NUL; the closing is green at the round 14 code, the one whole line of standard error is not)" "" ""
env_closed "Nul 5 control, green now (a CR at the end of a name)" 1 '' 'GIT_SDG_CR_NAME' any RR_GIT_MODE=inventory "RR_INV_ACTION=$(printf 'bad=GIT_SDG_CR_NAME\r')"
env_closed "Nul 6 control, green now (a high byte inside a name)" 1 '' 'GIT_SDG_HI' any RR_GIT_MODE=inventory "RR_INV_ACTION=$(printf 'bad=GIT_SDG_HI\303\251NAME')"
env_closed "Nul 7 control, green now (a tab inside a name)" 1 '' 'GIT_SDG_TAB' any RR_GIT_MODE=inventory "RR_INV_ACTION=$(printf 'bad=GIT_SDG_TAB\tNAME')"
env_closed "Nul 9 (a blank record: an empty line after git's own list)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=bad=
env_carried "Nul 8 control (the same record shapes without the malformed byte: a valid name that is not set; asked once, first, then read)" yes RR_GIT_MODE=inventory "RR_INV_ACTION=extra=${NUL_A}${NUL_B}"
env_leak_check "Nul (after the last arm)"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1135"
leak_dir_empty "$LEAK" "S1135"
echo "S1135: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
