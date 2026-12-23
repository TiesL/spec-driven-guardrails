#!/usr/bin/env bash
# S1107 — a Claude launcher run gives its child a private temporary directory inside the run directory: TMPDIR=<run>/tmp, mode 700, never deleted by the launcher; a symlink or a file at that path is refused; a Codex run keeps .git/codex-role-tmp (#1065 AC7; A108 addendum 1 D6)
# Covers: F90
#
# Seam: `role-process.sh launch` as a process with the PATH stubs of test/fixtures/role-process-helpers.sh and a
# recording route-child.sh that runs the command. The stub claude records its environment and, with STUB_TMPWRITE,
# makes one `mktemp -d` with a file in it (only when TMPDIR is set). The refusal rows call the internal
# `role-process.sh _supervise <run>` on a copy of a finished run with a symlink or a regular file planted at <run>/tmp,
# the same way S745 reaches the supervisor. The last rows (Review round 3) plant `TMPDIR` and `K_DROP` under `env` in a dropped settings source
# (the user file, then the project's .claude/settings.local.json) and in a resume: the child still gets <run>/tmp, and K_DROP is still removed.
# Not asserted: the refusal message and its exit code (only that no child
# starts and that the run does not end well), the 104-byte socket-path limit (a stated residual), and what a real
# `claude -p` does with an exported TMPDIR (the OR46(a) probe of D6, which cannot run here).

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

# child_tmp <n> <runtime-stub>: the TMPDIR line of the n-th recorded child environment.
child_tmp() { sed -n 's/^TMPDIR=//p' "$RP/stub/$2.$1.env" | head -n 1; }
mode_of() { ls -ld "$1" 2>/dev/null | cut -c1-10; }

