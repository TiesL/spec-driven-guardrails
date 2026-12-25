#!/usr/bin/env bash
# S946 — A Codex launch starts the child only through codex-role-launch.sh, in a fresh --no-local clone of the invoking branch with the active hooks (#716; AC1, AC7 argv half; A69 addendum 3, A87)
# Covers: F75
#
# Seam: `role-process.sh launch --runtime codex` as a process with the real
# codex-role-launch.sh, a recording route-child.sh, the PATH stubs codex and
# git (test/fixtures/role-process-helpers.sh) and a fixture project whose
# .git/hooks holds a file hook, a symlinked hook and a .sample file. The stub
# codex records its argv, working directory and the state of the clone it
# started in; the Codex argv is checked against the profile file's own Codex
# rows (role-process-profile.py codex-argv), so this case pins no profile
# content (maintainer decision D16 settles that, S748). Red on 7634028: the child runs in
# the invoking checkout, with -s and -C, straight through route-child.sh.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init
rp_fake_route_child
PF="$TEST_REPO_ROOT/test/fixtures/role-process-profile.py"

# a second commit, so the invoking clone holds several loose object files
printf 'two\n' >"$RP_PROJ/two.txt"
git -C "$RP_PROJ" add -A
git -C "$RP_PROJ" commit -q -m "two"

# the invoking clone's hooks: a file, a symlink to a file outside the clone, a .sample
mkdir -p "$RP/hookdir"
HOOKS="$RP_PROJ/.git/hooks"
printf '#!/bin/sh\nprintf "%%s\\n" "$PWD" >>"%s/log/hook-ran.log"\nexit 0\n' "$RP" >"$HOOKS/pre-commit"
chmod +x "$HOOKS/pre-commit"
printf '#!/bin/sh\nexit 0\n' >"$RP/hookdir/commit-msg-real"
chmod +x "$RP/hookdir/commit-msg-real"
ln -s "$RP/hookdir/commit-msg-real" "$HOOKS/commit-msg"
printf '#!/bin/sh\n# invoking-sample-marker\n' >"$HOOKS/custom-hook.sample"
: >"$RP/log/hook-ran.log"

INVOKING_HEAD="$(git -C "$RP_PROJ" rev-parse HEAD)"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_env_set "STUB_TOUCH=leftover.txt"
rp_env_set "STUB_COMMIT_FILE=made-by-child.txt"

# --- launch 1: the argv, the working directory, the clone -----------------------------------------------
rp_launch Developer codex "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S946/launch-exit — launch exited $rp_st: $rp_err"
RUN1="$RP_RUN"
rp_until 20 test -e "$RUN1/exit" || fail "S946/run-ends — no exit sentinel"
[ "$(rp_codex_calls)" = 1 ] || fail "S946/one-child — the Codex stub ran $(rp_codex_calls) times, not once"
CLONE1="$RUN1/clone"
[ -d "$CLONE1" ] || fail "S946/clone-in-run-dir — there is no <run>/clone directory"
[ -d "$CLONE1/.git" ] && [ ! -L "$CLONE1/.git" ] || fail "S946/clone-has-real-git-dir — <run>/clone/.git is not a real directory"
[ "$(git -C "$CLONE1" rev-parse --show-toplevel 2>/dev/null)" = "$(rp_real "$CLONE1")" ] || fail "S946/clone-is-own-top-level — the clone is not its own repository top level"
[ "$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)" = "$(rp_real "$CLONE1")" ] || fail "S946/child-cwd-is-the-clone — the child ran in '$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)', not in the role clone"
[ "$(rp_real "$RP_RUN")" != "$(rp_real "$RP_PROJ")" ] && [ "$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)" != "$(rp_real "$RP_PROJ")" ] || fail "S946/child-not-in-invoking-checkout — the child ran in the invoking checkout"
[ "$(git -C "$RP_PROJ" rev-parse HEAD)" = "$INVOKING_HEAD" ] || fail "S946/invoking-head-unmoved — the launch moved the invoking HEAD"

