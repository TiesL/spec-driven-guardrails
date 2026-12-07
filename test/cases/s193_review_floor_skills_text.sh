#!/usr/bin/env bash
# S193 — model-choice and pre-merge-review state the Review floor one way
# and document the floor-basis attribute.
# Covers: F39, F88
#
# Issue #392, R1/AC1/AC9, A24/A25 and human decisions 1-4. Seam: the two
# skills' text, read by paragraph (so an unrelated mention elsewhere cannot
# satisfy a statement). What the Reviewer then WRITES in floor-basis is
# judgment, not asserted; that the marker format documents it is.
#
# Issue #424 (V3, A33/A33a): the floor is on the model alone. The statements
# here that used to demand "model AND effort", the effort values, and "the
# gate flags a same-model Review at lower effort" are retired; they now pin the
# opposite (no effort in the Review row, no effort templates, no lower-effort
# finding claimed). The accepted same-model-lower-effort limit and its revisit
# trigger are S238 (AC7).
#
# Amended by #735 (A95 "The limit, restated", A97 addendum 4 finding 4). Retired: "at least as
# capable" and "on the model" (the Review floor is Review's table score at least Implementation's
# looked-up table score), the model-and-effort pairing bans in the Review row and in
# pre-merge-review (a score belongs to a (model, effort) entry) and "two different models have
# no ordering a script can check" (S980 forbids it; A97 splits what is checked from what is
# judged). Narrowed: the template ban on effort= now covers the legacy attribute only (effort="
# without launch- right before it; launch-effort="<label>" is the one attribute shown, S238).
# Kept: "not only when", the Implementation anchor, no different-model requirement, the #244
# history paragraph, the floor-basis arms, the full-id arm, the effort="unknown" ban and the
# alias arm (an alias and its full id are different ids; one table model only when the mapping
# lists both).
#
# Amended by #699 (A97 addendum 6, sections 6 and 11; F88): the Review floor is strictly higher
# than Implementation's looked-up table score, on a different table model, so the arm that refused
# a different-model requirement in the Review row retires (its positive form is S986). Kept: the
# Implementation anchor, the table-score statement and every other arm; the messages no longer
# describe the floor as "at least".

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

mc="$TEST_REPO_ROOT/skills/model-choice/SKILL.md"
pmr="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
for f in "$mc" "$pmr"; do
  [ -f "$f" ] || { fail "S193 — ${f#"$TEST_REPO_ROOT"/} is missing"; test_done; }
done

# --- model-choice -----------------------------------------------------------
# AC1: the Review row (a table row) states the floor as a table score relative to
# Implementation's looked-up score (#735), cheapest choice that clears it. The
# different-model requirement is #699's rule now (S986), so it is not refused here.
row="$(grep -E '^\| *Review *\|' "$mc" | head -1)"
[ -n "$row" ] || fail "S193/AC1 — model-choice has no Review row in its per-stage table"
grep -qiE 'table score' <<<"$row" || fail "S193/AC1 — the Review row must state the floor as Review's table score against Implementation's, got: $row"
grep -qiE 'implementation' <<<"$row" || fail "S193/AC1 — the Review row must anchor on Implementation, got: $row"

# the #244 paragraph stays as history and says it was reversed
para_has_all "$mc" 'Resolved contradiction \(#244' '#392' '(revers|superseded|replaced)' \
  || fail "S193/AC1 — the 'Resolved contradiction (#244)' paragraph must be kept as history and say #392 reversed it"

# the marker format: every Review marker carries floor-basis; the legacy
# attribute is no longer part of the format
grep -qE 'stage=Review.*floor-basis="' "$mc" \
  || fail "S193/AC9 — model-choice's marker format does not show floor-basis on the Review marker"
templates="$(test_source_match -E 'model-record: stage=' "$mc")"
# #735: launch-effort="<label>" is the one attribute shown; the legacy effort= is not
legacy_templates="$(sed 's/launch-effort=//g' <<<"$templates")"
if grep -qE 'effort=' <<<"$legacy_templates"; then
  fail "S193/#424 — model-choice's marker templates still carry the legacy effort attribute: $(grep -E 'effort=' <<<"$legacy_templates" | head -2)"
fi
if grep -qE 'stage=Review.*same-model-exception="<' "$mc"; then
  fail "S193/R3 — model-choice's marker format still offers same-model-exception"
fi
para_has_all "$mc" 'floor-basis' 'every Review' 'sentence|one line|free text' \
  || fail "S193/AC9 — model-choice must say floor-basis is required on every Review marker and is one sentence"
para_has_all "$mc" 'floor-basis' '(not|never|n.t) (verif|check|gate)' \
  || fail "S193/AC9 — model-choice must say the floor-basis text itself is not verified"

# what the gate checks and what it cannot
# #424: the gate no longer flags a same-model Review at lower effort
if para_has_all "$mc" 'model-record-gate' 'flags[^.]*(lower|below)[^.]*effort|(lower|below)[^.]*effort[^.]*is a finding|effort[^.]*(lower|below)[^.]*is a finding' \
  || para_has_all "$mc" 'compliance-evidence' 'effort not lower'; then
  fail "S193/#424 — model-choice still says a script flags or checks a lower effort"
fi
# #735: the "no ordering a script can check" statement is retired (A97: the table orders two models)
# #424, narrowed by #735: no legacy effort="unknown" or effort="<...>" attribute is documented; launch-effort is
mc_legacy="$(sed 's/launch-effort=//g' "$mc")"
if grep -qE 'effort="unknown"' "$mc" || grep -qE 'effort="<' <<<"$mc_legacy"; then
  fail "S193/#424 — model-choice still documents effort values for the legacy marker attribute"
fi
# human decision 4: the full id is documented, not required
para_has_all "$mc" '(full|complete) (model )?(id|identifier)' '(platform|reports)' \
  || fail "S193/decision4 — model-choice must document recording the full model id as the platform reports it"
para_has_all "$mc" 'alias' '(opus|short|abbreviat)' '(different|differ|not .*same)' \
  || fail "S193/decision4 — model-choice must say a short alias and the full id count as different models"
if para_has_all "$mc" 'alias' '(opus|short|abbreviat)' 'effort'; then
  fail "S193/#424 — the short-alias paragraph still talks about an effort comparison being skipped"
fi

# --- pre-merge-review --------------------------------------------------------
para_has_all "$pmr" 'Review' 'table score' 'Implementation' \
  || fail "S193/AC1 — pre-merge-review's Model choice paragraph must state the floor: Review's table score against Implementation's looked-up table score (#735, #699)"
if para_has_all "$pmr" 'different from' 'at least as skilled'; then
  fail "S193/AC1 — pre-merge-review still says 'different from, and at least as skilled as'"
fi
para_has_all "$pmr" 'floor-basis' 'Review' 'marker' \
  || fail "S193/AC9 — pre-merge-review does not document floor-basis on the Review marker"
para_has_all "$pmr" 'model-record-gate' 'floor-basis' '(missing|no|without)' \
  || fail "S193/AC9 — pre-merge-review must say the gate flags a Review marker without floor-basis"
if para_has_all "$pmr" 'model-record-gate' 'flags[^.]*(lower|below)[^.]*effort|(lower|below)[^.]*effort[^.]*is a finding|effort[^.]*(lower|below)[^.]*is a finding'; then
  fail "S193/#424 — pre-merge-review still says the gate flags a same-model Review at lower effort"
fi
para_has_all "$pmr" 'blind spot' 'model' \
  || fail "S193/AC1 — pre-merge-review's 'Its limits' must keep the correlated-blind-spots caveat"

test_done
