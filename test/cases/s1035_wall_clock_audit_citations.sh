#!/usr/bin/env bash
# S1035 — the wall-clock audit links its decisions and marks unavailable workspace evidence (#972 AC2)
# Covers: F16
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

python3 -I "$TEST_REPO_ROOT/test/fixtures/wall-clock-audit-citations.py" \
  S1035 "$TEST_REPO_ROOT/docs/wall-clock-bound-audit-874.md" \
  || fail "S1035 — audit citation traceability failed"
test_done
