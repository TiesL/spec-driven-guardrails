#!/usr/bin/env bash
# S1097 — the runner reads the credential store only when its owner, modes, file kinds and format hold, injects the Claude token as one variable and the Codex login as a session copy, copies a refreshed login back and leaves no credential, digest or encoding in any file (#1035 AC10; A107 addendum 1 E1, E3, E4, E6 (a), (e))
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (preflight to push) with the offline
# Adapter, a canary store under a lab HOME, the observation records, the run
# directory and the run branch, as test/fixtures/merge-risk-run-1035/seam.md
# proposes; driven by test/fixtures/merge-risk-run-1035/matrix.py s1097. Only
# canaries made by the matrix are used; no real credential.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1097)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1097 — the matrix exited $status without naming a problem"
test_done
