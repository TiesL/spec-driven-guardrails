#!/usr/bin/env bash
# S1099 — revocation is shown per runtime by a refused probe, deletes that runtime's store files and every leftover session copy only then, is recorded step by step on the run branch, and report writes nothing until both runtimes show it (#1035 AC10; A107 addendum 1 E7)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (revoke prepare and verify, with and
# without --rehearsal, and report) with the offline Adapter's provider state,
# the canary store and the run branch, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1099.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1099)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1099 — the matrix exited $status without naming a problem"
test_done
