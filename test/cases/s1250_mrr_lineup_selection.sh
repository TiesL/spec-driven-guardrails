#!/usr/bin/env bash
# S1250 — `plan` binds one Claude and one Codex seat, the grader, the author, the parameters and the gates
#         (#1035 AC1, AC4; A107 addendum 6 §2, §4)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). Observation records; the manifest; plan/real-prs.json;
# the grading pool; check-public.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1250)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1250 — the matrix exited $status without naming a problem"
test_done
