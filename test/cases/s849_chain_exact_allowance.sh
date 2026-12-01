#!/usr/bin/env bash
# S849 — exact A78 contract allowances, count-one and mutation controls
# Covers: F60
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I "$TEST_REPO_ROOT/test/fixtures/backlog-698-exact.py" || fail 'S849 — A78 exact allowance failed'
test_done
