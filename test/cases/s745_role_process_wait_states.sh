#!/usr/bin/env bash
# S745 — `wait` reports one state and classifies how a run ended: running, done, halt, failed, supervisor-gone, tree-changed (#716; AC4)
# Covers: F75, F91
#
# Seam: `role-process.sh wait <run>` on runs made by `launch` with stub
# children. The wrapper's exit 3 and 4 come from the real route-child.sh
# (SDG_ROUTE_PROBE failing, a Codex config without caveman), exit 2 from a
# recording copy. Each `wait` is a new process, so a repeat is a restart; the
# run directory is snapshotted to show `wait` changes nothing. A child that
# exits 3 itself is the control for "halt". Red on this head: role-process.sh
# does not exist.
# Amendment #1069 (AC6; F91 item 4; A69 addendum 5): a stub `claude` that rejects
# `--setting-sources` (usage error on stderr, no stdout, exit 1) makes `wait` report
# `failed reason=exit` with that error, and the stub was called exactly once, with the flag.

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

snap() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 shasum 2>/dev/null; ls -la . | sed 1d) | shasum | cut -d' ' -f1; }

# state_is <name> <run> <word> [word...] : line 1 starts with the first word
# and holds each further word.
state_is() {
  local name="$1" run="$2" first="$3" w
  shift 3
  rp_wait "$run"
  [ "$rp_st" = 0 ] || fail "S745/$name-exit — wait exited $rp_st (a reported state is exit 0): $rp_err"
  case "$rp_l1" in "$first"*) ;; *) fail "S745/$name-state — line 1 is '$rp_l1', expected '$first...'" ;; esac
  for w in "$@"; do
    case "$rp_l1" in *"$w"*) ;; *) fail "S745/$name-word-$w — line 1 '$rp_l1' lacks '$w'" ;; esac
  done
}

# --- running, then done, with repeat safety --------------------------------------------
rp_env_set "STUB_HOLD=$RP/hold-release"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "SDG_RUN_WAIT_SECONDS=1"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call 1
state_is running "$RP_RUN" running
[ "$rp_l1" = running ] || fail "S745/running-line-exact — line 1 is not exactly 'running': '$rp_l1'"
: >"$RP/hold-release"
rp_env_set "SDG_RUN_WAIT_SECONDS=30"
rp_until 20 test -e "$RP_RUN/exit"
state_is "done" "$RP_RUN" "done"
[ "$rp_l1" = "done" ] || fail "S745/done-line-exact — line 1 is not exactly 'done': '$rp_l1'"
before="$(snap "$RP_RUN")"
first_out="$rp_out"
RP_CWD="$RP_PROJ/sub/dir"
rp_wait "$RP_RUN"
RP_CWD="$RP_PROJ"
[ "$rp_out" = "$first_out" ] || fail "S745/restart-same-answer — wait from a fresh process in another directory printed something else"
[ "$(snap "$RP_RUN")" = "$before" ] || fail "S745/wait-changes-nothing — wait changed files in the run directory"
rm -f "$RP/hold-release"
rp_env_del STUB_HOLD

# --- failed: exit, no-report, marker (each with the reason word) ----------------------------
rp_reset_logs
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_EXIT=1"
rp_env_set "STUB_STDERR=err-line-1\nerr-line-2\nerr-line-3\nerr-line-4\nerr-line-5\nerr-line-6\nerr-line-7\n"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is failed-exit "$RP_RUN" failed reason=exit
for n in 3 4 5 6 7; do
  grep -q "err-line-$n" <<<"$rp_out" || fail "S745/failed-exit-last-stderr-$n — err-line-$n of the last five stderr lines is not printed"
done
grep -q 'err-line-1' <<<"$rp_out" && fail "S745/failed-exit-only-last-five — err-line-1 is printed (only the last five lines)"
rp_env_del STUB_EXIT
rp_env_del STUB_STDERR

