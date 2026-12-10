#!/usr/bin/env bash
# S1002 — no D6 sentence names a gate, stamp or adopter class only this repository has (#903 AC1, AC8)
# Covers: F76
#
# Seam: test/fixtures/wf903.py, group removed. Scope: every sentence of the D6
# paragraph and every other sentence that uses D6, in policy/WORKFLOW.md and
# its three generated copies. "whole-file stamp gate", "runner-generated
# stamp" and "fast-check adopters" occur in none. Each term planted in each of
# the five D6 places (lines 9, 24, 25, 26, 27) is reported by name.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf903_real removed S1002
wf903_good S1002
wf903_positive removed S1002
for t in "whole-file stamp gate" "runner-generated stamp" "fast-check adopters"; do
  wf903_plant_all removed S1002 "$t" "removed term: $t"
done

test_done
