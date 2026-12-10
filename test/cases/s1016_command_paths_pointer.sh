#!/usr/bin/env bash
# S1016 — "Command paths" in pre-merge-review points to the Shared literal-path rule and keeps the resolver's keys (#762 AC7)
# Covers: F9, F37
#
# Seam: the "**Command paths.**" paragraph of skills/pre-merge-review/SKILL.md through
# test/fixtures/read-block-762.py. S162 and S525 key on three raw substrings of it
# ("**Command paths.**", "physical guardrails checkout", "$SPEC_DRIVEN_GUARDRAILS_DIR/<path>");
# they stay, and the paragraph gains a pointer naming role-contracts, Shared and the
# literal value. Each key and the pointer is removed in a scratch copy and must be reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

F="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
rb_real cmdpaths S1016 "$F"
rb_pos cmdpaths S1016 "$F"
rb_mut cmdpaths S1016 "$F" kill pointer-to-shared-rule
rb_mut cmdpaths S1016 "$F" kill resolver-substring-1 no-paragraph
rb_mut cmdpaths S1016 "$F" kill resolver-substring-2 resolver-substring
rb_mut cmdpaths S1016 "$F" kill resolver-substring-3 resolver-substring

test_done
