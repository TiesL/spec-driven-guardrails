#!/usr/bin/env bash
# S973 — an effort the launch did not record is resolved by ONE stated rule, never ignored: an author counts at its model's highest row, a candidate is a gap (D2-ii, decided).
# Covers: F87
#
# Issue #735 AC1, AC2 (A95, Effort and Lookup order). D2-ii is decided (#907 issue
# comment 7458694471): `author` side without an effort: the model's highest-scoring
# row, with <effort-used> `unrecorded`; `candidate` side without an effort:
# `gap TAB effort-unrecorded TAB <runtime-id> has no launch-effort; dispatch the Review
# again with an explicit effort`. The gap comes after the table, mapping and model
# gaps (Lookup order). The expectations are the stated rule, applied by hand to the
# fixture table; none is read from the Module.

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

# --- author side: the model's highest row, <effort-used> `unrecorded`
ms_lookup_t alpha-1 "" author
[ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}unrecorded${t}60" ] || fail "S973 author side: the highest row (60), effort-used unrecorded, got: $ms_out"
ms_lookup_t beta-1 "" author
[ "$(ms_first)" = "ok${t}Fixture Beta${t}AlphaCo${t}unrecorded${t}45" ] || fail "S973 author side, second model: the highest row (45), got: $ms_out"
ms_lookup_t solo-1 "" author
[ "$(ms_first)" = "ok${t}Fixture Solo${t}BetaCo${t}unrecorded${t}35" ] || fail "S973 author side, single-row model: got: $ms_out"
ms_lookup_t dup-1 "" author
case "$(ms_first)" in "gap${t}entry-ambiguous${t}"*) : ;; *) fail "S973 author side, a duplicated key among the model's rows: want gap entry-ambiguous, got: $ms_out" ;; esac
# a recorded effort is still looked up exactly, on either side
ms_lookup_t alpha-1 low author
[ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}low${t}30" ] || fail "S973 author side with a recorded effort: got: $ms_out"

# --- candidate side: a gap, with the stated detail
want_detail() { # <id>
  [ "$(ms_first)" = "gap${t}effort-unrecorded${t}$1 has no launch-effort; dispatch the Review again with an explicit effort" ] \
    || fail "S973 candidate side, $1 without an effort: want gap effort-unrecorded with the re-dispatch detail, got: $ms_out"
}
ms_lookup_t alpha-1 "" candidate; want_detail alpha-1
ms_lookup_t solo-1 "" candidate; want_detail solo-1   # even a single-row model: no score without a recorded effort
ms_lookup_t alpha-short "" candidate; want_detail alpha-short   # the detail names the runtime id as given
# the gaps that come first in the lookup order
ms_lookup_t nope-1 "" candidate
case "$(ms_first)" in "gap${t}id-unmapped${t}"*) : ;; *) fail "S973 order: an unmapped id comes before the effort: got: $ms_out" ;; esac
ms_lookup_t amb-1 "" candidate
case "$(ms_first)" in "gap${t}id-ambiguous${t}"*) : ;; *) fail "S973 order: an ambiguous id comes before the effort: got: $ms_out" ;; esac
ms_lookup_t ghost-1 "" candidate
case "$(ms_first)" in "gap${t}entry-missing${t}"*) : ;; *) fail "S973 order: a model with no rows comes before the effort: got: $ms_out" ;; esac
printf '%s\n' '| Bad | line without enough cells |' >>"$SANDBOX/fx/table.md"
ms_lookup_t alpha-1 "" candidate
case "$(ms_first)" in "gap${t}table-invalid${t}"*) : ;; *) fail "S973 order: an invalid table comes before the effort: got: $ms_out" ;; esac
ms_write_fixtures "$SANDBOX/fx"

