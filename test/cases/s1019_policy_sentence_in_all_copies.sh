#!/usr/bin/env bash
# S1019 — the policy sentence is the same text in WORKFLOW.md, AGENTS.md and adapters/codex/AGENTS.md, and the copies are in sync (#762 AC7)
# Covers: F9, F37
#
# Seam: step 3 of "Wrapping up" in policy/WORKFLOW.md and its three generated copies
# (read through test/fixtures/read-block-762.py), and ./check-workflow-adapters.sh. In a
# scratch copy of the tracked tree the proposed sentence goes into the policy file and is
# dropped from one generated copy: the adapter check reports drift and the copy is reported;
# after ./generate-workflow-adapters.sh all four carry the same sentence and the adapter
# check passes. A copy that differs by one word is reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

COPIES="policy/WORKFLOW.md WORKFLOW.md AGENTS.md adapters/codex/AGENTS.md"
# same_text ROOT: every copy under ROOT holds the sentence, and all four texts are equal.
same_text() {
  local root="$1" f t first="" bad=""
  for f in $COPIES; do
    t="$(rb check policy-text "$root/$f" 2>&1)"
    [ -n "$t" ] || { bad="$bad $f(no sentence)"; continue; }
    if [ -z "$first" ]; then first="$t"; elif [ "$t" != "$first" ]; then bad="$bad $f(differs)"; fi
  done
  printf '%s' "$bad"
}

bad="$(same_text "$TEST_REPO_ROOT")"
[ -z "$bad" ] || fail "S1019/real — copies without the same sentence:$bad"

# Scratch tree: the tracked files only.
T="$SANDBOX/tree"
mkdir -p "$T"
(cd "$TEST_REPO_ROOT" && git ls-files -z | xargs -0 tar -cf -) | tar -xf - -C "$T"
rb put policy "$T/policy/WORKFLOW.md" "$T/policy/WORKFLOW.md.new" && mv "$T/policy/WORKFLOW.md.new" "$T/policy/WORKFLOW.md"
# Drift, whatever the start state: the sentence is dropped from one generated copy.
rb mutate policy "$T/adapters/codex/AGENTS.md" "$T/drop.md" --plant drop && mv "$T/drop.md" "$T/adapters/codex/AGENTS.md"
if (cd "$T" && ./check-workflow-adapters.sh >/dev/null 2>&1); then
  fail "S1019/neg-drift — the adapter check passed with the sentence missing from a generated copy"
fi
grep -q 'adapters/codex/AGENTS.md(no sentence)' <<<"$(same_text "$T")" || fail "S1019/neg-copies — a copy without the sentence was not reported"
(cd "$T" && ./generate-workflow-adapters.sh >/dev/null 2>&1) || fail "S1019/pos — generation failed in the scratch tree"
(cd "$T" && ./check-workflow-adapters.sh >/dev/null 2>&1) || fail "S1019/pos — the adapter check fails after generation"
bad="$(same_text "$T")"
[ -z "$bad" ] || fail "S1019/pos — after generation:$bad"
# One word changed in one copy is reported as differing.
sed 's/type `\$SPEC_DRIVEN_GUARDRAILS_DIR` as its value/type `$SPEC_DRIVEN_GUARDRAILS_DIR` as the value/' "$T/AGENTS.md" > "$T/AGENTS.md.new" && mv "$T/AGENTS.md.new" "$T/AGENTS.md"
grep -q 'AGENTS.md(differs)' <<<"$(same_text "$T")" || fail "S1019/neg-word — a changed word in AGENTS.md was not reported"

test_done
