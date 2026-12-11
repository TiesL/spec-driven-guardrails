#!/usr/bin/env bash
# S1067 — a Claude role child meets the kill rule exactly once, whether its directory links SDG's settings or not; a Codex child gets no kill hook; one written statement says what is covered (#986 AC6 (m), AC8, D986-4).
# Covers: F7, F75
# Seams: (a)/(b) the PreToolUse Bash command of settings/session-hooks.json run with CLAUDE_PROJECT_DIR; (w) route-child.sh as a process with the stub child of test/fixtures/route-child-helpers.sh, reading the stub's arguments; (c) PRD.md's kill-guard-coverage block as text.
# SAFETY: no judged command runs. The hook commands under test only start the guard on a payload; the stub child is a script that records its arguments.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
sandbox_create
trap sandbox_destroy EXIT
rc_init
# shellcheck disable=SC2154  # rc_status, rc_started and rc_err are set by rc_run
KG="$TEST_REPO_ROOT/test/fixtures/kill-guard-986.py"
[ -x "$RC_ROUTE" ] || { fail "S1067 — route-child.sh is missing or not executable"; test_done; }

# fixture_lines <command...>: every output line of the fixture is one failure.
fixture_lines() {
  local out line
  out="$("$@" 2>&1)" || fail "S1067 — the fixture itself failed: $out"
  while IFS= read -r line; do
    [ -n "$line" ] && fail "$line"
  done <<< "$out"
}

# --- (a) and (b): the project hook, and the Codex merge-only mode that judges no kill.
fixture_lines python3 -I "$KG" wiring

# --- (w): the wrapper's kill hook for a claude child (D986-4).
claude="$RC/bin/claude"
codex="$RC/bin/codex"
args=(-p 'a prompt with spaces' "q'uote\"d" --model x)
unlinked_cwd="$RC_CWD"
linked_cwd="$RC_TOP"
mkdir -p "$RC_TOP/.claude"
tree() { rc_tree_hash "$RC/home" "$RC/cfg" "$RC/codexhome" "$RC/managed" "$RC_TOP"; }

# state <name>: the routing state of the run: routed (answer yes), off (yes and
# SDG_MODEL_ROUTE=off), and the three not-yes answers.
state() {
  rc_env_reset
  case "$1" in
    routed) rc_answer yes ;;
    off) rc_answer yes; rc_env_set SDG_MODEL_ROUTE=off ;;
    no|pending|absent) rc_answer "$1" ;;
  esac
}

# child_run <label> <cwd> <expect yes|no> <runtime> <command...>: one wrapper run;
# the stub's arguments are read with the fixture. Also: the run starts the child,
# and the wrapper writes no file.
child_run() {
  local label="$1" cwd="$2" expect="$3" runtime="$4" before after
  shift 4
  RC_CWD="$cwd"
  before="$(tree)"
  rc_run "$runtime" -- "$@"
  after="$(tree)"
  RC_CWD="$unlinked_cwd"
  if [ "$rc_status" != 0 ] || [ "$rc_started" != 1 ]; then
    fail "S1067/$label — the child did not start: exit $rc_status, stderr: $rc_err"
    return
  fi
  [ "$before" = "$after" ] || fail "S1067/$label — a file the parent reads was changed or added"
  if [ "$runtime" = claude ]; then
    fixture_lines python3 -I "$KG" wrapper-args "$RC/child.args" "$expect" "$label" "$cwd" -- "${@:2}"
  else
    fixture_lines python3 -I "$KG" wrapper-args "$RC/child.args" no "$label" "$cwd"
  fi
}

for st in routed off no pending absent; do
  # A directory that does not link SDG's settings: the claude child gets the one kill hook,
  # in every routing state; a codex child gets none.
  state "$st"
  child_run "$st/unlinked/claude" "$unlinked_cwd" yes claude "$claude" "${args[@]}"
  child_run "$st/unlinked/codex" "$unlinked_cwd" no codex "$codex" exec --ephemeral 'x y'
  # A directory whose .claude/settings.json links SDG's settings: the project hook loads,
  # so the wrapper adds nothing and a call meets the rule once.
  state "$st"
  rm -f "$RC_TOP/.claude/settings.json"
  ln -s "$TEST_REPO_ROOT/settings/session-hooks.json" "$RC_TOP/.claude/settings.json"
  child_run "$st/linked/claude" "$linked_cwd" no claude "$claude" "${args[@]}"
  child_run "$st/linked/codex" "$linked_cwd" no codex "$codex" exec --ephemeral 'x y'
  rm -f "$RC_TOP/.claude/settings.json"
done

# --- (c): the written statement.
fixture_lines python3 -I "$KG" coverage "$TEST_REPO_ROOT/PRD.md" "$TEST_REPO_ROOT/adapters/codex/permission-baseline.md"
test_done
