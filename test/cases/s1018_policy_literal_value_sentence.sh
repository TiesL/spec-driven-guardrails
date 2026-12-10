#!/usr/bin/env bash
# S1018 — policy/WORKFLOW.md step 3 says to type the variable's value and to stop when it is empty (#762 AC7, A92 D5 prime)
# Covers: F9, F37
#
# Seam: the sentence after the `wait-for-ci.sh` sentence in step 3 of "Wrapping up" in
# policy/WORKFLOW.md (for sessions that do not load role-contracts), through
# test/fixtures/read-block-762.py. Facts: type the value (`printenv SPEC_DRIVEN_GUARDRAILS_DIR`),
# not the variable; a read-restricted project blocks a command that expands a variable; if it
# prints nothing, stop and report, and do not search for the checkout. Absent: readlink, find,
# `.guardrails/source`. Each fact is killed in a scratch copy and must be reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

F="$TEST_REPO_ROOT/policy/WORKFLOW.md"
rb_real policy S1018 "$F"
rb_pos policy S1018 "$F"
for n in literal-value printenv why-read-restricted empty-stop-and-report empty-no-search; do
  rb_mut policy S1018 "$F" kill "$n"
done
for n in readlink find guardrails-source; do rb_mut policy S1018 "$F" plant "$n"; done

test_done
