#!/usr/bin/env bash
# S954 — A project with only WORKFLOW-ADOPTIE.md gets byte-identical pending-changes output to da9682f (#531).
# Covers: F6, W42/#114

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pending-531-helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pending-531-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT

# Given: a git project with no remote, with WORKFLOW-ADOPTIE.md (one answered
# row waiting on substantiation) and no WORKFLOW-ADOPTION.md; one change pending.
wf="$(pc531_workflow)"
project="$(pc531_project old-file)"
cat > "$project/WORKFLOW-ADOPTIE.md" <<'ANS'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| fixture-answered | ja | 2026-01-01 | bij adoptie — vereist onderbouwing tijdens PRD/architectuur |
ANS

# When: pending-changes.sh runs.
"$wf/pending-changes.sh" "$project" > "$SANDBOX/out.txt" 2> "$SANDBOX/err.txt"
status=$?

# Then: stdout is byte-identical to the output of da9682f: the ja/nee
# instruction and the notices that name WORKFLOW-ADOPTIE.md; stderr is empty.
[ "$status" -eq 0 ] || fail "S954 — pending-changes.sh exited $status, 0 expected"
assert_contains "S954 — the instruction is the ja/nee one" \
  "Record a ja/nee answer per change in WORKFLOW-ADOPTIE.md." "$(cat "$SANDBOX/out.txt")"
cmp -s "$SANDBOX/out.txt" "$TEST_REPO_ROOT/test/fixtures/pending-531-old-file.golden" \
  || fail "S954 — stdout differs from the da9682f golden: $(diff "$TEST_REPO_ROOT/test/fixtures/pending-531-old-file.golden" "$SANDBOX/out.txt")"
[ ! -s "$SANDBOX/err.txt" ] || fail "S954 — stderr is not empty: $(cat "$SANDBOX/err.txt")"

test_done
