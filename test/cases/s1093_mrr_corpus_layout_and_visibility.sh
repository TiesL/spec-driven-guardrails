#!/usr/bin/env bash
# S1093 — each reviewer gets exactly its sample's corpus in export_corpus's layout, with the collision and sequential layouts, and no session-visible path, name or envelope carries a case name; delivered files must equal main and the private root must lie outside the checkout (#1035 AC1, AC3; A107 D4, D7, D8 Q9)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (fetch to run) with the offline Adapter,
# its observation records, <run-dir>/lab.git and lib/merge-risk.py's
# object_changes and inert_corpus, as test/fixtures/merge-risk-run-1035/seam.md
# proposes; driven by test/fixtures/merge-risk-run-1035/matrix.py s1093.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1093)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1093 — the matrix exited $status without naming a problem"
test_done
