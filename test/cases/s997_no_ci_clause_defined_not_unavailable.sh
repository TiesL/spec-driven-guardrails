#!/usr/bin/env bash
# S997 — the no-CI clause keeps the advance approval defined and available (#763 AC1, maintainer decision 2)
# Covers: F55
#
# Seam: the same clause text as S996. The approval stays one TiesL may give in
# advance: the clause says what it rests on, and neither calls it unavailable,
# not valid or not possible without CI, nor waits for ci-gate-on-merge.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real defined S997
wf763_good S997
wf763_positive defined S997
wf763_kill defined S997 approval-stays-given-in-advance
wf763_plant defined S997 "An advance approval is unavailable for a project with no CI." "forbidden: unavailable"
wf763_plant defined S997 "Advance approval waits until ci-gate-on-merge is yes." "forbidden: ci-gate-on-merge"
wf763_plant defined S997 "Advance approval is not valid without CI." "forbidden: is not (valid|possible)"

test_done
