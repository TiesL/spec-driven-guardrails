#!/usr/bin/env bash
# S1096 — the #731 boundary holds for this run: the pre-push hook's required-scan mode, secret-scan.yml, the push preconditions, the strip rules, closed runner output, the two public schemas and verify (#1035 AC3, AC9; A107 D1, D3, D7, D8 Q9; A56 addendum 9 §2-§5, §8 E1-E10, E16, E17)
# Covers: F74
#
# Seam: real git pushes through hooks/pre-push with a stub gitleaks; the
# workflow files read as text; test/behavior/merge-risk-run (all operations,
# check-public and verify) with the offline Adapter and ./check --no-tests in
# the lab clone, as test/fixtures/merge-risk-run-1035/seam.md proposes; driven
# by test/fixtures/merge-risk-run-1035/matrix.py s1096.
# Red on b742c0d, independent of the runner: hooks/pre-push has no
# CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED mode (4 skip paths still exit 0) and
# .github/workflows/secret-scan.yml does not exist (E17). Then red because
# test/behavior/merge-risk-run does not exist (A107 D1 not built).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1096)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1096 — the matrix exited $status without naming a problem"
test_done