# #1069 AC6 (F91 item 4, A69 addendum 5 "Fail closed"): a `claude` that rejects
# --setting-sources (usage error on stderr, no stdout, exit 1, as the real CLI) ends the run
# failed reason=exit with its error, after exactly one call that carried the flag: no retry
# without it, no fallback. On a launcher without the flag the stub runs normally (done): red.
rp_reset_logs
rp_env_set "STUB_REJECT_FLAG=--setting-sources"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S745/unsupported-cli-launch-exit — launch exited $rp_st: $rp_err"
rp_until 20 test -e "$RP_RUN/exit" || fail "S745/unsupported-cli-run-ends — no exit sentinel"
state_is unsupported-cli-failed "$RP_RUN" failed reason=exit
[ "$(cat "$RP_RUN/exit" 2>/dev/null)" = 1 ] || fail "S745/unsupported-cli-exit-1 — the exit sentinel holds '$(cat "$RP_RUN/exit" 2>/dev/null)', not the CLI's 1"
grep -qF -- "error: unknown option '--setting-sources'" "$RP_RUN/stderr.log" 2>/dev/null || fail "S745/unsupported-cli-error-in-stderr-log — stderr.log lacks the CLI's usage error"
grep -qF -- "error: unknown option '--setting-sources'" <<<"$rp_out" || fail "S745/unsupported-cli-error-printed — wait does not print the CLI's usage error: $rp_out"
[ "$(rp_claude_calls)" = 1 ] || fail "S745/unsupported-cli-one-call — the claude CLI was called $(rp_claude_calls) times, expected exactly once (no retry without the flag)"
d="$(rp_setting_sources_problem "$RP/stub/claude.1.argv")"
[ -z "$d" ] || fail "S745/unsupported-cli-call-carries-flag — the one call must carry '--setting-sources project': $d"
[ ! -s "$RP_RUN/stream.jsonl" ] || fail "S745/unsupported-cli-no-session-output — the rejected call left stream output (fixture fidelity)"
rp_env_del STUB_REJECT_FLAG

rp_reset_logs
rp_env_set "STUB_NOSTREAM=1"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is failed-no-report "$RP_RUN" failed reason=no-report
rp_env_del STUB_NOSTREAM

printf 'Just a heading, no marker.\n%s\n' "$(tail -n +2 "$(rp_report QA "$RP_CLAUDE_MODEL")")" >"$RP/prompts/nomarker.md"
rp_env_set "STUB_RESULT=$RP/prompts/nomarker.md"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is failed-first-line-not-marker "$RP_RUN" failed reason=marker

printf '%s\nbody\n' "$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role Architect --model "$RP_CLAUDE_MODEL")" >"$RP/prompts/otherstage.md"
rp_env_set "STUB_RESULT=$RP/prompts/otherstage.md"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is failed-other-stage-marker "$RP_RUN" failed reason=marker
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# the child itself exits 3 with a stream: failed, never halt (the wrapper's codes can be the child's)
rp_reset_logs
rp_env_set "STUB_EXIT=3"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is child-exit-3-is-failed "$RP_RUN" failed
case "$rp_l1" in halt*) fail "S745/child-exit-3-not-halt — a child's own exit 3 with output was reported as halt" ;; esac
rp_env_del STUB_EXIT

# --- supervisor gone ----------------------------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_HOLD=$RP/hold-release"
rp_env_set "SDG_RUN_WAIT_SECONDS=3"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call 1
pids="$(rp_supervisor_pids "$RP_RUN")"
[ -n "$pids" ] || fail "S745/supervisor-process-visible — no '_supervise' process for the run (A69 names role-process.sh _supervise <run> under nohup)"
for p in $pids; do kill -9 "$p" 2>/dev/null; done
sleep 0.5
rp_wait "$RP_RUN"
case "$rp_l1" in failed*supervisor-gone*) ;; *) fail "S745/supervisor-gone — line 1 is '$rp_l1', expected 'failed ... supervisor-gone'" ;; esac
rp_env_del STUB_HOLD
rp_env_set "SDG_RUN_WAIT_SECONDS=30"
rp_cleanup
rm -f "$RP/hold-release"

# --- Reviewer: tree or HEAD changed ------------------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
rp_launch Reviewer claude "pr:42"
rp_until 20 test -e "$RP_RUN/exit"
state_is reviewer-unchanged-is-done "$RP_RUN" "done"

