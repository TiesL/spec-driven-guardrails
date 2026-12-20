#!/usr/bin/env bash
# S1131 — the reporter judges each candidate by one `git status --porcelain=v1 -z` that runs in the candidate's own folder, with the account's configuration passed through unchanged: the call has no `--git-dir` and no `--work-tree` and sets no `-c`, no untracked-files or submodule override, the variables that select the configuration (`GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM`, `GIT_CONFIG_COUNT`, `GIT_ATTR_NOSYSTEM`) arrive as the reporter's run had them and `GIT_CONFIG_NOSYSTEM` is not set for it, `GIT_OPTIONAL_LOCKS=0` and `GIT_NO_LAZY_FETCH=1` are set, a role clone gets its own such call in its own folder, no `config --show-scope` probe is made, no git call runs in the scan directory or any other repository, and nothing is written (#1065 AC1, AC4, AC12; A108 addendum 9 "Reporter and eligibility" point 4; the scope probe, the scrubbing of inherited configuration and the view closure arms of rule X are retired with the view)
# Covers: F89, F90
#
# The shim of test/fixtures/role-resources-726-git.sh logs every call: the physical working directory, GIT_DIR, GIT_WORK_TREE, the arguments (git-ctx.txt) and the variables that decide which
# configuration, index lock and lazy fetch git uses (git-env.txt, a variable that is not set shows as <unset>). A call "runs in" a folder when its working directory or its last -C is that folder.
# World: three recorded clones of merged items, each otherwise due: a clean one, one with an untracked scratch.md, and a clean holder with a clean launcher-made role clone. The account's
# files are real and carry markers: GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM name files, GIT_CONFIG_COUNT names one command-line setting, and the run's own GIT_ATTR_NOSYSTEM is 1.
# Premises (asserted, exit and output): the owner's git status prints nothing in the clean clone, the holder and the role clone, and `?? scratch.md` in the other. Red now: the reporter's status
# runs from its own directory through `--git-dir` and `--work-tree`, with the account's variables replaced by a closed configuration; the arms that count status calls in the candidate fail first.
# Green now (named so): the verdicts themselves and the absence of writes. Red now as well: no git call outside the checkout and the candidates (the view's git directory lies in the scratch box).
# Not asserted: the order of the calls; the other calls that the reporter makes in a candidate (refs, stash list, rev-list); the form of the lock probe.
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
A9_CASE=S1131
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1131 — role-resources.sh is missing or not executable at the repository root"
unset RR_GIT_MODE RR_INV_ACTION RR_FAIL_PATH RR_STATUS_RC

a9_begin shape
printf '[sdg]\n\tmarker = global\n' > "$W/acct-global.cfg"
printf '[sdg]\n\tmarker = system\n' > "$W/acct-system.cfg"
a9_mk cs-clean; c_clean="$p"
a9_mk cs-dirty; c_dirty="$p"; echo x > "$p/scratch.md"
a9_mk cs-holder; c_holder="$p"; rcl="$(rr_role_clone "$c_holder" "$A9_NI" Developer)"
[ -d "$rcl/.git" ] || fail "S1131 — the fixture could not make the role clone"
ACCT=("GIT_CONFIG_GLOBAL=$W/acct-global.cfg" "GIT_CONFIG_SYSTEM=$W/acct-system.cfg" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=sdg.command GIT_CONFIG_VALUE_0=1)
ok=1
a9_premise "clean clone" "$c_clean" '' "${ACCT[@]}" || ok=0
a9_premise "untracked scratch.md" "$c_dirty" '?? scratch.md' "${ACCT[@]}" || ok=0
a9_premise "holder" "$c_holder" '' "${ACCT[@]}" || ok=0
a9_premise "role clone" "$rcl" '' "${ACCT[@]}" || ok=0
if [ "$ok" != 1 ]; then test_done; exit; fi

a9_run "${ACCT[@]}"
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1
expect_rc 0 "S1131 the run"; expect_result complete "S1131 the run"
a9_verdict "control, green now: the clean clone is due" "$c_clean" due
a9_verdict "control, green now: the clone with an untracked file is kept" "$c_dirty" dirty
a9_verdict "control, green now: the holder with a clean role clone is due" "$c_holder" due

