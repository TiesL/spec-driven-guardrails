#!/usr/bin/env bash
# S974 — `ms_compare` gives pass, fail or gap for an Implementation/Review pair from the table alone, and a gap on either side is never a pass.
# Covers: F87
#
# Issue #735 AC2 (A95, Lookup Module; A96 for what #699 changes). Seam: the
# sourced Module with FIXTURE table and mapping paths, with an explicit effort
# on both sides, except for the unrecorded-reviewer arms (D2-ii: a reviewer
# without a launch-effort is `gap effort-unrecorded`; the rest of the rule is S973).
# `ms_compare <table> <mapping> <author-id> <author-effort> <reviewer-id>
# <reviewer-effort>` prints `pass`, `fail` or `gap` and a detail that names both
# models, the rows used and both scores (or the gap code).
# The predicate in #735's PR is `>=` with no identity condition (A95). The
# arms that depend on that live in ONE function, `ge_predicate_arms`; #699
# makes the predicate strict and different and rewrites that function.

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

if [ ! -r "$TEST_REPO_ROOT/$MS_MODULE_REL" ]; then
  fail "S974 — $MS_MODULE_REL does not exist (A95: the one lookup Module)"
  test_done
fi

verdict() { printf '%s' "$ms_out" | head -n 1 | awk '{print $1}'; }
want() { # <label> <verdict> <author-id> <author-effort> <reviewer-id> <reviewer-effort>
  ms_compare_t "$3" "$4" "$5" "$6"
  [ "$(verdict)" = "$2" ] || fail "S974 $1 — author $3/$4 against reviewer $5/$6: want '$2', got (rc=$ms_rc): $ms_out"
}

# --- pass: the reviewer's row is above the author's ---------------------------
want "reviewer row above the author's (other model)" pass beta-1 high alpha-1 high
ms_compare_t beta-1 high alpha-1 high
# the detail names both table models, both efforts and both scores
for need in "Fixture Beta" "Fixture Alpha" 40 50; do
  grep -qF -- "$need" <<<"$ms_out" || fail "S974 pass detail — must name '$need' (both models, rows and scores), got: $ms_out"
done
[ "$(printf '%s\n' "$ms_out" | grep -c .)" -le 2 ] || fail "S974 — verdict plus one detail line, got: $ms_out"
want "other provider, higher row" pass beta-1 max gamma-1 high
want "a higher effort of the same model" pass alpha-1 low alpha-1 max

# --- fail: the reviewer's row is below the author's ----------------------------
want "reviewer row below the author's" fail alpha-1 high beta-1 high
ms_compare_t alpha-1 high beta-1 high
for need in "Fixture Alpha" "Fixture Beta" 50 40; do
  grep -qF -- "$need" <<<"$ms_out" || fail "S974 fail detail — must name '$need', got: $ms_out"
done
want "the same model at a lower effort (60 against 30)" fail alpha-1 max alpha-1 low
want "an author at the table's top row against a lower one" fail alpha-1 max gamma-1 high
want "other provider, lower row" fail alpha-1 high gamma-1 low

# --- gap: any lookup that is not ok is a gap, on either side, never a pass ----
for pair in \
  "nope-1 high alpha-1 high|author unmapped" \
  "alpha-1 high nope-1 high|reviewer unmapped" \
  "ghost-1 high alpha-1 high|author has no row" \
  "beta-1 high ghost-1 high|reviewer has no row" \
  "alpha-1 medium alpha-1 high|author effort has no row" \
  "beta-1 high alpha-1 medium|reviewer effort has no row" \
  "dup-1 high alpha-1 high|author row duplicated" \
  "beta-1 high dup-1 high|reviewer row duplicated" \
  "amb-1 high alpha-1 high|author id ambiguous" \
  "nope-1 high nope-2 high|both unmapped"; do
  args="${pair%%|*}"
  # shellcheck disable=SC2086
  want "gap: ${pair#*|}" gap $args
done
# the gap detail names the code and the side that failed
ms_compare_t nope-1 high alpha-1 high
grep -qF id-unmapped <<<"$ms_out" || fail "S974 gap detail — must quote the gap code id-unmapped, got: $ms_out"
grep -qF nope-1 <<<"$ms_out" || fail "S974 gap detail — must name the id that failed, got: $ms_out"
ms_compare_t beta-1 high ghost-1 high
grep -qF entry-missing <<<"$ms_out" || fail "S974 gap detail — must quote the gap code entry-missing, got: $ms_out"
# D2-ii: a reviewer without a recorded effort is a gap, never a pass, even where every row would pass
want "gap: reviewer without an effort (every beta row is below the author's alpha rows)" gap alpha-1 high beta-1 ""
want "gap: reviewer without an effort, unrecorded on both sides" gap alpha-1 "" alpha-1 ""
ms_compare_t beta-1 low alpha-1 ""
grep -qF effort-unrecorded <<<"$ms_out" || fail "S974 gap detail — must quote the gap code effort-unrecorded, got: $ms_out"
grep -qF alpha-1 <<<"$ms_out" || fail "S974 gap detail — must name the reviewer id that has no effort, got: $ms_out"
# a table that cannot be read, or is invalid, is a gap for any pair that would pass
ms_compare_t beta-1 high alpha-1 high "$SANDBOX/missing.md" "$SANDBOX/fx/ids.tsv"
[ "$(verdict)" = gap ] || fail "S974 — no table file: want gap, got: $ms_out"
{ ms_fixture_table; printf '| BetaCo | Fixture Zed | high | forty |\n'; } >"$SANDBOX/bad.md"
ms_compare_t beta-1 high alpha-1 high "$SANDBOX/bad.md" "$SANDBOX/fx/ids.tsv"
[ "$(verdict)" = gap ] || fail "S974 — invalid table: want gap, got: $ms_out"
ms_compare_t beta-1 high alpha-1 high "$SANDBOX/fx/table.md" "$SANDBOX/missing.tsv"
[ "$(verdict)" = gap ] || fail "S974 — no mapping file: want gap, got: $ms_out"

# --- the #735 predicate (>=); #699 rewrites this function ----------------------
ge_predicate_arms() {
  want "equal scores pass under >= (#699 makes this fail)" pass alpha-1 high gamma-1 high
  want "the same model at the same effort passes under >= (#699 makes this fail)" pass alpha-1 high alpha-1 high
  want "an alias of the same model at the same effort passes under >= (#699: same model fails)" pass alpha-1 high alpha-short high
}
ge_predicate_arms

test_done
