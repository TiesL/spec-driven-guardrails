#!/usr/bin/env bash
# S860 — #807 deferred lows, public CLI or contract text.
# Covers: F77
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python_bin="$(command -v python3)"
printf -v fake_body 'exec %q -I %q "$@"' "$python_bin" "$TEST_REPO_ROOT/test/fixtures/backlog-724-gh.py"
fakebin="$(fake_gh_bin "$fake_body")"
export PATH="$fakebin:$PATH"
python3 -I "$TEST_REPO_ROOT/test/fixtures/backlog-724-cases.py" "$TEST_REPO_ROOT" 860 || fail "S860 — deferred lows CLI obligations absent"
test_done
