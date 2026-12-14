#!/usr/bin/env bash
# S1118 — A Claude role child does not inherit a variable that the dropped settings sources' `env` names, even when the launching environment already holds it, for launch and resume and through the real route-child.sh; the project's `env` keys, every other variable and a Codex child's environment are unchanged (#1069; AC3, F91 item 1; A69 addendum 6)
# Covers: F91
#
# Seam: `role-process.sh launch` and `resume` as processes through `rp_run`, whose
# `env -i "${RP_ENV[@]}"` is the launching (parent) environment: RP_ENV holds K_USER,
# K_LOCAL, K_PROJECT and K_KEEP, each `parent`, as a Claude orchestrator's Bash tool
# holds the values its own settings put there. The fixture's user settings file
# (`$CLAUDE_CONFIG_DIR/settings.json`, and `$HOME/.claude/settings.json` when
# CLAUDE_CONFIG_DIR is unset) names K_USER under `env`, the project's
# `.claude/settings.local.json` names K_LOCAL and its committed `.claude/settings.json`
# names K_PROJECT. The guardrails clone's real route-child.sh runs (direct with the
# adoption answer absent, routed with `yes`), so the wrapper cannot reintroduce a key.
# The PATH stub `claude` records its own environment (`env`), which is what the role's
# tools inherit. K_KEEP is the control that the parent environment reaches the child
# at all; K_PROJECT shows the project source is not scrubbed. A Codex launch with the
# same plants keeps all four (Codex children are unchanged). Nothing starts a real model.
# Red on QA's head (8d9e048 plus this commit): role-process.sh removes nothing, so
# K_USER and K_LOCAL reach the Claude child with the parent's value (the finding
# `inherited-user-env`, Review round 1 of PR #1070).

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

[ -x "$RP_SCRIPT" ] || fail "S1118/exists — role-process.sh is missing or not executable in the clone"
cmp -s "$TEST_REPO_ROOT/route-child.sh" "$RP_SDG/route-child.sh" || fail "S1118/real-wrapper — the clone's route-child.sh is not the repository's (fixture)"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"

# --- the plants: the parent environment and the three settings files -----------------------------
for k in K_USER K_LOCAL K_PROJECT K_KEEP; do rp_env_set "$k=parent"; done
printf '{"env": {"K_USER": "user-file"}}\n' >"$RC/cfg/settings.json"
mkdir -p "$RP_PROJ/.claude"
printf '{"env": {"K_PROJECT": "project-file"}}\n' >"$RP_PROJ/.claude/settings.json"
printf '.claude/settings.local.json\n' >"$RP_PROJ/.gitignore"
git -C "$RP_PROJ" add .claude/settings.json .gitignore
git -C "$RP_PROJ" commit -q -m "project settings with env"
printf '{"env": {"K_LOCAL": "local-file"}}\n' >"$RP_PROJ/.claude/settings.local.json"
[ -z "$(git -C "$RP_PROJ" status --porcelain)" ] || fail "S1118/fixture-clean — the fixture project is not clean: $(git -C "$RP_PROJ" status --porcelain | tr '\n' ' ')"

# child_value <env-file> <key>: the key's value in a recorded child environment, or <unset>.
child_value() {
  local v
  v="$(grep -m1 "^$2=" "$1" 2>/dev/null)" || { printf '<unset>'; return 0; }
  printf '%s' "${v#*=}"
}

# expect_scrubbed <tag> <env-file>: K_USER and K_LOCAL unset; K_PROJECT and K_KEEP keep `parent`.
expect_scrubbed() {
  local tag="$1" f="$2" k
  [ -f "$f" ] || { fail "S1118/$tag-child-started — no child environment recorded"; return 0; }
  for k in K_USER K_LOCAL; do
    [ "$(child_value "$f" "$k")" = "<unset>" ] \
      || fail "S1118/$tag-$k-not-inherited — the Claude child holds $k=$(child_value "$f" "$k") from its launching environment, although a dropped settings source names $k under env (AC3)"
  done
  for k in K_PROJECT K_KEEP; do
    [ "$(child_value "$f" "$k")" = parent ] \
      || fail "S1118/$tag-$k-kept — the Claude child holds $k=$(child_value "$f" "$k"), expected the parent's value (only the dropped sources' keys are removed)"
  done
}

