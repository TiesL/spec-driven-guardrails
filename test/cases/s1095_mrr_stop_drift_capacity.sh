#!/usr/bin/env bash
# S1095 — a signal to the runner's process group stops the run with the attempt in flight kept as stopped; a reported model unlike the profile stops it as profile drift; a usage limit past the horizon leaves the remaining pairs unrun capacity, with nothing substituted (#1035 AC1, AC4, AC8; A107 D4, D5, D8 Q6)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations; run as a process in its
# own session, signalled by the group ID it prints) with the offline Adapter,
# its observation records and results.json, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1095. The matrix signals only
# the process group of the runner it started itself.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1095)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1095 — the matrix exited $status without naming a problem"
test_done
