#!/usr/bin/env bash
# S127-S129 — model-choice never fixes a model, tier or score in a floor;
# covers every pipeline stage, with the first floored on task demands;
# pre-merge-review cross-references it instead of restating it.
# Covers: F26
#
# Amended by #735 (A95 "Never name a model or tier is resolved once", A97 addendum 4
# finding 4): the section is now "## Never fix a model, tier or score in a floor"; the stage
# anchor is Review's alone (Review's table score against Implementation's looked-up score),
# so "the stage before it" and "at least as capable" are retired. The token "never as a" is
# DROPPED (the design takes no position; QA's choice): it was a phrase of the retired
# section, and what it protected (a floor is not stated as a model) is held by the heading,
# the tier-label scan of the floor table below, and S981.
#
# Documentation-content assertions, not behavior: these scenarios verify
# prose in skills/model-choice/SKILL.md and skills/pre-merge-review/
# SKILL.md, found unclaimed by any test file while resolving #272's
# orphan headings.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

model_choice="$TEST_REPO_ROOT/skills/model-choice/SKILL.md"
[ -f "$model_choice" ] || { fail "S127 — skills/model-choice/SKILL.md is missing"; test_done; }
mc_content="$(cat "$model_choice")"

# S127: no model name, tier or score appears as part of a floor instruction.
case "$mc_content" in
  *"## Never fix a model, tier or score in a floor"*) : ;;
  *) fail "S127 — no section states the never-fix-a-model-tier-or-score rule (A95), got section headings: $(grep '^##' "$model_choice")" ;;
esac
case "$mc_content" in
  *"## Never name a model or tier"*) fail "S127 — the retired heading '## Never name a model or tier' is still there (A95 replaces it)" ;;
esac
# The per-stage floor table itself must not smuggle in a concrete model
# name or a bare tier label as a floor.
floor_table="$(awk '/^## Per-stage floors/{p=1} p; /^## The first stage/{exit}' "$model_choice")"
case "$floor_table" in
  *"mid-tier"*|*"flagship"*) fail "S127 — the floor table names a tier label directly: $floor_table" ;;
  *) : ;;
esac

# S128: all five pipeline stages named, each with its own floor; the
# first stage floors on task demands, not a predecessor.
for stage in Discovery Planning Test Implementation Review; do
  assert_contains "S128 — names stage $stage" "$stage" "$mc_content"
done
# #735 (A95): only Review's floor is anchored to a predecessor (Implementation's looked-up score); "the stage before it" is retired.
review_row="$(grep -E '^\| *Review ' <<<"$floor_table")"
assert_contains "S128 — Review's floor is anchored to Implementation" "Implementation" "$review_row"
assert_contains "S128 — the floor section says which stage is anchored to a predecessor" "predecessor" "$floor_table"
case "$floor_table" in
  *"the stage before it"*) fail "S128 — 'the stage before it' is retired: Review is the only stage anchored to a predecessor (A95)" ;;
esac
assert_contains "S128 — the first stage has no predecessor" "no predecessor" "$mc_content"

# S129: pre-merge-review's Model choice section cross-references
# model-choice instead of restating the principle, while still stating
# its own stage's floor and always-record requirement.
pmr="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
[ -f "$pmr" ] || { fail "S129 — skills/pre-merge-review/SKILL.md is missing"; test_done; }
model_choice_section="$(awk '/^## Model choice/{p=1; print; next} p && /^## /{exit} p' "$pmr")"
[ -n "$model_choice_section" ] || fail "S129 — pre-merge-review/SKILL.md has no 'Model choice' section"
assert_contains "S129 — refers to the model-choice skill" "model-choice" "$model_choice_section"
# #735 (A95; OR28): the Review floor is Review's table score at least Implementation's looked-up table score. "at least as capable" and "on the model" are retired.
assert_contains "S129 — states the reviewer floor as a table score against Implementation (#735)" "table score" "$model_choice_section"
assert_contains "S129 — the reviewer floor is anchored to Implementation" "Implementation" "$model_choice_section"
assert_contains "S129 — states the always-record requirement" "not only when" "$model_choice_section"

test_done
