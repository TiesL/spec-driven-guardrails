#!/usr/bin/env bash
# S953 — A project with WORKFLOW-ADOPTION.md gets the same pending-changes output as before #531.
# Covers: F6

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pending-531-helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pending-531-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT

# Given: a git project with WORKFLOW-ADOPTION.md (one answered row still
# waiting on substantiation) and no WORKFLOW-ADOPTIE.md; one change pending.
wf="$(pc531_workflow)"
project="$(pc531_project current-file)"
cat > "$project/WORKFLOW-ADOPTION.md" <<'ANS'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| fixture-answered | yes | 2026-01-01 | at adoption — requires substantiation during PRD/architecture |
ANS

# When: pending-changes.sh runs.
"$wf/pending-changes.sh" "$project" > "$SANDBOX/out.txt" 2> "$SANDBOX/err.txt"
status=$?

# Then: the instruction is the yes/no one for WORKFLOW-ADOPTION.md ...
[ "$status" -eq 0 ] || fail "S953 — pending-changes.sh exited $status, 0 expected"
assert_contains "S953 — the instruction is unchanged" \
  "Record a yes/no answer per change in WORKFLOW-ADOPTION.md." "$(cat "$SANDBOX/out.txt")"
# ... and the whole of stdout is byte-identical to the output of da9682f.
cmp -s "$SANDBOX/out.txt" "$TEST_REPO_ROOT/test/fixtures/pending-531-current-file.golden" \
  || fail "S953 — stdout differs from the da9682f golden: $(diff "$TEST_REPO_ROOT/test/fixtures/pending-531-current-file.golden" "$SANDBOX/out.txt")"
[ ! -s "$SANDBOX/err.txt" ] || fail "S953 — stderr is not empty: $(cat "$SANDBOX/err.txt")"

test_done
