#!/usr/bin/env bash
# S751 — The Module changes no session (#716; AC10)
# Covers: F75
#
# Seam: the text of the session files (session-context.sh, ORCHESTRATOR.md,
# orchestrator-rules.tsv, the agent-dispatch hook), which must not name the Module,
# and session-context.sh output on fixture projects, which must not depend on the
# answer to the opt-in row. Retired by #735 (A97 addendum 4, D11-b, applying A65
# addendum 8): the change-set arms (the forbidden-reference scan of the branch's
# diff against its merge base, its planted controls, and the untouched-file list).
# They were #716's PR-scoped proof of AC10, not a durable property, and #735
# must change ORCHESTRATOR.md, orchestrator-rules.tsv and CHANGES.md. These
# remaining arms are preservation assertions: green on this head, and they must
# stay green; S713 is rerun by the Developer.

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