# argv: the launcher's set, then -m <id>, the profile file's Codex flags, --json -o <run>/report.md -
a="$RP/stub/codex.1.argv"
if [ -f "$a" ]; then
  out="$(python3 -I "$PF" codex-argv Developer "$RP_SDG" "$a" "$(rp_real "$CLONE1/.git")" "$RP_CODEX_MODEL" "$RP_EFFORT" "$RUN1/report.md")"
  [ -z "$out" ] || fail "S946/argv-through-the-launcher — $(printf '%s' "$out" | head -n 4 | tr '\n' ';')"
else
  fail "S946/argv-recorded — no argv recorded for the Codex child"
fi
[ -f "$RP/log/route-child.1.argv" ] && [ "$(cat "$RP/log/route-child.count" 2>/dev/null)" = 1 ] \
  && [ "$(sed -n 1,4p "$RP/log/route-child.1.argv" | tr '\n' ' ')" = "codex -- codex exec " ] \
  || fail "S946/route-child-called-once-by-the-launcher — route-child.sh was not called exactly once as 'codex -- codex exec ...'"
[ "$(sed -n 's/^TMPDIR=//p' "$RP/stub/codex.1.env" | head -n 1)" = "$(rp_real "$CLONE1/.git")/codex-role-tmp" ] \
  || fail "S946/launcher-temp-dir — the child's TMPDIR is not the clone's .git/codex-role-tmp (the real codex-role-launch.sh did not start it)"
grep -qx -- '--ignore-rules' <<<"$(sed -n '2,$p' "$RP/log/route-child.1.argv")" || fail "S946/launcher-inserted-set — no --ignore-rules in the routed argv"
for bad in --continue --last --fork-session fork resume --sandbox --cd; do
  grep -qx -- "$bad" "$a" 2>/dev/null && fail "S946/never-$bad — the Codex child got $bad"
done

# a fresh --no-local clone, on the invoking branch, at its HEAD
git_calls="$(grep -F "clone" "$RP/log/git.log" | grep -c -- '--no-local')"
[ "$git_calls" = 1 ] || fail "S946/no-local-clone-call — $git_calls git clone calls with --no-local, not exactly one"
clone_lines="$(grep -E '^clone	|	clone	' "$RP/log/git.log")"
grep -Eq -- '--shared|--reference|(^|	)-s(	|$)|--local|(^|	)-l(	|$)|--dissociate' <<<"$clone_lines" && fail "S946/no-shared-or-reference-clone — git clone got --shared, --reference or --local"
[ "$(cat "$RP/stub/codex.1.hardlinked" 2>/dev/null)" = 0 ] || fail "S946/objects-not-hardlinked — $(cat "$RP/stub/codex.1.hardlinked" 2>/dev/null) object files in the clone have a link count above 1 (the role's writable .git would reach the invoking clone's objects)"
[ "$(cat "$RP/stub/codex.1.objects" 2>/dev/null || echo 0)" -gt 0 ] || fail "S946/clone-has-objects — no object files seen in the clone (the link-count check proves nothing)"
[ "$(cat "$RP/stub/codex.1.alternates" 2>/dev/null)" = no ] || fail "S946/no-alternates — the clone borrows objects through objects/info/alternates"
[ "$(cat "$RP/stub/codex.1.branch" 2>/dev/null)" = "wip/$RP_WORK_ITEM-fixture" ] || fail "S946/clone-on-invoking-branch — the clone is on '$(cat "$RP/stub/codex.1.branch" 2>/dev/null)'"
[ "$(cat "$RP/stub/codex.1.head" 2>/dev/null)" = "$INVOKING_HEAD" ] || fail "S946/clone-at-invoking-head — the clone started at '$(cat "$RP/stub/codex.1.head" 2>/dev/null)', not at $INVOKING_HEAD"

