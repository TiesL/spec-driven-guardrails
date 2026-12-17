#!/usr/bin/env bash
# S1155 — live fetch reads the four real PRs from TiesL/spec-driven-guardrails through the runner's own gh and refuses fetch-invalid, writing nothing, on a failed call, a merge commit that is not the oracle's head, or a PR that does not close exactly one issue (#1063 AC1; A107 addendum 5 amendment 11 B10)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run fetch without --offline-fetch, with a
# stub gh first on the runner's PATH that answers `gh api graphql` from
# synthetic responses and logs its argv, as
# test/fixtures/merge-risk-run-1035/seam.md sections 1 and 8 propose; driven
# by test/fixtures/merge-risk-run-1035/live_1063.py s1155. No network: the
# stub is the only gh the runner can find.
# Red on de2023f: fetch without --offline-fetch refuses live-fetch-unbuilt
# before it calls gh.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1155)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1155 — the live harness exited $status without naming a problem"
test_done
