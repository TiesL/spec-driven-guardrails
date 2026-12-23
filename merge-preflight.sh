#!/usr/bin/env bash
# merge-preflight.sh — Runs the merge guard's checks for `gh pr merge <n>`
# before the merge, for a runtime that has no hook interception (Codex,
# A44 2a). It builds the PreToolUse hook JSON for that command and pipes it
# to hooks/git-guardrails, the same code the Claude hook runs: up-to-date,
# release ancestry (in spec-driven-guardrails only, A113), review marker, CI
# and role-play checks, with the same warnings and refusals.
#
# Usage:
#   ./merge-preflight.sh <pr-number> [--squash|--rebase|--merge] [--match-head-commit <sha>]
#
# The method and the expected head are the ones the merge itself will use
# (#1052). Each is taken at most once, in either order, and is passed on in
# the synthesized command: `gh pr merge <n> <method> --match-head-commit
# <sha>`. A merge into a `release/*` branch in spec-driven-guardrails needs
# the method; the number alone stays valid for every other merge. Only the
# long method flags are taken here. Any other argument is a usage error:
# exit 2, and the guard is not called.
#
# Exit code and both streams are the guard's, unchanged: 2 with the reason on
# stderr means do not merge. Instruction-driven, not interception: a session
# can skip it, and it never merges anything itself. The guard's escape hatch
# is honored the way the guard takes it: with CLAUDE_WORKFLOW_MERGE_GUARD_OFF
# set to a non-empty value in the environment, the synthesized command carries
# the `CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1` prefix and the guard reports the
# skip loudly. Its intended use is as an invocation prefix:
# `CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 ./merge-preflight.sh <pr-number>`.
#
# The guard is found next to this script (hooks/git-guardrails), like the
# other root helpers find lib/. PR number only: a branch name is a usage
# error here (the guard resolves branch targets, this wrapper stays shallow).
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

set -uo pipefail

usage() {
  echo "usage: merge-preflight.sh <pr-number> [--squash|--rebase|--merge] [--match-head-commit <sha>]" >&2
  echo "       <pr-number> is a positive integer. A merge into a release/* branch needs the method." >&2
}

if [ $# -lt 1 ]; then usage; exit 2; fi
case "$1" in
  ''|*[!0-9]*|0*) usage; exit 2 ;;
esac
pr_number="$1"
shift

method=""
expected_head=""
expected_head_given=0
while [ $# -gt 0 ]; do
  case "$1" in
    --squash|--rebase|--merge)
      if [ -n "$method" ]; then usage; exit 2; fi
      method="$1"
      shift ;;
    --match-head-commit)
      if [ "$expected_head_given" -eq 1 ] || [ $# -lt 2 ] || [ -z "$2" ]; then usage; exit 2; fi
      expected_head="$2"
      expected_head_given=1
      shift 2 ;;
    *) usage; exit 2 ;;
  esac
done

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
guard="$script_dir/hooks/git-guardrails"
if [ ! -x "$guard" ]; then
  echo "merge-preflight: hooks/git-guardrails not found next to this script — nothing was checked." >&2
  exit 2
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "merge-preflight: python3 is missing — nothing was checked." >&2
  exit 2
fi

command_text="gh pr merge $pr_number${method:+ $method}"
[ -n "${CLAUDE_WORKFLOW_MERGE_GUARD_OFF:-}" ] && command_text="CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 $command_text"

# The expected head is quoted for the shell by shlex.quote: the guard reads
# the command the way a shell would, and the value is the caller's text.
json="$(PREFLIGHT_COMMAND="$command_text" PREFLIGHT_HEAD_GIVEN="$expected_head_given" \
  PREFLIGHT_HEAD="$expected_head" python3 -I -c '
import json, os, shlex
command = os.environ["PREFLIGHT_COMMAND"]
if os.environ["PREFLIGHT_HEAD_GIVEN"] == "1":
    command += " --match-head-commit " + shlex.quote(os.environ["PREFLIGHT_HEAD"])
print(json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash",
                  "cwd": os.getcwd(),
                  "tool_input": {"command": command}}))')" || {
  echo "merge-preflight: could not build the hook input — nothing was checked." >&2
  exit 2
}

printf '%s' "$json" | "$guard"
