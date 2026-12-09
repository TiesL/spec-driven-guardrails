#!/usr/bin/env bash
# S1036 — the checked inventory links the durable filing record for the audit follow-ups (#972 AC3)
# Covers: F16
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

python3 -I "$TEST_REPO_ROOT/test/fixtures/wall-clock-audit-citations.py" \
  S1036 "$TEST_REPO_ROOT/docs/wall-clock-bound-audit-874.md" \
  || fail "S1036 — audit follow-up traceability failed"
test_done