# the active hooks, as the invoking clone has them; never a .sample
CH="$CLONE1/.git/hooks"
[ -L "$CH/commit-msg" ] && [ "$(readlink "$CH/commit-msg")" = "$RP/hookdir/commit-msg-real" ] || fail "S946/hook-symlink-kept — commit-msg is not the same symlink in the clone"
[ -f "$CH/pre-commit" ] && [ ! -L "$CH/pre-commit" ] && [ -x "$CH/pre-commit" ] && cmp -s "$CH/pre-commit" "$HOOKS/pre-commit" || fail "S946/hook-file-copied — pre-commit is not an executable copy in the clone"
if [ -e "$CH/custom-hook.sample" ]; then
  grep -q 'invoking-sample-marker' "$CH/custom-hook.sample" && fail "S946/hook-sample-not-installed — a .sample file of the invoking clone was copied"
fi
# the hook is live: the child's own commit ran the copied pre-commit in the clone
grep -qxF "$(rp_real "$CLONE1")" "$RP/log/hook-ran.log" 2>/dev/null || fail "S946/hook-ran-in-the-clone — the child's commit did not run the installed pre-commit (log: $(tr '\n' ';' <"$RP/log/hook-ran.log"))"
[ -z "$(git -C "$RP_PROJ" for-each-ref refs/heads | grep -v "wip/$RP_WORK_ITEM-fixture\|refs/heads/main")" ] || fail "S946/invoking-branches-unchanged — the launch added a local branch to the invoking clone"

# --- launch 2: never into a used clone ----------------------------------------------------------------------
[ -e "$CLONE1/leftover.txt" ] || fail "S946/control-child-left-a-file — the control file the child leaves in clone 1 is missing"
rp_env_del STUB_TOUCH
rp_env_del STUB_COMMIT_FILE
rp_launch Developer codex "issue:$RP_WORK_ITEM"
RUN2="$RP_RUN"
rp_until 20 test -e "$RUN2/exit" || fail "S946/second-run-ends — no exit sentinel for the second launch"
[ "$RUN2" != "$RUN1" ] && [ -d "$RUN2/clone" ] || fail "S946/second-launch-new-clone — the second launch has no clone of its own"
[ ! -e "$RUN2/clone/leftover.txt" ] || fail "S946/second-clone-is-fresh — the second clone holds a file the first child left"
[ "$(cat "$RP/stub/codex.2.head" 2>/dev/null)" = "$INVOKING_HEAD" ] || fail "S946/second-clone-at-invoking-head — the second clone started at '$(cat "$RP/stub/codex.2.head" 2>/dev/null)' (the first child's commit is not the invoking HEAD)"
[ "$(cat "$RP/stub/codex.2.cwd" 2>/dev/null)" = "$(rp_real "$RUN2/clone")" ] || fail "S946/second-child-cwd — the second child did not run in its own clone"
[ "$(cat "$RP/stub/codex.2.hardlinked" 2>/dev/null)" = 0 ] || fail "S946/second-objects-not-hardlinked — hardlinked object files in the second clone"
[ -d "$CLONE1/.git" ] && [ -e "$CLONE1/leftover.txt" ] || fail "S946/module-never-deletes-the-clone — the first clone was removed or emptied"

# --- the Claude path is unchanged: no clone, no launcher -------------------------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CLAUDE_MODEL")"
rp_launch Developer claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
[ ! -e "$RP_RUN/clone" ] || fail "S946/claude-no-clone — a Claude run got a role clone"
[ "$(cat "$RP/stub/claude.1.cwd" 2>/dev/null)" = "$(rp_real "$RP_PROJ")" ] || fail "S946/claude-cwd-is-the-top-level — the Claude child left the invoking top level"
grep -qxe '--add-dir' -e '--ignore-rules' "$RP/stub/claude.1.argv" 2>/dev/null && fail "S946/claude-not-through-the-launcher — the Claude argv holds the launcher's inserted set"
[ ! -e "$RP_RUN/codex-home" ] && [ ! -L "$RP_RUN/codex-home" ] || fail "S946/claude-no-codex-home — a Claude run got a codex-home record"

# --- the Codex home record beside the report (#1148 AC7; A136 amendment 3) ----------------------------------
# <run>/codex-home: the resolved path of the home codex-role-launch.sh uses, ${CODEX_HOME:-$HOME/.codex}, and one
# newline. Every home below is a path of this fixture.
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"

