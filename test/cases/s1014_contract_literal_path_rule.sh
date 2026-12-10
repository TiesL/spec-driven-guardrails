#!/usr/bin/env bash
# S1014 — role-contracts Shared tells a role to run guardrails scripts by their literal path and to stop when the variable is empty (#762 AC7, A92 D5 prime)
# Covers: F9, F37
#
# Seam: the paragraph directly after the S1013 paragraph. Facts: type the variable value,
# never the variable or another `$` expansion; learn it from the dispatch prompt or
# `printenv SPEC_DRIVEN_GUARDRAILS_DIR`; if neither gives a path, stop that step and report
# that the variable is empty, naming the script. Absent: readlink, find, .guardrails/source,
# a Codex branch (the record: readlink is refused under the setting).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

rb_real ac7 S1014 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
rb_pos ac7 S1014 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
for n in literal-value-not-variable no-other-dollar-expansion why-read-restricted source-dispatch-prompt \
  source-printenv empty-stops-the-step empty-reports-variable-empty empty-names-the-script no-search-for-checkout; do
  rb_mut ac7 S1014 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" kill "$n"
done
for n in readlink find guardrails-source codex-branch read-the-checkout; do
  rb_mut ac7 S1014 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" plant "$n"
done
rb_mut ac7 S1014 "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" plant duplicate duplicated

test_done
