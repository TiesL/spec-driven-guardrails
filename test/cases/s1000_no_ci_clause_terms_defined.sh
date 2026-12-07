#!/usr/bin/env bash
# S1000 — every other term in the no-CI clause is defined in WORKFLOW.md itself (#763 AC4)
# Covers: F55
#
# Seam: the same clause text as S996, with the rest of the file as the
# dictionary. A backticked term and "merge guard" must appear outside the
# clause; "pre-merge check" is defined nowhere in the file, so a clause that
# uses it must gloss it (such as, for example, including, ...).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real terms S1000
wf763_good S1000
wf763_positive terms S1000
wf763_plant terms S1000 'Use `repo-only-thing` here.' "backticked term not in the rest of the file: repo-only-thing"
# No gloss: the sample with its "such as ..." tail cut off.
wf763 plant "$WF763_SRC" 'A PR that reports no CI checks has nothing to wait for. The merge guard warns and allows. The approval rests on Review approving and on the pre-merge checks that apply passing.' > "$SANDBOX/nogloss.md"
grep -q 'without a gloss' <<<"$(wf763 check terms "$SANDBOX/nogloss.md")" || fail "S1000/neg-gloss — pre-merge check without a gloss passed"
# merge guard absent from the rest of the file: the term is then undefined.
wf763 plant "$WF763_SRC" "" | sed 's/[Mm]erge guard/merge gate/g' > "$SANDBOX/noguard.md"
wf763 plant "$SANDBOX/noguard.md" "$WF763_SAMPLE" > "$SANDBOX/noguard2.md"
grep -q 'merge guard' <<<"$(wf763 check terms "$SANDBOX/noguard2.md")" || fail "S1000/neg-guard — merge guard undefined elsewhere passed"

test_done
