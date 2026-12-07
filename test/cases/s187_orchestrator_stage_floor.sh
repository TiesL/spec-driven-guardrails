#!/usr/bin/env bash
# S187 — ORCHESTRATOR.md tells the orchestrator to assess each stage's floor
# per model-choice and to choose the model per stage, as a floor score against
# the tracked table; effort is recorded only as the launch's launch-effort (#735).
# Covers: F39, F87, F88
#
# Amended by #699 (A97 addendum 6, section 3; F88): arm 6 is inverted. OR28 now requires
# the strict-and-different Review rule (a table score strictly higher than Implementation's,
# on a different table model), so the paragraph must state it and no sentence may say a
# different model is not required. Before #699 the arm passed only because OR28 said
# "different table model", which its pattern did not match.
#
# Amended by #735 (A95, A97; OR28 and OR29 change): Review's floor is Implementation's
# looked-up SCORE (no longer "the recorded model alone"), and effort is no longer "neither
# chosen nor recorded": every dispatch sets it, in the launch command or as the dispatch
# tool's `effort` argument, and it is recorded as launch-effort where the dispatch set it
# (A97 addendum 2). No OR29 text says the tool takes no effort. What an unrecorded effort
# resolves to is not asserted here. S983 owns OR28, OR29 and OR31 line by line.
#
# Issue #392, R5/AC8 and Architect A24 (the #371 dry-run finding: one model
# and one effort everywhere). What the orchestrating session then actually
# CHOOSES is model behaviour and cannot be asserted here (human dry run on
# the scratch repo); this is the mechanical proxy: the instruction exists as
# one coherent paragraph (so unrelated text cannot satisfy it), names no
# model or tier, carries no different-model rule, and says that the dispatch
# tool takes no effort, so effort is neither chosen nor recorded in markers
# (#424, A33: the sentences about finding out the effort and about asking
# the human when it is unknown are gone; S238 searches every text for them).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

orch="$TEST_REPO_ROOT/skills/role-contracts/ORCHESTRATOR.md"
if [ ! -f "$orch" ]; then
  fail "S187 — skills/role-contracts/ORCHESTRATOR.md does not exist"
  test_done
fi

# 1. One paragraph carries the per-stage floor assessment: it points at
#    model-choice, talks about the stage's floor, "each/per/separately" per
#    stage, and the Review-vs-Implementation rule, now on the table's score (#735).
para_has_all "$orch" 'model-choice' 'floor' \
  '(each|per|every) stage|stage by stage|separately' \
  'Implementation' 'Review' 'score' 'table' \
  || fail "S187/#735 — no single paragraph of ORCHESTRATOR.md assesses each stage's floor per model-choice, per stage, with Review's floor set by Implementation's score in the table"
# the paragraph no longer anchors Review to Implementation's recorded MODEL alone, and never pairs the rule with "model and effort together"
! para_has_all "$orch" 'at least as capable as Implementation.s recorded model' \
  || fail "S187/#735 — ORCHESTRATOR.md still anchors Review to Implementation's recorded model (the comparison is on the table's score)"
! para_has_all "$orch" 'at least as capable' 'Implementation' 'model and effort' \
  || fail "S187/#424 — the Review floor in ORCHESTRATOR.md must not be 'model and effort together'"

# 2. Per stage, not one pair for the whole run (the dry-run finding).
para_has_all "$orch" 'model-choice' \
  '(never|not|instead of|rather than)[^.]*(one|a single|the same) (model|pair|combination|setting|choice)' \
  || fail "S187/AC8 — ORCHESTRATOR.md does not rule out choosing one model for every stage"

# 3. Every dispatch sets the effort, in the launch command or as the dispatch tool's
#    `effort` argument, and it is recorded as launch-effort (#735, A95, A97 addendum 2).
#    "Neither chosen nor recorded" and "the same model at a lower effort meets the floor"
#    are gone, and no text says the dispatch tool takes no effort.
para_has_all "$orch" 'model-choice|OR29' \
  '(dispatch|dispatching) tool' '`effort` argument' \
  'launch-effort' 'launch' \
  || fail "S187/#735 — ORCHESTRATOR.md has no paragraph saying the dispatch tool's effort argument or the launch command sets the effort and that it is recorded as launch-effort"
! grep -qiE '(takes|has|exposes|accepts) no effort|no effort (parameter|argument|setting)' "$orch" \
  || fail "S187/#735 — ORCHESTRATOR.md still says the dispatch tool takes no effort: $(grep -niE '(takes|has|exposes|accepts) no effort|no effort (parameter|argument|setting)' "$orch" | head -2 | cut -c1-140)"
! grep -qiE 'neither chosen nor (recorded|checked)|same model at (a )?lower effort meets' "$orch" \
  || fail "S187/#735 — ORCHESTRATOR.md still carries the model-only effort rule: $(grep -niE 'neither chosen nor|lower effort meets' "$orch" | head -2 | cut -c1-140)"

# 4. The chosen model reaches the role through the dispatch prompt, with the
#    ready-made marker line (#402), and that command has no --effort (#424).
para_has_all "$orch" 'model-choice' '(dispatch )?prompt' '(model-record|marker line)' 'model' \
  || fail "S187/AC8 — ORCHESTRATOR.md does not tell the orchestrator to name the chosen model in the dispatch prompt for the role's model-record marker"
! grep -qE -- '--effort' "$orch" || fail "S187/#424 — ORCHESTRATOR.md still has --effort in a command: $(grep -n -- '--effort' "$orch" | head -2)"

# 5. No model or tier name hardcoded (floors stay qualitative).
if grep -qiE '\b(opus|sonnet|haiku|fable|gpt-?[0-9]|gemini|llama)\b|claude-[a-z]+-[0-9]' "$orch"; then
  fail "S187/R1 — ORCHESTRATOR.md names a model: $(grep -iE '\b(opus|sonnet|haiku|fable|gpt-?[0-9]|gemini|llama)\b|claude-[a-z]+-[0-9]' "$orch" | head -3)"
fi
if grep -qiE '\b(top|highest|strongest|cheapest|lightest|smallest)[- ]tier\b|\b(tier|tier-)[ -]?[0-9]\b' "$orch"; then
  fail "S187/R1 — ORCHESTRATOR.md names a tier"
fi

# 6. #699: the different-model rule is required, not refused. One paragraph states
#    that Review needs a table score strictly higher than Implementation's and a
#    different table model; no sentence says a different model is not required.
para_has_all "$orch" 'Review' 'Implementation' 'strictly higher' 'different (table )?model' \
  || fail "S187/#699 — no paragraph of ORCHESTRATOR.md requires Review's table score strictly higher than Implementation's on a different table model"
sentences="$(tr '\n' ' ' < "$orch" | sed -E 's/\. +/.\
/g')"
bad=""
while IFS= read -r sentence; do
  grep -qiE '(different|another|second|separate|distinct|other|independent) (table )?(model|llm)' <<<"$sentence" || continue
  grep -qiE "(not|n.t|never|no) (be )?(required|needed|necessary|mandatory)|need not|does not have to|doesn.t have to" <<<"$sentence" || continue
  bad="$bad$sentence"$'\n'
done <<<"$sentences"
[ -z "$bad" ] || fail "S187/#699 — ORCHESTRATOR.md still says a different model is not required: $bad"

test_done
