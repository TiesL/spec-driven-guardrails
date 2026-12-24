#!/usr/bin/env bash
# S1251 — the gates cannot be planned around: `plan` after a run start is refused run-started, and a live run
#         directory refuses `plan --ungated`, both with nothing written (#1035 AC1, AC11; A107 addendum 6 §2)
# Covers: F74
#
# The file keeps its earlier name; it now holds the two `plan` refusals.
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). `plan` refusal lines; the manifest, run-directory state
# and ledger before and after; state/fetch.json `mode` set to live by the lab.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1251)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1251 — the matrix exited $status without naming a problem"
test_done
