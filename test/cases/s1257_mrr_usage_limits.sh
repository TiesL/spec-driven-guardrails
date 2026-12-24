#!/usr/bin/env bash
# S1257 — a usage limit is waited out, never judged: before a redispatch, before a fresh grader, on a second
#         transport-zero at one position, with no spare pool parent and past the horizon (#1035 AC6;
#         A107 addendum 6 §7)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md sections 3 and 10): `availability`, the `transport_zero` grade entry,
# the provider state and the grading pool's state.
#
# Pass `quick` to skip the two long arms (about 40 minutes together): three
# transport-zeros at one position, which waits 900 s twice, and a full 87-pair
# run whose grading cannot finish.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1257 ${1:+"$1"})"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1257 — the matrix exited $status without naming a problem"
test_done
