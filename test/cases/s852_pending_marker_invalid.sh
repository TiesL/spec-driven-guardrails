#!/usr/bin/env bash
# S852 — pending does not mask ordinary link-1 errors or malformed markers. Covers: F13
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
script="$TEST_REPO_ROOT/check-traceability.sh"
project="$SANDBOX/project"
mkdir -p "$project"
probe() {
  local label="$1" prd="$2" scenario="$3" expected="$4" mode out rc
  printf '%s\n' "$prd" > "$project/PRD.md"
  printf '%s\n' "$scenario" > "$project/TEST-SCENARIOS.md"
  for mode in commit strict; do
    if [ "$mode" = commit ]; then out="$(env -u CI TRACEABILITY_ALLOW_PENDING=1 "$script" "$project" 2>&1)"; rc=$?; else out="$(env -u CI -u TRACEABILITY_ALLOW_PENDING "$script" "$project" 2>&1)"; rc=$?; fi
    [ "$rc" -ne 0 ] || fail "S852/$label/$mode unexpectedly passed"
    assert_contains "S852/$label/$mode reason" "$expected" "$out"
  done
}
probe uncovered '### F1 — covered
### F2 — uncovered' '### S1 — covers F1
**Covers:** F1' 'F2 has no scenario'
probe missing-reference '### F1 — exists
**Covered by:** pending (#695)' '### S1 — dangling
**Covers:** F9' "F9, but that ID doesn't exist"
probe malformed '### F1 — exists
**Covered by:** pending (#abc)' '### S1 — covers
**Covers:** F1' 'Covered by'
probe misplaced '### F1 — exists
Some prose.
**Covered by:** pending (#695)' '### S1 — covers
**Covers:** F1' 'Covered by'
probe non-id '## Overview
**Covered by:** pending (#695)
### F1 — exists' '### S1 — covers
**Covers:** F1' 'Covered by'
test_done
