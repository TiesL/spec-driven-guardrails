#!/usr/bin/env bash
# S969 — nothing that passes today for a good reason starts failing: a fresh scaffold, this repository's own spec files, the twin copy (#760 AC5)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Regression pin: green on today's script and must stay green. It holds
# AC5's promise (S63's meaning, epic #800 AC3) while the reader is replaced.
# Falsifiers: the scaffold fails on day one, this repository stops printing
# `traceability: ok`, the root copy differs from the template (S124).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

template="$TEST_REPO_ROOT/templates/check-traceability.sh"
root="$TEST_REPO_ROOT/check-traceability.sh"
[ -x "$template" ] || { fail "S969 — templates/check-traceability.sh is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# A freshly adopted project: its own scaffolded copy, with the template
# placeholder line present, passes with the usual warning.
project="$(fresh_project fresh)"
adopt "$project"
[ -x "$project/check-traceability.sh" ] || fail "S969 — adopt.sh did not scaffold an executable check-traceability.sh"
grep -qF '**Covers:** <F<n>>' "$project/TEST-SCENARIOS.md" \
  || fail "S969 — the scaffold no longer carries the placeholder line, so this fixture proves nothing"
out="$("$project/check-traceability.sh" "$project" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S969 — scaffolded copy failed on a fresh project (exit $rc): $out"
# The template itself, on the same project.
out="$("$template" "$project" 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S969 — the template failed on a fresh project (exit $rc): $out"
case "$out" in *"traceability: ok"*|*"warning"*) : ;; *) fail "S969 — fresh project gave neither ok nor the warning: $out" ;; esac

# This repository's own PRD.md and TEST-SCENARIOS.md.
for s in "$template" "$root"; do
  out="$("$s" "$TEST_REPO_ROOT" 2>&1)"; rc=$?
  [ "$rc" -eq 0 ] || fail "S969 — ${s#"$TEST_REPO_ROOT"/} failed on this repository (exit $rc): $out"
  assert_contains "S969 — ${s#"$TEST_REPO_ROOT"/} on this repository" "traceability: ok" "$out"
done

# S124: the root copy is byte-identical to the template.
cmp -s "$template" "$root" || fail "S969 — check-traceability.sh differs from templates/check-traceability.sh"

test_done "S969"
