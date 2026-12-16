#!/usr/bin/env bash
# S1142 — A selector in URL, SSH or git form, with a port, user or ?/# tail, is the origin's repository (#1091 AC1; D116, D117).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1142 || fail "S1142 — A selector in URL, SSH or git form, with a port, user or ?/# tail, is the origin's repository (#1091 AC1; D116, D117)."
test_done