# --- compare: the author counts at its highest row, the reviewer needs a recorded effort
ms_compare_t alpha-1 "" alpha-1 ""
[ "$(ms_first | awk '{print $1}')" = gap ] || fail "S973 compare, reviewer without an effort: want gap, got: $ms_out"
grep -q 'effort-unrecorded' <<<"$ms_out" || fail "S973 compare, reviewer without an effort: the output must name effort-unrecorded, got: $ms_out"
ms_compare_t alpha-1 max beta-1 ""
[ "$(ms_first | awk '{print $1}')" = gap ] || fail "S973 compare, recorded author, unrecorded reviewer: want gap, got: $ms_out"
ms_compare_t beta-1 "" alpha-1 high    # author 45 (highest row), reviewer 50
[ "$(ms_first | awk '{print $1}')" = pass ] || fail "S973 compare, unrecorded author (45), reviewer high (50): want pass, got: $ms_out"
ms_compare_t beta-1 "" alpha-1 low     # author 45 (highest row, never its low row 20), reviewer 30
[ "$(ms_first | awk '{print $1}')" = fail ] || fail "S973 compare, unrecorded author counts 45, not its low row: reviewer 30 must fail, got: $ms_out"
ms_compare_t alpha-1 "" gamma-1 high   # author 60, reviewer 50
[ "$(ms_first | awk '{print $1}')" = fail ] || fail "S973 compare, unrecorded author (60), reviewer 50: want fail, got: $ms_out"

# #953 AC4: separate order from the label. The first row is 30, the max
# label is 60, and the later high row is 70. Reviewer 65 beats both wrong
# thresholds and reviewer 75 beats the real one.
cat >"$SANDBOX/fx/ordered.md" <<'TABLE'
| Provider | Model | Effort | Score | Read | Index |
|---|---|---|---|---|---|
| AlphaCo | Fixture Alpha | low | 30 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Alpha | max | 60 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Alpha | high | 70 | 2026-01-02 | vT1 |
| BetaCo | Fixture Gamma | high | 65 | 2026-01-02 | vT1 |
| BetaCo | Fixture Gamma | max | 75 | 2026-01-02 | vT1 |
TABLE
order_arms() {
  local table="$SANDBOX/fx/ordered.md" failed=0
  ms_lookup_t alpha-1 "" author "$table"
  if [ "$ms_rc" != 0 ] || [ "$(ms_first)" != "ok${t}Fixture Alpha${t}AlphaCo${t}unrecorded${t}70" ]; then
    printf 'S973/#953 numeric maximum — expected unrecorded 70, got: %s\n' "$ms_out"
    failed=1
  fi
  ms_compare_t alpha-1 "" gamma-1 high "$table"
  if [ "$ms_rc" != 0 ] || [ "$(ms_first)" != fail ]; then
    printf 'S973/#953 Review below peak — expected fail at 65 against 70, got: %s\n' "$ms_out"
    failed=1
  fi
  ms_compare_t alpha-1 "" gamma-1 max "$table"
  if [ "$ms_rc" != 0 ] || [ "$(ms_first)" != pass ]; then
    printf 'S973/#953 Review above peak — expected pass at 75 against 70, got: %s\n' "$ms_out"
    failed=1
  fi
  return "$failed"
}
proof="$(order_arms)" || fail "$proof"
if python3 -I - "$TEST_REPO_ROOT/$MS_MODULE_REL" "$SANDBOX" <<'PY'
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()
directory = Path(sys.argv[2])
condition = 'rows == 1 || c[5] + 0 > top + 0'
assert source.count(condition) == 1, 'S973 order mutants need the unique maximum-selection condition'
for name, replacement in [('first-row', 'rows == 1'), ('max-row', 'c[4] == "max"')]:
    (directory / (name + '.sh')).write_text(source.replace(condition, replacement, 1))
PY
then
  for mutant in first-row max-row; do
    if proof="$(MS_MODULE_FILE="$SANDBOX/$mutant.sh" order_arms)"; then
      fail "S973/#953 $mutant mutant survived the real Module assertions"
    else
      case "$mutant" in first-row) wrong=30 ;; max-row) wrong=60 ;; esac
      if grep -Fq "unrecorded${t}$wrong" <<<"$proof" &&
        grep -Fq 'Review below peak — expected fail at 65 against 70, got: pass' <<<"$proof" &&
        ! grep -Fq 'Review above peak' <<<"$proof"; then
        printf 'S973/#953 %s mutant rejected: %s\n' "$mutant" "$(grep -F 'Review below peak' <<<"$proof")"
      else
        fail "S973/#953 $mutant mutant failed for the wrong reason: $proof"
      fi
    fi
  done
else
  fail "S973/#953 order mutants could not be constructed"
fi

test_done
