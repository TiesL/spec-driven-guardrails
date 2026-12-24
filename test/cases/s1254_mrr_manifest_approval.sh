#!/usr/bin/env bash
# S1254 — `run` needs a current approval of exactly this manifest by an OpenAI model that is not the Codex
#         seat's and scores above the author, and `approve` keeps no store value (#1035 AC1; A107 addendum 6 §3)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). `approve --record FILE`; commits pushed to the lab
# origin from a second clone; refusal codes of `approve` and `run`; `approval`
# ledger entries; the run's evidence files.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1254)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1254 — the matrix exited $status without naming a problem"
test_done
