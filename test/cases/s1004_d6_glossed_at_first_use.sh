#!/usr/bin/env bash
# S1004 — the first use of D6 says what it is and where it is defined (#903 AC2)
# Covers: F76
#
# Seam: test/fixtures/wf903.py, group gloss. The first line of the file that uses
# D6 (line 9 of policy/WORKFLOW.md) carries "promotion evidence" and the section
# "During the work", and that section exists. Controls: gloss removed; place
# removed; the named section missing from the file.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf903_real gloss S1004
wf903_good S1004
wf903_positive gloss S1004
wf903_replace gloss S1004 "satisfy D6" "It receives only explicitly promoted heads that satisfy D6 below." "does not say what it is"
wf903_replace gloss S1004 "satisfy D6" "It receives only explicitly promoted heads that satisfy D6 (promotion evidence) below." "does not say where it is defined"
wf903_replace gloss S1004 "satisfy D6" "It receives only explicitly promoted heads that satisfy D6 (see During the work below)." "does not say what it is"
wf903_replace gloss S1004 "## During the work" "## While working" "the section the first use names does not exist"

test_done
