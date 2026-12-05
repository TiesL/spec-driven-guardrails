#!/usr/bin/env bash
# S952 — A project with no answers file is told to record yes/no answers in WORKFLOW-ADOPTION.md, and no output names the old file (#531).
# Covers: F6

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pending-531-helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pending-531-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT

# Given: a git project with neither answers file, and two pending changes.
wf="$(pc531_workflow)"
project="$(pc531_project brand-new)"
[ ! -e "$project/WORKFLOW-ADOPTION.md" ] && [ ! -e "$project/WORKFLOW-ADOPTIE.md" ] \
  || fail "S952 — fixture error: the project already has an answers file"

# When: pending-changes.sh runs, stdout and stderr captured apart.
"$wf/pending-changes.sh" "$project" > "$SANDBOX/out.txt" 2> "$SANDBOX/err.txt"
status=$?
out="$(cat "$SANDBOX/out.txt")"
err="$(cat "$SANDBOX/err.txt")"

# Then: the report lists the pending changes and gives the current instruction.
[ "$status" -eq 0 ] || fail "S952 — pending-changes.sh exited $status, 0 expected"
assert_contains "S952 — lists the first pending change" "  - fixture-answered — " "$out"
assert_contains "S952 — lists the second pending change" "  - fixture-pending — " "$out"
assert_contains "S952 — the instruction names the current file and vocabulary" \
  "Record a yes/no answer per change in WORKFLOW-ADOPTION.md." "$out"

# And: neither the old instruction nor the old vocabulary appears.
if grep -qF 'ja/nee' "$SANDBOX/out.txt" "$SANDBOX/err.txt"; then
  fail "S952 — output contains 'ja/nee': $(grep -hF 'ja/nee' "$SANDBOX/out.txt" "$SANDBOX/err.txt")"
fi
# And: the old file name is nowhere in stdout or stderr (AC2).
if grep -qF 'ADOPTIE' "$SANDBOX/out.txt" "$SANDBOX/err.txt"; then
  fail "S952 — output names the old file: $(grep -hF 'ADOPTIE' "$SANDBOX/out.txt" "$SANDBOX/err.txt")"
fi
[ -z "$err" ] || fail "S952 — stderr is not empty: $err"

test_done
