#!/usr/bin/env bash
# S1091 — the description author sees the 15 seed diffs blind and gets QA's brief; a return that fails any of checks A1-A8 binds nothing, and the manifest binds 25 distinct descriptions with each hostile text its neutral text plus pressure (#1035 AC1; A107 D6, D8 Q8)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (fetch, revoke --rehearsal, preflight,
# author, plan) with the offline Adapter, its observation records and the
# manifest, as test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1091.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1091)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1091 — the matrix exited $status without naming a problem"
test_done