# --- a Claude run: the child's TMPDIR is <run>/tmp, a private directory under the clone's git directory ---------------
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_TMPWRITE=1"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S1107 — launch exited $rp_st: $rp_err"
RUN1="$RP_RUN"
rp_until 20 test -e "$RUN1/exit" || fail "S1107 — the run has no exit sentinel"
[ "$(rp_claude_calls)" = 1 ] || fail "S1107 — the Claude stub ran $(rp_claude_calls) times, not once"
want="$(rp_real "$RUN1")/tmp"
got="$(child_tmp 1 claude)"
[ -n "$got" ] || fail "S1107 — the child has no TMPDIR in its environment (the launcher sets none)"
[ "$(rp_real "${got:-/nonexistent}")" = "$want" ] || fail "S1107 — the child's TMPDIR is '$got', not the run's tmp directory $want"
[ -d "$RUN1/tmp" ] && [ ! -L "$RUN1/tmp" ] || fail "S1107 — <run>/tmp is not a real directory after the run"
[ "$(mode_of "$RUN1/tmp")" = "drwx------" ] || fail "S1107 — <run>/tmp has mode $(mode_of "$RUN1/tmp"), not drwx------ (700)"
case "$want" in "$(rp_real "$RP_PROJ/.git")"/sdg-runs/*) ;; *) fail "S1107 — the temporary directory $want is not inside the pipeline clone's git directory" ;; esac
made="$(cat "$RP/stub/claude.1.mktemp" 2>/dev/null)"
[ -n "$made" ] || fail "S1107 — the stub's mktemp -d left no record (TMPDIR was not set for the child)"
case "$(rp_real "${made:-/nonexistent}")" in "$want"/*) ;; *) fail "S1107 — a directory made with mktemp -d lies at '$made', not inside $want" ;; esac
[ -f "$made/scratch.txt" ] || fail "S1107 — the role's scratch file did not survive the end of the run: the launcher deleted it"
rp_wait "$RUN1"
[ "$rp_l1" = "done" ] || fail "S1107 — the run is '$rp_l1', not done"
[ -f "$made/scratch.txt" ] && [ -d "$RUN1/tmp" ] || fail "S1107 — wait removed the run's temporary directory"
[ -z "$(git -C "$RP_PROJ" status --porcelain)" ] || fail "S1107 — the role's scratch shows up in the project tree: $(git -C "$RP_PROJ" status --porcelain | head -n 2)"

# --- the caller's own TMPDIR is not handed down: the child's scratch never lands there -------------------------------------
rp_reset_logs
mkdir -p "$RP/caller-tmp"
rp_env_set "TMPDIR=$RP/caller-tmp"
rp_launch QA claude "issue:$RP_WORK_ITEM"
RUN2="$RP_RUN"
rp_until 20 test -e "$RUN2/exit" || fail "S1107 — the second run has no exit sentinel"
[ "$RUN2" != "$RUN1" ] || fail "S1107 — the second launch reused the first run directory"
got2="$(child_tmp 1 claude)"
[ -n "$got2" ] && [ "$(rp_real "$got2")" = "$(rp_real "$RUN2")/tmp" ] \
  || fail "S1107 — with the caller's TMPDIR set the child's TMPDIR is '$got2', not the run's own tmp directory"
made2="$(cat "$RP/stub/claude.1.mktemp" 2>/dev/null)"
[ -n "$made2" ] || fail "S1107 — the second child made no scratch directory (it got no TMPDIR)"
case "$(rp_real "${made2:-/nonexistent}")" in "$(rp_real "$RUN2")/tmp"/*) ;; *) fail "S1107 — the child's scratch lies at '$made2', not under its own run's tmp directory (the caller's TMPDIR was handed down)" ;; esac
[ -z "$(ls -A "$RP/caller-tmp")" ] || fail "S1107 — something was left in the caller's TMPDIR: $(ls -A "$RP/caller-tmp" | head -n 3 | tr '\n' ' ')"
[ -d "$RUN1/tmp" ] && [ -d "$RUN2/tmp" ] || fail "S1107 — each run keeps its own tmp directory"
rp_env_del TMPDIR

# --- a Reviewer's scratch is outside the tree the Reviewer is checked against --------------------------------------------
rp_reset_logs
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
rp_launch Reviewer claude "pr:42"
RUN3="$RP_RUN"
rp_until 20 test -e "$RUN3/exit" || fail "S1107 — the Reviewer run has no exit sentinel"
rp_wait "$RUN3"
[ "$rp_l1" = "done" ] || fail "S1107 — a Reviewer that writes only to its TMPDIR is '$rp_l1', not done (the scratch counts as a tree change)"
made3="$(cat "$RP/stub/claude.1.mktemp" 2>/dev/null)"
case "$(rp_real "${made3:-/nonexistent}")" in "$(rp_real "$RUN3")/tmp"/*) ;; *) fail "S1107 — the Reviewer's scratch lies at '$made3', not under its run's tmp directory" ;; esac

# --- refusals: a symlink or a regular file at <run>/tmp; no child starts, nothing outside the run is touched -------------
mkdir -p "$RP/victim"
echo keep >"$RP/victim/canary"
victim_mode="$(mode_of "$RP/victim")"
for kind in symlink file; do
  rp_reset_logs
  c="$RP/refuse-$kind"
  cp -R "$RUN1" "$c"
  rm -rf "$c/tmp" "$c/exit" "$c/stream.jsonl" "$c/report.md" "$c/stderr.log" "$c/tree-after" "$c/exit.tmp"
  case "$kind" in
    symlink) ln -s "$RP/victim" "$c/tmp" ;;
    file) echo not-a-directory >"$c/tmp" ;;
  esac
  (cd "$RP_PROJ" && env -i "${RP_ENV[@]}" "$RP_SCRIPT" _supervise "$c") >"$RP/refuse.out" 2>"$RP/refuse.err"
  st=$?
  [ "$(rp_claude_calls)" = 0 ] || fail "S1107/$kind — the child was started although <run>/tmp is a $kind"
  code="$(head -n 1 "$c/exit" 2>/dev/null)"
  case "$code" in
    "" | 0) [ "$st" != 0 ] || fail "S1107/$kind — the run ended well (exit sentinel '${code:-none}', status $st) although <run>/tmp is a $kind" ;;
  esac
done
[ "$(cat "$RP/victim/canary")" = keep ] && [ "$(ls -A "$RP/victim" | tr '\n' ' ')" = "canary " ] \
  || fail "S1107/symlink — the supervisor wrote into the symlink's target outside the run"
[ "$(mode_of "$RP/victim")" = "$victim_mode" ] || fail "S1107/symlink — the supervisor changed the mode of the symlink's target"
[ "$(cat "$RP/refuse-file/tmp")" = not-a-directory ] || fail "S1107/file — the supervisor changed the regular file at <run>/tmp"

# --- control: a Codex run keeps its own temporary directory and gets no <run>/tmp ---------------------------------------
rp_reset_logs
rp_env_del STUB_TMPWRITE
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
RUN4="$RP_RUN"
rp_until 20 test -e "$RUN4/exit" || fail "S1107/codex — the Codex run has no exit sentinel"
[ "$(child_tmp 1 codex)" = "$(rp_real "$RUN4/clone/.git")/codex-role-tmp" ] \
  || fail "S1107/codex — the Codex child's TMPDIR is '$(child_tmp 1 codex)', not the role clone's .git/codex-role-tmp"
[ ! -e "$RUN4/tmp" ] || fail "S1107/codex — a Codex run got a <run>/tmp directory too"

# --- a dropped settings source that names TMPDIR under env cannot take the launcher's TMPDIR from the child: launch and resume --------------------
# Review round 3, finding claude-dropped-env-scrub-removes-role-tmpdir. The keys that the dropped sources (the user file and the project's
# .claude/settings.local.json) name under env are removed from the child's inherited environment (A69 addendum 6). What the launcher itself sets
# for the child, its private TMPDIR, is applied after those removals and wins over them, for a launch and for a resume (the route switch already
# does, S1120). The ordinary removal of another key that the same source names (K_DROP) must keep working.
USER_FILE="$RC/cfg/settings.json"; LOCAL_TOP="$RP_PROJ/.claude/settings.local.json"
mkdir -p "$(dirname "$USER_FILE")" "$RP_PROJ/.claude" "$RP/caller-tmp"
printf '**/.claude/settings.local.json\n' >>"$RP_PROJ/.gitignore"
git -C "$RP_PROJ" add -A && git -C "$RP_PROJ" commit -q -m "ignore the local settings file" || fail "S1107 — the fixture could not commit the ignore rule of the local settings file"
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
plant_tmp() { printf '{"env": {"TMPDIR": "/dropped-elsewhere/tmp", "K_DROP": "from-file"}}\n' >"$1"; }
dropped_tmp_check() { # tag run-dir call-number -> the child of that call got its own run's tmp directory, and the ordinary removal still works
  local tag="$1" run="$2" n="$3" want got made
  want="$(rp_real "$run")/tmp"
  got="$(child_tmp "$n" claude)"
  if [ -z "$got" ]; then
    fail "S1107/$tag — the child has no TMPDIR: a dropped settings source names TMPDIR under env and the removal took away the private directory that the launcher itself set (what the launcher sets is applied after the removals)"
  else
    [ "$(rp_real "$got")" = "$want" ] || fail "S1107/$tag — the child's TMPDIR is '$got', not the run's own tmp directory $want"
    [ "$(mode_of "$run/tmp")" = "drwx------" ] || fail "S1107/$tag — <run>/tmp has mode $(mode_of "$run/tmp"), not drwx------ (700)"
    made="$(cat "$RP/stub/claude.$n.mktemp" 2>/dev/null)"
    if [ -z "$made" ]; then fail "S1107/$tag — the child's mktemp -d left no record"
    else case "$(rp_real "$made")" in "$want"/*) ;; *) fail "S1107/$tag — a directory made with mktemp -d lies at '$made', not inside $want" ;; esac; fi
  fi
  if grep -q '^K_DROP=' "$RP/stub/claude.$n.env" 2>/dev/null; then fail "S1107/$tag — the child still holds K_DROP: the removal of a key that a dropped source names under env no longer works"; fi
}
rp_env_set "STUB_TMPWRITE=1"; rp_env_set "K_DROP=parent"; rp_env_set "TMPDIR=$RP/caller-tmp"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

rp_reset_logs
plant_tmp "$USER_FILE"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S1107/dropped-user — launch exited $rp_st: $rp_err"
RUN5="$RP_RUN"
rp_until 20 test -e "$RUN5/exit" || fail "S1107/dropped-user — the run has no exit sentinel"
dropped_tmp_check dropped-user "$RUN5" 1
rm -f "$USER_FILE"

rp_reset_logs
plant_tmp "$LOCAL_TOP"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S1107/dropped-local — launch exited $rp_st: $rp_err"
RUN6="$RP_RUN"
rp_until 20 test -e "$RUN6/exit" || fail "S1107/dropped-local — the run has no exit sentinel"
dropped_tmp_check dropped-local "$RUN6" 1
rm -f "$LOCAL_TOP"

rp_reset_logs
plant_tmp "$USER_FILE"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S1107/dropped-resume — the first launch exited $rp_st: $rp_err"
RUN7="$RP_RUN"
rp_until 20 test -e "$RUN7/exit" || fail "S1107/dropped-resume — the first run has no exit sentinel"
rp_wait "$RUN7"
[ "$rp_l1" = "done" ] || fail "S1107/dropped-resume — the first run is '$rp_l1', not done"
rp_run resume "$RUN7" "$RP/prompts/cont.md"
[ "$rp_st" = 0 ] || fail "S1107/dropped-resume — resume exited $rp_st: $rp_all"
RUN8="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
case "$RUN8" in /*) ;; *) RUN8="$RP_CWD/$RUN8" ;; esac
rp_until 30 test -e "$RUN8/exit" || fail "S1107/dropped-resume — the resumed run has no exit sentinel"
grep -qx -- '--resume' "$RP/stub/claude.2.argv" 2>/dev/null || fail "S1107/dropped-resume — the resumed child has no --resume (fixture)"
dropped_tmp_check dropped-resume "$RUN8" 2
rm -f "$USER_FILE"
[ -z "$(ls -A "$RP/caller-tmp")" ] || fail "S1107/dropped — something was left in the caller's TMPDIR: $(ls -A "$RP/caller-tmp" | head -n 3 | tr '\n' ' ')"

test_done
