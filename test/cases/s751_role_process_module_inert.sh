#!/usr/bin/env bash
# S751 — The Module changes no session text (#716; AC10, invariant halves)
# Covers: F75
#
# Seam: the session text files read with grep; session-context.sh output on
# fixture projects. These are preservation assertions that guard the Module on
# every head: no session text names `role-process`, and session-context.sh
# output is byte-identical for every answer of the opt-in row.
#
# Retired (change-set half): the scan of this branch's added lines for the
# opt-in marker and rules-directory references, its planted-repository
# controls, and the untouched-path list. They judged each later branch's diff
# against #716's AC10, a work-item gate that leaked into the permanent suite.
# They were satisfied at #716's merge 388e8f7 (the referenced work is on main
# since v0.9.0, 7923a1e). Classification: test (Architect, #762, PR #927).
# Like S318 (A66, #750) and A64-A66 (A69 addendum 3). S713 is rerun by the Developer.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"

# --- no session text names the Module -----------------------------------------------------------------------------------------------
for path in session-context.sh skills/role-contracts/ORCHESTRATOR.md skills/role-contracts/orchestrator-rules.tsv hooks/agent-dispatch hooks/agent-dispatch.py; do
  grep -q 'role-process' "$R/$path" && fail "S751/session-text-silent-$path — $path names role-process (no session text tells the Orchestrator yet)"
done

# --- session output is the same for every answer of the opt-in row ----------------------------------------------------------------------
rc_init
for rt in claude codex; do
  first=""
  for answer in yes no pending absent; do
    rc_answer "$answer"
    out="$("$R/session-context.sh" --runtime "$rt" "$RC_TOP" 2>&1; printf x)"
    if [ -z "$first" ]; then first="$out"
    elif [ "$out" != "$first" ]; then fail "S751/session-output-$rt-$answer — session-context.sh output for '$answer' differs from 'yes'"; fi
  done
done

test_done
