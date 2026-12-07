#!/usr/bin/env bash
# S1017 — the "Pending adoption gate" runs one literal-form call with no variable assembly (#762 AC7, A92 D5 prime)
# Covers: F9, F37
#
# Seam: the "## Pending adoption gate" section of skills/pre-merge-review/SKILL.md through
# test/fixtures/read-block-762.py. One fenced block, one command line,
# "$SPEC_DRIVEN_GUARDRAILS_DIR/pending-changes.sh" ., and no `wf=`, `$(`, `readlink` or
# `.guardrails/source` in the section (the record: readlink is refused under the setting;
# an empty variable is the Shared rule's stop-and-report). Each is planted in a scratch copy.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

F="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
rb_real gate S1017 "$F"
rb_pos gate S1017 "$F"
rb_mut gate S1017 "$F" plant wf-variable
rb_mut gate S1017 "$F" plant command-substitution
rb_mut gate S1017 "$F" plant readlink
rb_mut gate S1017 "$F" plant guardrails-source
rb_mut gate S1017 "$F" plant second-call one-call

test_done