# the record of the run in RP_RUN, one '|' per newline
record_text() {
  if [ -f "$RP_RUN/codex-home" ]; then tr '\n' '|' <"$RP_RUN/codex-home"; else printf '<absent>'; fi
}
# home_record <tag> <dir>: the run in RP_RUN holds exactly <dir>, resolved, and one newline
home_record() {
  printf '%s\n' "$(rp_real "$2")" >"$RP/expected-home"
  [ -f "$RP_RUN/codex-home" ] && cmp -s "$RP/expected-home" "$RP_RUN/codex-home" \
    || fail "S946/codex-home-$1 — <run>/codex-home is '$(record_text)', not '$(rp_real "$2")|'"
}
codex_run() {
  rp_launch Developer codex "issue:$RP_WORK_ITEM"
  [ "$rp_st" = 0 ] || fail "S946/codex-home-$1-launch — launch exited $rp_st: $rp_err"
  rp_until 20 test -e "$RP_RUN/exit" || fail "S946/codex-home-$1-ends — no exit sentinel"
}

# the default fixture CODEX_HOME, a directory (launch 1)
RP_RUN="$RUN1"
home_record set "$RC/codexhome"

# a link: the physical path, not the link's
mkdir -p "$RC/real-home"
ln -s "$RC/real-home" "$RC/home-link"
rp_env_set "CODEX_HOME=$RC/home-link"
codex_run link
home_record link "$RC/real-home"

# a relative value resolves in the role clone, where Codex runs: `..` is the run directory
rp_env_set "CODEX_HOME=.."
codex_run relative
home_record relative "$RP_RUN"

# unset, and empty: $HOME/.codex, itself a link here
mkdir -p "$RC/dot-codex-real"
rm -rf "$RC/home/.codex"
ln -s "$RC/dot-codex-real" "$RC/home/.codex"
rp_env_del CODEX_HOME
codex_run unset
home_record unset "$RC/dot-codex-real"
rp_env_set "CODEX_HOME="
codex_run empty
home_record empty "$RC/dot-codex-real"

# no directory there: no path is recorded, nothing is made there, and the run goes on as before
: >"$RC/home-is-a-file"
for spec in "missing:$RC/no-such-home" "file:$RC/home-is-a-file"; do
  tag="${spec%%:*}"
  rp_env_set "CODEX_HOME=${spec#*:}"
  before="$(rp_codex_calls)"
  codex_run "$tag"
  [ ! -s "$RP_RUN/codex-home" ] || fail "S946/codex-home-$tag-no-path — a home that is not a directory is recorded: '$(record_text)'"
  [ "$(rp_codex_calls)" = "$((before + 1))" ] && [ "$(cat "$RP_RUN/exit" 2>/dev/null)" = 0 ] && [ -s "$RP_RUN/report.md" ] \
    || fail "S946/codex-home-$tag-run-unchanged — the child did not run to exit 0 with a report (exit '$(cat "$RP_RUN/exit" 2>/dev/null)')"
done
[ ! -e "$RC/no-such-home" ] || fail "S946/codex-home-missing-not-made — the launch made the missing home"

# --- the source: the launcher is named, the retired Codex line is gone (comments excluded) -------------------------------
if rp_src_code >"$RP/src.txt"; then
  grep -q 'codex-role-launch\.sh' "$RP/src.txt" || fail "S946/source-names-the-launcher — role-process.sh never names codex-role-launch.sh"
  grep -Eq 'CODEX_RESUME_PROBED|exec resume' "$RP/src.txt" && fail "S946/source-no-codex-resume — the source still holds the Codex resume line"
  grep -Eq -- 'sandbox_mode|--sandbox|workspace-write' "$RP/src.txt" && fail "S946/source-no-sandbox — the source sets the sandbox itself (it is codex-role-launch.sh's)"
else
  fail "S946/source-exists — role-process.sh does not exist"
fi

test_done