# launched <tag>: one conforming Claude launch that ends; sets E to the child's env file.
launched() {
  local tag="$1" n
  n="$(rp_claude_calls)"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  [ "$rp_st" = 0 ] || fail "S1118/$tag-launch-exit — launch exited $rp_st: $rp_err"
  rp_until 20 test -e "$RP_RUN/exit" || fail "S1118/$tag-run-ends — no exit sentinel"
  E="$RP/stub/claude.$((n + 1)).env"
}

# --- launch and resume through the real wrapper, adoption answer absent (direct exec) -------------
launched direct-launch
expect_scrubbed direct-launch "$E"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S1118/direct-launch-done — the run is '$rp_l1', expected done: $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"

n="$(rp_claude_calls)"
rp_run resume "$RP_RUN" "$RP/prompts/cont.md"
[ "$rp_st" = 0 ] || fail "S1118/resume-exit — resume exited $rp_st: $rp_all"
new="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
rp_until 20 test -e "$new/exit" || fail "S1118/resume-run-ends — the resumed run has no exit sentinel"
grep -qx -- '--resume' "$RP/stub/claude.$((n + 1)).argv" 2>/dev/null || fail "S1118/resume-is-a-resume — the resumed child has no --resume (fixture)"
expect_scrubbed resume "$RP/stub/claude.$((n + 1)).env"

# the user file found through $HOME/.claude when CLAUDE_CONFIG_DIR is unset
rp_env_del CLAUDE_CONFIG_DIR
mkdir -p "$RC/home/.claude"
cp "$RC/cfg/settings.json" "$RC/home/.claude/settings.json"
launched home-fallback
expect_scrubbed home-fallback "$E"
rp_env_set "CLAUDE_CONFIG_DIR=$RC/cfg"
rm -f "$RC/home/.claude/settings.json"

# --- Codex: unchanged, all four reach the child -----------------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CODEX_MODEL")"
n="$(rp_codex_calls)"
rp_launch QA codex "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S1118/codex-launch-exit — launch exited $rp_st: $rp_err"
rp_until 30 test -e "$RP_RUN/exit" || fail "S1118/codex-run-ends — no exit sentinel"
f="$RP/stub/codex.$((n + 1)).env"
if [ -f "$f" ]; then
  for k in K_USER K_LOCAL K_PROJECT K_KEEP; do
    [ "$(child_value "$f" "$k")" = parent ] || fail "S1118/codex-$k-kept — the Codex child holds $k=$(child_value "$f" "$k"), expected parent (Codex children are unchanged)"
  done
else
  fail "S1118/codex-child-started — no Codex child environment recorded: $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"
fi
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# --- launch and resume through the real wrapper, routed (adoption answer yes) ---------------------
rc_answer yes
git -C "$RP_PROJ" add -A
git -C "$RP_PROJ" commit -q -m "answer yes"
launched routed-launch
grep -q '^ANTHROPIC_BASE_URL=' "$E" 2>/dev/null || fail "S1118/routed-through-wrapper — the routed child has no ANTHROPIC_BASE_URL (the wrapper's routed path did not run): $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"
expect_scrubbed routed-launch "$E"
n="$(rp_claude_calls)"
rp_run resume "$RP_RUN" "$RP/prompts/cont.md"
[ "$rp_st" = 0 ] || fail "S1118/routed-resume-exit — resume exited $rp_st: $rp_all"
new="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
rp_until 20 test -e "$new/exit" || fail "S1118/routed-resume-run-ends — the resumed run has no exit sentinel"
expect_scrubbed routed-resume "$RP/stub/claude.$((n + 1)).env"

test_done
