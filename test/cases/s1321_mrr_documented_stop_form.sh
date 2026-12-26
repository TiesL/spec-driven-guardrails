#!/usr/bin/env bash
# S1321 — the documented stop, `kill -TERM <id>`, is safe while the runner lists processes (#1156 AC2; A136
# amendment 7, D15)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (sections 6 and 11), with the offline Adapter, each operation in a
# process of its own with a stand-in `ps` and a stand-in session, and the texts
# that name the stop form, driven by
# test/fixtures/merge-risk-run-1035/stop_1156.py s1321. Every login is
# synthetic. An argument (`run`, `grade`, `author`, `preflight` or `texts`) runs
# one arm.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/stop_1156.py" s1321 "$@")"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1321 — the fixture exited $status without naming a problem"
test_done
