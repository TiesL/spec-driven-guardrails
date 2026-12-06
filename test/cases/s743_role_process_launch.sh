#!/usr/bin/env bash
# S743 — A launch starts the role as one detached, routed process fed from a file, with no stdin stall (#716; AC1, AC2 mechanical half)
# Covers: F75
#
# Seam: `role-process.sh launch` as a process, with PATH stubs for claude,
# codex and gh, a recording copy of route-child.sh (and the real one for the
# routed/off pair), and a fixture project on a work-item branch. Nothing here
# starts a real model. The Codex child runs through the real codex-role-launch.sh
# in <run>/clone (A69 addendum 3). Red on this head: role-process.sh does not exist.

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

[ -x "$RP_SCRIPT" ] || fail "S743/exists — role-process.sh is missing or not executable in the clone"

# --- Claude launch, child held so the launch must return without waiting -----
rp_fake_route_child
rp_env_set "STUB_HOLD=$RP/hold-release"
rm -f "$RP/hold-release"
rp_report QA "$RP_CLAUDE_MODEL" >"$RP/rep-path"
rp_env_set "STUB_RESULT=$(cat "$RP/rep-path")"
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S743/claude-launch-exit — launch exited $rp_st: $rp_err"
[ -d "$RP_RUN" ] || fail "S743/claude-run-dir — run= names no directory: '$RP_RUN'"
case "$(rp_real "$RP_RUN")" in
  "$(rp_real "$RP_PROJ")"/.git/sdg-runs/"$RP_WORK_ITEM"/*) ;;
  *) fail "S743/claude-run-location — run dir is not under <git-common-dir>/sdg-runs/<issue>/: '$RP_RUN'" ;;
esac
grep -Eq '^[0-9]+-Test-[0-9a-f]{16}$' <<<"$(basename "$RP_RUN")" \
  || fail "S743/claude-run-stage — run dir name is not <seq>-Test-<16 hex digits>: '$RP_RUN'"
grep -Eq '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' <<<"$RP_SESSION" \
  || fail "S743/claude-session-line — no session=<uuid> line for a Claude launch: '$RP_SESSION'"
rp_until 10 rp_have_claude_call 1 || fail "S743/claude-child-started — the stub claude never started"
[ ! -e "$RP_RUN/exit" ] || fail "S743/launch-returned-without-waiting — exit exists while the child is held"
[ -f "$RP_RUN/prompt.md" ] || fail "S743/prompt-md — no prompt.md in the run dir"
[ -f "$RP_RUN/meta" ] || fail "S743/meta — no meta in the run dir"
d="$(rp_stdin_eq QA "$RP_PROMPT" "$RP_RUN/prompt.md" S743/prompt-md-is-the-brief-then-block)"
[ -z "$d" ] || fail "$d (prompt.md is the brief then the launcher's marker block, D11)"
d="$(rp_stdin_eq QA "$RP_PROMPT" "$RP/stub/claude.1.stdin" S743/claude-stdin-is-the-brief-then-block)"
[ -z "$d" ] || fail "$d (the child's stdin is the brief then the launcher's marker block, D11)"
a="$RP/stub/claude.1.argv"
[ -f "$a" ] || a=/dev/null
if [ -f "$RP/log/route-child.1.argv" ]; then
  [ "$(sed -n 1p "$RP/log/route-child.1.argv")" = claude ] && [ "$(sed -n 2p "$RP/log/route-child.1.argv")" = -- ] && [ "$(sed -n 3p "$RP/log/route-child.1.argv")" = claude ] \
    || fail "S743/claude-through-wrapper — route-child.sh was not called as 'claude -- claude ...': $(tr '\n' ' ' <"$RP/log/route-child.1.argv")"
else
  fail "S743/claude-through-wrapper — route-child.sh was never called"
fi
grep -qx -- '-p' "$a" || fail "S743/claude-print-mode — no -p in the child's argv"
grep -qx -- '--output-format' "$a" && grep -qx -- 'stream-json' "$a" || fail "S743/claude-stream-json — no --output-format stream-json"
grep -qx -- '--verbose' "$a" || fail "S743/claude-verbose — no --verbose (stream-json needs it)"
grep -qx -- '--session-id' "$a" && grep -qx -- "$RP_SESSION" "$a" || fail "S743/claude-session-id — the printed session id is not the child's --session-id"
grep -qx -- '--model' "$a" && grep -qx -- "$RP_CLAUDE_MODEL" "$a" || fail "S743/claude-model — --model $RP_CLAUDE_MODEL missing"
[ "$a" != /dev/null ] && grep -q 'ROLE SESSION' "$a" && fail "S743/no-positional-prompt — the prompt text is in argv, not on stdin"
for bad in --continue --last --fork-session fork; do
  [ "$a" != /dev/null ] && grep -qx -- "$bad" "$a" && fail "S743/never-$bad — the Claude child got $bad"
done
[ "$(cat "$RP/stub/claude.1.cwd" 2>/dev/null)" = "$(cd "$RP_PROJ" && pwd -P)" ] || fail "S743/child-cwd-top-level — the child did not run from the git top level: $(cat "$RP/stub/claude.1.cwd" 2>/dev/null)"
[ -z "$(git -C "$RP_PROJ" status --porcelain)" ] || fail "S743/run-dir-untracked — git status is not clean with a run dir present"
# release the child: the run must end with an exit sentinel and no stdin warning
: >"$RP/hold-release"
rp_until 20 test -e "$RP_RUN/exit" || fail "S743/run-ends — no exit sentinel after the child was released"
[ -f "$RP_RUN/stderr.log" ] || fail "S743/stderr-log — no stderr.log in the run dir"
grep -q 'no stdin data received' "$RP_RUN/stderr.log" 2>/dev/null && fail "S743/no-stdin-stall — the child's log holds the stdin warning (AC2)"
[ -f "$RP_RUN/stream.jsonl" ] || fail "S743/stream-jsonl — no stream.jsonl in the run dir"
rm -f "$RP/hold-release"

# --- Codex launch -------------------------------------------------------------
rp_reset_logs
rp_env_del STUB_HOLD
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S743/codex-launch-exit — launch exited $rp_st: $rp_err"
grep -q '^session=' <<<"$rp_out" && fail "S743/codex-no-session-line — a Codex launch printed a session id it did not assign"
[ -d "$RP_RUN" ] || fail "S743/codex-run-dir — run= names no directory: '$RP_RUN'"
rp_until 10 rp_have_codex_call 1 || fail "S743/codex-child-started — the stub codex never started"
a="$RP/stub/codex.1.argv"
[ -f "$a" ] || a=/dev/null
if [ -f "$RP/log/route-child.1.argv" ]; then
  [ "$(sed -n 1p "$RP/log/route-child.1.argv")" = codex ] && [ "$(sed -n 2p "$RP/log/route-child.1.argv")" = -- ] && [ "$(sed -n 3p "$RP/log/route-child.1.argv")" = codex ] && [ "$(sed -n 4p "$RP/log/route-child.1.argv")" = exec ] \
    || fail "S743/codex-through-wrapper — route-child.sh was not called as 'codex -- codex exec ...': $(tr '\n' ' ' <"$RP/log/route-child.1.argv")"
else
  fail "S743/codex-through-wrapper — route-child.sh was never called"
fi
[ "$(tail -n 1 "$a" 2>/dev/null)" = "-" ] || fail "S743/codex-prompt-from-stdin — the last Codex argument is not '-'"
d="$(rp_stdin_eq Developer "$RP_PROMPT" "$RP/stub/codex.1.stdin" S743/codex-stdin-starts-with-the-brief-then-block codex)"
[ -z "$d" ] || fail "$d (the Codex stdin begins with the brief then the marker block, then the inputs block)"
grep -qx -- '--json' "$a" || fail "S743/codex-json — no --json"
grep -qx -- '-o' "$a" || fail "S743/codex-output-file — no -o <report>"
grep -qx -- "$RP_CODEX_MODEL" "$a" || fail "S743/codex-model — the model id is not passed"
for bad in --continue --last --fork-session fork resume -C --cd --sandbox; do
  [ "$a" != /dev/null ] && grep -qx -- "$bad" "$a" && fail "S743/codex-never-$bad — the Codex launch got $bad"
done
# A69 addendum 3: through codex-role-launch.sh, in the role clone, never in the invoking checkout
[ "$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)" = "$(rp_real "$RP_RUN/clone")" ] || fail "S743/codex-child-cwd-is-the-role-clone — the Codex child ran in '$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)', not in <run>/clone"
[ "$a" != /dev/null ] && [ "$(grep -cx -- '--add-dir' "$a")" = 1 ] && grep -qx -- '--ignore-rules' "$a" || fail "S743/codex-through-the-launcher — the Codex argv lacks the launcher's one --add-dir or its --ignore-rules"
rp_until 20 test -e "$RP_RUN/exit" || fail "S743/codex-run-ends — no exit sentinel"
grep -q 'no stdin data received' "$RP_RUN/stderr.log" 2>/dev/null && fail "S743/codex-no-stdin-stall — stdin warning in the log"

# --- a linked worktree still puts the run dir under the common git dir ----------
rp_reset_logs
git -C "$RP_PROJ" worktree add -q -b "wip/$RP_WORK_ITEM-wt" "$RP/wt" main 2>/dev/null
RP_CWD="$RP/wt"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_launch QA claude "issue:$RP_WORK_ITEM"
case "$(rp_real "$RP_RUN")" in
  "$(rp_real "$RP_PROJ")"/.git/sdg-runs/"$RP_WORK_ITEM"/*) ;;
  *) fail "S743/worktree-common-dir — run dir is not under the main repository's git dir: '$RP_RUN'" ;;
esac
rp_until 20 test -e "$RP_RUN/exit"
RP_CWD="$RP_PROJ"

# --- real wrapper: routed (answer yes) versus --route-off ---------------------------
rp_reset_logs
cp "$TEST_REPO_ROOT/route-child.sh" "$RP_SDG/route-child.sh"
rc_answer yes
git -C "$RP_PROJ" add -A
git -C "$RP_PROJ" commit -q -m "answer yes"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit" || fail "S743/routed-run-ends — routed run did not end"
grep -q '^ANTHROPIC_BASE_URL=' "$RP/stub/claude.1.env" 2>/dev/null || fail "S743/routed-has-base-url — a routed Claude child has no ANTHROPIC_BASE_URL (the wrapper was not used)"
rp_launch QA claude "issue:$RP_WORK_ITEM" --route-off 'Ties asked for a direct run today'
rp_until 20 test -e "$RP_RUN/exit" || fail "S743/off-run-ends — --route-off run did not end"
grep -q '^ANTHROPIC_BASE_URL=' "$RP/stub/claude.2.env" 2>/dev/null && fail "S743/route-off-direct — a --route-off child still has ANTHROPIC_BASE_URL"
grep -qF 'Ties asked for a direct run today' "$RP_RUN/meta" 2>/dev/null || fail "S743/route-off-words-in-meta — the human's words are not recorded in meta"
rp_run launch --runtime claude --model "$RP_CLAUDE_MODEL" --target "issue:$RP_WORK_ITEM" --route-off 'x' "$(rp_prompt QA)"
[ "$rp_st" = 0 ] || fail "S743/route-off-accepted — a conforming --route-off launch was refused: $rp_all"
rp_until 20 test -e "$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p')/exit"

# --- usage and the work-item branch -----------------------------------------------
rp_reset_logs
rp_run
[ "$rp_st" = 2 ] || fail "S743/usage-no-verb — no verb must exit 2, got $rp_st"
rp_run frobnicate
[ "$rp_st" = 2 ] || fail "S743/usage-unknown-verb — an unknown verb must exit 2, got $rp_st"
rp_run launch --runtime gemini --model m --target "issue:1" "$(rp_prompt QA)"
[ "$rp_st" = 2 ] || fail "S743/usage-bad-runtime — an unknown runtime must exit 2, got $rp_st"
rp_run launch --runtime claude --model m --target "issue:1"
[ "$rp_st" = 2 ] || fail "S743/usage-no-prompt-file — no prompt file must exit 2, got $rp_st"
git -C "$RP_PROJ" checkout -q main
rp_run launch --runtime claude --model "$RP_CLAUDE_MODEL" --target "issue:$RP_WORK_ITEM" "$(rp_prompt QA)"
[ "$rp_st" = 1 ] || fail "S743/no-work-item-branch — a branch without an issue number must be refused (exit 1), got $rp_st"
[ "$(rp_claude_calls)" = 0 ] || fail "S743/no-work-item-branch-nothing-started — a child started on a branch without an issue number"
git -C "$RP_PROJ" checkout -q "wip/$RP_WORK_ITEM-fixture"

# --- the launcher holds no route logic of its own (AC1, last line) -------------------
if rp_src_code >"$RP/src.txt"; then
  grep -q 'route-child\.sh' "$RP/src.txt" || fail "S743/source-calls-wrapper — the launcher never names route-child.sh"
  for term in '127\.0\.0\.1:8787' 'ANTHROPIC_BASE_URL' 'x-cave-transforms' 'NO_PROXY'; do
    grep -Eq -- "$term" "$RP/src.txt" && fail "S743/source-no-route-logic — the launcher source holds '$term' (A61's single definition stays in route-child.sh)"
  done
else
  fail "S743/source-exists — role-process.sh does not exist, so no source scan is possible"
fi

test_done