# one status call a candidate, in the candidate's folder, with the arguments of the design and none of the overrides that the view needed
for c in "$c_clean" "$c_dirty" "$c_holder" "$rcl"; do
  n="$(rr_calls_in "$c" status | grep -c .)"
  if [ "$n" != 1 ]; then fail "S1131 (red now: the status runs from the reporter's directory through --git-dir and --work-tree) — expected exactly one status call that runs in $(basename "$c")'s folder, got $n"; continue; fi
  args="$(rr_calls_in "$c" status | awk -F'\t' '{ print $4 }')"
  for want in status --porcelain=v1 -z; do
    case " $args " in *" $want "*) ;; *) fail "S1131 — the status call in $(basename "$c") lacks $want: ${args//"$W"/…}" ;; esac
  done
  for bad in --git-dir --work-tree -c --untracked-files --ignore-submodules --ignored -u --no-optional-locks; do
    case " $args " in *" $bad "*|*" $bad="*) fail "S1131 — the status call in $(basename "$c") carries $bad: ${args//"$W"/…}" ;; esac
  done
  [ "$(rr_env_of "$c" status GIT_OPTIONAL_LOCKS)" = 0 ] || fail "S1131 — the status call in $(basename "$c") runs with GIT_OPTIONAL_LOCKS=$(rr_env_of "$c" status GIT_OPTIONAL_LOCKS), not 0"
  [ "$(rr_env_of "$c" status GIT_NO_LAZY_FETCH)" = 1 ] || fail "S1131 — the status call in $(basename "$c") runs with GIT_NO_LAZY_FETCH=$(rr_env_of "$c" status GIT_NO_LAZY_FETCH), not 1"
  [ "$(rr_env_of "$c" status GIT_CONFIG_GLOBAL)" = "$W/acct-global.cfg" ] || fail "S1131 — the status call in $(basename "$c") runs with a GIT_CONFIG_GLOBAL that is not the account's file: $(rr_env_of "$c" status GIT_CONFIG_GLOBAL | sed "s#$W#…#")"
  [ "$(rr_env_of "$c" status GIT_CONFIG_SYSTEM)" = "$W/acct-system.cfg" ] || fail "S1131 — the status call in $(basename "$c") runs with a GIT_CONFIG_SYSTEM that is not the account's file: $(rr_env_of "$c" status GIT_CONFIG_SYSTEM | sed "s#$W#…#")"
  [ "$(rr_env_of "$c" status GIT_CONFIG_COUNT)" = 1 ] || fail "S1131 — the status call in $(basename "$c") runs with GIT_CONFIG_COUNT=$(rr_env_of "$c" status GIT_CONFIG_COUNT), not the account's 1"
  [ "$(rr_env_of "$c" status GIT_ATTR_NOSYSTEM)" = 1 ] || fail "S1131 — the status call in $(basename "$c") runs with GIT_ATTR_NOSYSTEM=$(rr_env_of "$c" status GIT_ATTR_NOSYSTEM), not the run's 1"
  [ "$(rr_env_of "$c" status GIT_CONFIG_NOSYSTEM)" = '<unset>' ] || fail "S1131 — the status call in $(basename "$c") runs with GIT_CONFIG_NOSYSTEM=$(rr_env_of "$c" status GIT_CONFIG_NOSYSTEM): the reporter set it, the run did not"
done
# every evidence call that runs in a candidate suppresses lazy fetches
for c in "$c_clean" "$c_dirty" "$c_holder" "$rcl"; do
  v="$(rr_env_of "$c" '' GIT_NO_LAZY_FETCH | sort -u | tr '\n' ' ')"
  [ "$v" = '1 ' ] || fail "S1131 — the calls that run in $(basename "$c") have GIT_NO_LAZY_FETCH '${v% }', not only 1"
done
# no scope probe, no view, no call in another repository, no write
[ "$(grep -c -e '--show-scope' "$FIX/git-calls.txt")" = 0 ] || fail "S1131 (red now: rule X's scope probe) — a config --show-scope call was made: $(grep -e '--show-scope' "$FIX/git-calls.txt" | head -n 1 | cut -c1-120)"
nv="$(awk -F'\t' '$2 != "" || $3 != "" || $4 ~ /(^| )--git-dir/ || $4 ~ /(^| )--work-tree/ { n++ } END { print n + 0 }' "$FIX/git-ctx.txt")"
[ "$nv" = 0 ] || fail "S1131 (red now: the view) — $nv git calls name a git directory or a work tree (--git-dir, --work-tree, GIT_DIR or GIT_WORK_TREE)"
foreign="$(rr_ctx_calls "$MAIN" "$c_clean" "$c_dirty" "$c_holder" "$rcl" | awk -F'\t' '$1 == "foreign"' | head -n 3 | cut -c1-160 | tr '\n' '|')"
[ -z "$foreign" ] || fail "S1131 (red now: the view's git directory lies in the reporter's scratch box) — git ran in a repository that is neither the reporter's checkout nor a candidate: $foreign"
a9_quiet "the run"

leak_dir_empty "$LEAK" "S1131"
echo "S1131: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done
