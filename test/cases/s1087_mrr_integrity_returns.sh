#!/usr/bin/env bash
# S1087 — integrity FAILs on a parser-rejected return, a missing return after a deadline or two transport-zero attempts, and a read outside the corpus; a redispatch and a crash after a full return count as the oracle says (#1035 AC4, AC6; A107 D5, D8 Q6)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations) with the offline
# Adapter and results.json, as test/fixtures/merge-risk-run-1035/seam.md
# proposes; driven by test/fixtures/merge-risk-run-1035/matrix.py s1087.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1087)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1087 — the matrix exited $status without naming a problem"
test_done
