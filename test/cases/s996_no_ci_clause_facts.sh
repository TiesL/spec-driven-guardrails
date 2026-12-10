#!/usr/bin/env bash
# S996 — step 4 defines "CI is green" for a PR with no CI checks (#763 AC1)
# Covers: F55
#
# Seam: the clause in step 4 of "Wrapping up" (the sentences step 4 gained
# beyond a13fa84), in policy/WORKFLOW.md and its three generated copies, read
# through test/fixtures/wf763.py. One regex per named fact, not per wording:
# (a) the PR reports no CI checks; (b) "CI is green" is met, nothing to wait
# for; (c) the merge guard warns and allows; (d) the approval rests on Review
# approving; (e) and on the pre-merge checks that apply to the project. Each
# fact is killed in a scratch copy and must then be reported by name.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real ac1 S996
wf763_good S996
wf763_positive ac1 S996
for n in no-checks-reported ci-green-met-nothing-to-wait-for guard-warns-and-allows \
  rests-on-review-approving rests-on-applicable-pre-merge-checks; do
  wf763_kill ac1 S996 "$n"
done
# Without any clause (the text of a13fa84) the check reports the clause missing.
wf763 check ac1 "$WF763_SRC" >/dev/null 2>&1 || true
git -C "$TEST_REPO_ROOT" show a13fa84:policy/WORKFLOW.md > "$SANDBOX/old.md" 2>/dev/null &&
  { grep -q '^no clause' <<<"$(wf763 check ac1 "$SANDBOX/old.md")" || fail "S996/neg-old — the text of a13fa84 passed"; }

test_done
