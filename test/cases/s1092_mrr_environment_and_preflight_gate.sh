#!/usr/bin/env bash
# S1092 — sessions get an allowlisted environment inside their own directories, and any preflight item P1-P11 or P12 (a), (b), (d)-(g) not shown for either runtime, or a mismatched approval hash, keeps run from starting any session and makes the result UNRUN with the item; a codex process outside the runner's group changes no item (#1035 AC1, AC2, AC10; #1059 AC28; A107 D2; addendum 1 E6; P12 (c) withdrawn by addendum 5 amendment 5, Decision 81)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (preflight, run, seal, push, report) with the offline Adapter and containment, its observation records and
# results.json, as test/fixtures/merge-risk-run-1035/seam.md proposes; driven
# by test/fixtures/merge-risk-run-1035/matrix.py s1092.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1092)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1092 — the matrix exited $status without naming a problem"
test_done
