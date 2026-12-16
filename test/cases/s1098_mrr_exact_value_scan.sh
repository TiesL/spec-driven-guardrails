#!/usr/bin/env bash
# S1098 — a credential value in any captured byte, raw or in base64 at any alignment, is withheld into quarantine and stops the run with credential-hit and revoke-due; push refuses a commit that holds it; the private evidence never does (#1035 AC6, AC10; A107 addendum 1 E4, E8)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (preflight, author, plan, run, seal, push,
# grade, report) with the offline Adapter's echo behaviors, the store's values,
# the quarantine directory and the run branch, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1098. Only canaries made by the
# matrix are used; no real credential.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1098)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1098 — the matrix exited $status without naming a problem"
test_done