rp_env_set "STUB_TOUCH=changed.txt"
rp_launch Reviewer claude "pr:42"
rp_until 20 test -e "$RP_RUN/exit"
state_is reviewer-tree-changed "$RP_RUN" failed tree-changed
grep -q 'changed.txt' <<<"$rp_out" || fail "S745/tree-changed-lists-paths — the changed path changed.txt is not printed"
rm -f "$RP_PROJ/changed.txt"
rp_env_del STUB_TOUCH

head_before="$(git -C "$RP_PROJ" rev-parse HEAD)"
rp_env_set "STUB_COMMIT=1"
rp_launch Reviewer claude "pr:42"
rp_until 20 test -e "$RP_RUN/exit"
state_is reviewer-head-changed "$RP_RUN" failed tree-changed
head_after="$(git -C "$RP_PROJ" rev-parse HEAD)"
grep -q "$head_before" <<<"$rp_out" && grep -q "$head_after" <<<"$rp_out" \
  || fail "S745/tree-changed-prints-both-heads — the output does not hold both HEAD values (a clean-tree commit must be caught)"
rp_env_del STUB_COMMIT
printf '%s' "$RP_RUN" >"$RP/head-changed-run"

# control: a non-Reviewer run that changes the tree is not tree-changed
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_TOUCH=changed2.txt"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is qa-tree-change-is-done "$RP_RUN" "done"
rm -f "$RP_PROJ/changed2.txt"
rp_env_del STUB_TOUCH

# --- halt: the wrapper's own exits 2, 3 and 4, no stream event ------------------------------------------
rp_reset_logs
rp_fake_route_child
rp_env_set "FAKE_RC_EXIT=2"
rp_env_set "FAKE_RC_MSG=usage fixture"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is halt-exit-2 "$RP_RUN" "halt wrapper-exit=2"
[ "$rp_l1" = "halt wrapper-exit=2" ] || fail "S745/halt-exit-2-line-exact — line 1 is '$rp_l1'"
first_err="$(sed -n 1p "$RP_RUN/stderr.log" 2>/dev/null)"
[ -n "$first_err" ] && grep -qF -- "$first_err" <<<"$rp_out" || fail "S745/halt-prints-wrapper-line — the wrapper's first stderr line is not printed"
rp_env_del FAKE_RC_EXIT
rp_env_del FAKE_RC_MSG
cp "$TEST_REPO_ROOT/route-child.sh" "$RP_SDG/route-child.sh"
rc_answer yes
echo 1 >"$RC/probe.exit"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is halt-exit-3 "$RP_RUN" "halt wrapper-exit=3"
[ "$rp_l1" = "halt wrapper-exit=3" ] || fail "S745/halt-exit-3-line-exact — line 1 is '$rp_l1'"
first_err="$(sed -n 1p "$RP_RUN/stderr.log" 2>/dev/null)"
[ -n "$first_err" ] && grep -qF -- "$first_err" <<<"$rp_out" || fail "S745/halt-exit-3-wrapper-line — the wrapper's first stderr line is not printed"
before_calls="$(rp_claude_calls)"
echo 0 >"$RC/probe.exit"
rc_codex_config openai
# a Codex child runs in a fresh clone (A69 addendum 3), where the wrapper reads the adoption answer from the
# committed tree: the answer set above must be committed to reach it
git -C "$RP_PROJ" add -A
git -C "$RP_PROJ" commit -q --allow-empty -m "answer yes for the Codex halt"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
state_is halt-exit-4 "$RP_RUN" "halt wrapper-exit=4"
[ "$rp_l1" = "halt wrapper-exit=4" ] || fail "S745/halt-exit-4-line-exact — line 1 is '$rp_l1' (the launcher passes the wrapper's exit 4 through; it is neither drift nor a fetch failure)"
first_err="$(sed -n 1p "$RP_RUN/stderr.log" 2>/dev/null)"
[ -n "$first_err" ] && grep -qF -- "$first_err" <<<"$rp_out" || fail "S745/halt-exit-4-wrapper-line — the wrapper's first stderr line is not printed for the Codex halt"
[ "$(rp_codex_calls)" = 0 ] || fail "S745/halt-starts-no-child — the Codex child ran after the wrapper refused"
[ "$(rp_claude_calls)" = "$before_calls" ] || fail "S745/halt-starts-no-claude-child — a Claude child ran after the wrapper refused"

test_done
