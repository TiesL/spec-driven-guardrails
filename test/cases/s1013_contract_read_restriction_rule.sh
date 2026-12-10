#!/usr/bin/env bash
# S1013 — role-contracts Shared stops the work on a refused read and forbids circumvention (#762 AC5)
# Covers: F9, F37
#
# Seam: the paragraph in "Shared, across all five roles" directly after the
# Finding-facts paragraph, read through test/fixtures/read-block-762.py. Facts, not
# wording: stop; report path, tool and refusal text; never through another tool; never
# change a setting or add a directory. The exact bytes are pinned by S1015 and S725.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

rb_real ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
rb_pos ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
for n in trigger-refused-read stop-the-work report-path report-tool report-refusal-text \
  never-through-another-tool never-change-setting never-add-directory; do
  rb_mut ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" kill "$n"
done
rb_mut ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" plant duplicate duplicated
rb_mut ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" plant outside-shared
rb_mut ac5 S1013 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" plant not-after-finding-facts misplaced

test_done
