#!/usr/bin/env bash
# S973 — an effort the launch did not record is resolved by ONE stated rule, never ignored (PENDING D2: written for the Architect's recommendation, the bracket).
# Covers: F87
#
# Issue #735 AC1, AC2 (A95, Effort). D2 is an open maintainer decision (#907,
# https://github.com/TiesL/spec-driven-guardrails/issues/907#issuecomment-7447951955).
# THIS WHOLE FILE is the only place that depends on it. If the maintainer
# answers D2-a (a declared default per runtime id) or D2-c (an unrecorded
# effort refers), replace the expectations in `d2_expectations` below and nothing else.
#   D2-b (recommended, written here): as `author`, the model's highest-scoring
#   row; as `candidate`, its lowest-scoring row.
#   D2-a: the mapping's default-effort row (needs a third mapping column in the fixture helper).
#   D2-c: `gap TAB effort-unrecorded TAB ...` for every empty effort.
# Whatever D2 is, an empty effort is never silently treated as a pass: the
# last block (D2-independent) pins that an unrecorded pair cannot pass where a
# real pair would fail.

set -uo pipefail
# shellcheck disable=SC2154 # ms_out and ms_rc are set by test/fixtures/model-score-helpers.sh
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
ms_write_fixtures "$SANDBOX/fx"
t=$'\t'

if [ ! -r "$TEST_REPO_ROOT/$MS_MODULE_REL" ]; then
  fail "S973 — $MS_MODULE_REL does not exist (A95: the one lookup Module)"
  test_done
fi

d2_expectations() {
  # D2-b: the bracket
  ms_lookup_t alpha-1 "" author
  [ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}max${t}60" ] || fail "S973 D2-b author side: the highest row (max, 60), got: $ms_out"
  ms_lookup_t alpha-1 "" candidate
  [ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}low${t}30" ] || fail "S973 D2-b candidate side: the lowest row (low, 30), got: $ms_out"
  ms_lookup_t solo-1 "" author
  [ "$(ms_first)" = "ok${t}Fixture Solo${t}BetaCo${t}high${t}35" ] || fail "S973 D2-b single-row model, author: got: $ms_out"
  ms_lookup_t solo-1 "" candidate
  [ "$(ms_first)" = "ok${t}Fixture Solo${t}BetaCo${t}high${t}35" ] || fail "S973 D2-b single-row model, candidate: got: $ms_out"
  # an unmapped id or a model without rows is still a gap, whatever the effort
  ms_lookup_t nope-1 "" candidate
  case "$(ms_first)" in "gap${t}id-unmapped${t}"*) : ;; *) fail "S973 D2-b unmapped id with no effort: got: $ms_out" ;; esac
  ms_lookup_t ghost-1 "" candidate
  case "$(ms_first)" in "gap${t}entry-missing${t}"*) : ;; *) fail "S973 D2-b model with no rows, no effort: got: $ms_out" ;; esac
  # compare: the bracket is sound, it never passes a pair the real efforts could fail
  ms_compare_t alpha-1 "" alpha-1 ""   # author 60 against candidate 30
  [ "$(ms_first | awk '{print $1}')" = fail ] || fail "S973 D2-b compare, both unrecorded, same model (60 against 30): want fail, got: $ms_out"
  ms_compare_t beta-1 low alpha-1 ""   # author 20 against candidate 30
  [ "$(ms_first | awk '{print $1}')" = pass ] || fail "S973 D2-b compare, author recorded low (20), candidate unrecorded (30): want pass, got: $ms_out"
  ms_compare_t alpha-1 low gamma-1 ""  # author 30 against candidate 20
  [ "$(ms_first | awk '{print $1}')" = fail ] || fail "S973 D2-b compare, author 30, candidate unrecorded lowest 20: want fail, got: $ms_out"
}
d2_expectations

# D2-independent: no branch passes a pair that the recorded rows would fail.
ms_compare_t alpha-1 max beta-1 ""   # author 60 against any beta row (<= 45)
case "$(ms_first | awk '{print $1}')" in
  pass) fail "S973 — author at the model's top row against another model with an unrecorded effort must not pass (every row of the candidate is lower), got: $ms_out" ;;
esac

test_done
