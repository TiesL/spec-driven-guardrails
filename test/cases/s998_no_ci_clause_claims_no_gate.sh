#!/usr/bin/env bash
# S998 — the no-CI clause claims no gate that does not exist (#763 AC2)
# Covers: F55
#
# Seam: the same clause text as S996, scanned only in the clause (D6 stays
# elsewhere in the file until #903). The clause says plainly that no automated
# check stands in for CI, names no local ./check, no --no-tests and no D6,
# does not call anything the only automated gate, and does not say the merge
# guard runs anything. Each forbidden claim is planted in the sample and must
# be reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real ac2 S998
wf763_good S998
wf763_positive ac2 S998
wf763_kill ac2 S998 no-automated-check-stands-in-for-ci
wf763_plant ac2 S998 "The merge guard runs ./check first." 'forbidden: \./check'
wf763_plant ac2 S998 "Then ./check --no-tests is the only automated gate." 'forbidden: --no-tests'
wf763_plant ac2 S998 "D6 is the automated gate." 'forbidden: \bd6\b'
wf763_plant ac2 S998 "The only automated gate is the review." 'forbidden: only automated gate'
wf763_plant ac2 S998 "The merge guard runs the project checks locally." 'forbidden: guard\s+(runs'

test_done
