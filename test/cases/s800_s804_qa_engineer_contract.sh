#!/usr/bin/env bash
# S800, S801, S802, S803, S804 — QA writes and runs its scenarios' test code; the Developer makes it green (#684)
# Covers: F38, F59, F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
for n in 800 801 802 803 804; do
  python3 -I "$TEST_REPO_ROOT/test/fixtures/qa-engineer-684-pins.py" "$n" || fail "S$n — #684 QA engineer contract text"
done
test_done
