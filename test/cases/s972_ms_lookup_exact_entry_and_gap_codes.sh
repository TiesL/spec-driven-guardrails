#!/usr/bin/env bash
# S972 — `ms_lookup` finds the exact (model, effort) entry through the explicit mapping, and every failure to find one is a closed gap code, never a guess.
# Covers: F87
#
# Issue #735 AC1, AC2 (A95: Lookup Module, Table parsing (D7: six cells), Mapping). Seam: the
# sourced Module lib/model-scores.sh, called with FIXTURE table and mapping
# paths (the paths are parameters; there is no environment override). The
# indentation regression exercises both explicit and unrecorded launch effort.
# The mapping's path and columns (D5) and the table's path (D7) are not named
# here: the fixture helper owns them. A data row has exactly six cells
# `| Provider | Model | Effort | Score | Read | Index |`: Score digits only, Read
# `YYYY-MM-DD` (form only, no calendar check), the other four not empty.
# Output under test: `ok TAB <table-model> TAB <provider> TAB <effort-used> TAB
# <score>`, or `gap TAB <code> TAB <detail>`.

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
  fail "S972 — $MS_MODULE_REL does not exist (A95: the one lookup Module)"
  test_done
fi

ok_line() { # <label> <id> <effort> <side> <table-model> <provider> <effort-used> <score>
  ms_lookup_t "$2" "$3" "$4"
  [ "$(ms_first)" = "ok${t}$5${t}$6${t}$7${t}$8" ] \
    || fail "S972 $1 — ms_lookup $2 '$3' $4: want 'ok<TAB>$5<TAB>$6<TAB>$7<TAB>$8', got (rc=$ms_rc): $ms_out"
}
gap_line() { # <label> <code> <id> <effort> <side> [<table> <mapping>]
  ms_lookup_t "$3" "$4" "$5" "${6:-}" "${7:-}"
  local first
  first="$(ms_first)"
  case "$first" in
    "gap${t}$2${t}"?*) : ;;
    *) fail "S972 $1 — ms_lookup $3 '$4' $5: want 'gap<TAB>$2<TAB><detail>', got (rc=$ms_rc): $ms_out" ;;
  esac
}

# --- the exact entry: the score comes only from that row --------------------
for side in author candidate; do
  ok_line "exact row ($side)" alpha-1 high "$side" "Fixture Alpha" AlphaCo high 50
  ok_line "another effort of the same model ($side)" alpha-1 low "$side" "Fixture Alpha" AlphaCo low 30
  ok_line "another model, other provider ($side)" gamma-1 high "$side" "Fixture Gamma" BetaCo high 50
done
# a mapping row is an identity claim: an alias is the same model, so the same row
ok_line "alias row maps to the same table model" alpha-short max candidate "Fixture Alpha" AlphaCo max 60
# the table's own layout: header, separator, headings, Source line and prose are never rows
ok_line "last row of a later section" solo-1 high candidate "Fixture Solo" BetaCo high 35

# --- whitespace around a cell is trimmed, nothing else is --------------------
mkdir -p "$SANDBOX/ws"
{
  printf 'Intro line with | a pipe in the middle, which does not start with one.\n\n'
  printf '| Provider | Model | Effort | Score | Read | Index |\n|---|---|---|---|---|---|\n'
  printf '|   AlphaCo   |  Fixture Alpha  |   high |   50   |  2026-01-02  |  vT1  |\n'
} >"$SANDBOX/ws/table.md"
ms_fixture_mapping >"$SANDBOX/ws/ids.tsv"
ms_lookup_t alpha-1 high candidate "$SANDBOX/ws/table.md" "$SANDBOX/ws/ids.tsv"
[ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}high${t}50" ] \
  || fail "S972 trimmed cells / prose line — want the high row, got (rc=$ms_rc): $ms_out"

# #953 AC17: only the highest row is indented in each mutant. A lower
# successful fallback or an entry-missing result would conceal invalid data.
cat >"$SANDBOX/ws/column-one.md" <<'TABLE'
| Provider | Model | Effort | Score | Read | Index |
|---|---|---|---|---|---|
  Prose can contain | a pipe.
| AlphaCo | Fixture Alpha | low | 30 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Alpha | high | 50 | 2026-01-02 | vT1 |
TABLE
for effort in '' high; do
  ms_lookup_t alpha-1 "$effort" author "$SANDBOX/ws/column-one.md" "$SANDBOX/ws/ids.tsv"
  [ "$ms_rc" = 0 ] && [ "$(ms_first)" = "ok${t}Fixture Alpha${t}AlphaCo${t}${effort:-unrecorded}${t}50" ] \
    || fail "S972/#953 clean table (${effort:-unrecorded}) — expected 50, got: $ms_out"
done
for indent in ' ' $'\t'; do
  { head -n 4 "$SANDBOX/ws/column-one.md"; printf '%s' "$indent"; tail -n 1 "$SANDBOX/ws/column-one.md"; } \
    >"$SANDBOX/ws/indented.md"
  for arm in 'alpha-1:' 'alpha-1:high' 'unmapped:high'; do
    ms_lookup_t "${arm%:*}" "${arm#*:}" author "$SANDBOX/ws/indented.md" "$SANDBOX/ws/ids.tsv"
    case "$(ms_first)" in
      "gap${t}table-invalid${t}line 5 "*) [ "$ms_rc" = 0 ] || fail "S972/#953 indented row ($arm) — advisory gap must exit 0" ;;
      *) fail "S972/#953 indented row ($arm) — expected table-invalid at line 5, got: $ms_out" ;;
    esac
  done
done

# --- Read and Index are checked for form, never compared (no calendar check, no staleness)
mkdir -p "$SANDBOX/form"
{
  ms_fixture_table
  printf '| BetaCo | Fixture Form | high | 41 | 2026-99-99 | v5.0.2 |\n'
  printf '| BetaCo | Fixture Old | high | 42 | 1999-01-01 | any text at all |\n'
} >"$SANDBOX/form/table.md"
printf 'form-1\tFixture Form\nold-1\tFixture Old\n' >"$SANDBOX/form/ids.tsv"
ms_lookup_t form-1 high candidate "$SANDBOX/form/table.md" "$SANDBOX/form/ids.tsv"
[ "$(ms_first)" = "ok${t}Fixture Form${t}BetaCo${t}high${t}41" ] || fail "S972 Read '2026-99-99' is a valid form (no calendar check), got (rc=$ms_rc): $ms_out"
ms_lookup_t old-1 high candidate "$SANDBOX/form/table.md" "$SANDBOX/form/ids.tsv"
[ "$(ms_first)" = "ok${t}Fixture Old${t}BetaCo${t}high${t}42" ] || fail "S972 an old Read date is no staleness rule, got (rc=$ms_rc): $ms_out"

# --- id-unmapped: exact bytes only; no case folding, no prefix, no normalising
for id in nope-1 ALPHA-1 Alpha-1 alpha alpha-1x claude-alpha-1 "alpha-1 " " alpha-1" "Fixture Alpha"; do
  gap_line "unmapped id '$id'" id-unmapped "$id" high candidate
done
# a score is never read from a name: digits in an id change nothing
gap_line "an id that merely contains a score" id-unmapped "alpha-50" high candidate

# --- id-ambiguous: one id on two lines, even when both lines name one model --
gap_line "one id on two mapping lines" id-ambiguous amb-1 high candidate
printf 'alpha-1\tFixture Alpha\n' >>"$SANDBOX/fx/ids.tsv"
gap_line "one id twice, same table model both times" id-ambiguous alpha-1 high candidate
ms_fixture_mapping >"$SANDBOX/fx/ids.tsv"

# --- entry-missing: mapped, but no (model, effort) row; no interpolation ------
gap_line "mapped model with no row at all" entry-missing ghost-1 high candidate
gap_line "an effort the model has no row for (no interpolation)" entry-missing alpha-1 medium candidate
gap_line "an effort the model has no row for (single-row model)" entry-missing solo-1 low candidate
gap_line "an effort label that is not a table label" entry-missing alpha-1 HIGH candidate
gap_line "a neighbouring model's row is never borrowed" entry-missing beta-1 xhigh candidate
# the table-model must match the table's Model cell byte for byte (no case folding)
awk -F'\t' 'BEGIN{OFS="\t"} $1=="alpha-1"{$2="fixture alpha"} {print}' "$SANDBOX/fx/ids.tsv" >"$SANDBOX/ws/ids-case.tsv"
gap_line "table-model differing in case only" entry-missing alpha-1 high candidate "$SANDBOX/fx/table.md" "$SANDBOX/ws/ids-case.tsv"

# --- entry-ambiguous: a duplicate key, even with equal scores -----------------
gap_line "duplicate (model, effort) row with equal scores" entry-ambiguous dup-1 high candidate
gap_line "duplicate row, author side" entry-ambiguous dup-1 high author

# --- table-missing, table-invalid: the whole table fails closed ---------------
gap_line "no table file" table-missing alpha-1 high candidate "$SANDBOX/does-not-exist.md" "$SANDBOX/fx/ids.tsv"
bad_table() { # <label> <row text>
  { ms_fixture_table; printf '%s\n' "$2"; } >"$SANDBOX/ws/bad.md"
  # the invalid row is in the table, the looked-up row is a valid one: the whole table fails
  gap_line "table-invalid: $1" table-invalid alpha-1 high candidate "$SANDBOX/ws/bad.md" "$SANDBOX/fx/ids.tsv"
}
bad_table "three cells" '| BetaCo | Fixture Zed | 40 |'
bad_table "four cells (the form of the dated file)" '| BetaCo | Fixture Zed | high | 40 |'
bad_table "five cells (no Index)" '| BetaCo | Fixture Zed | high | 40 | 2026-01-02 |'
bad_table "seven cells" '| BetaCo | Fixture Zed | high | 40 | 2026-01-02 | vT1 | extra |'
bad_table "a score that is not digits" '| BetaCo | Fixture Zed | high | forty | 2026-01-02 | vT1 |'
bad_table "a decimal score" '| BetaCo | Fixture Zed | high | 40.5 | 2026-01-02 | vT1 |'
bad_table "an empty score" '| BetaCo | Fixture Zed | high |  | 2026-01-02 | vT1 |'
bad_table "a negative score" '| BetaCo | Fixture Zed | high | -4 | 2026-01-02 | vT1 |'
bad_table "a missing Read (empty cell)" '| BetaCo | Fixture Zed | high | 40 |  | vT1 |'
bad_table "a malformed Read: one-digit month" '| BetaCo | Fixture Zed | high | 40 | 2026-1-02 | vT1 |'
bad_table "a malformed Read: day-first" '| BetaCo | Fixture Zed | high | 40 | 06-12-2026 | vT1 |'
bad_table "a malformed Read: slashes" '| BetaCo | Fixture Zed | high | 40 | 2026/12/06 | vT1 |'
bad_table "a malformed Read: a time after the date" '| BetaCo | Fixture Zed | high | 40 | 2026-12-06T10:00 | vT1 |'
bad_table "a malformed Read: words" '| BetaCo | Fixture Zed | high | 40 | yesterday | vT1 |'
bad_table "an empty Index" '| BetaCo | Fixture Zed | high | 40 | 2026-01-02 |  |'
bad_table "an empty Provider" '|  | Fixture Zed | high | 40 | 2026-01-02 | vT1 |'
bad_table "an empty Model" '| BetaCo |  | high | 40 | 2026-01-02 | vT1 |'
bad_table "an empty Effort" '| BetaCo | Fixture Zed |  | 40 | 2026-01-02 | vT1 |'
bad_table "a line that starts with a pipe and is no row" '|not a row'
printf '' >"$SANDBOX/ws/empty.md"
ms_lookup_t alpha-1 high candidate "$SANDBOX/ws/empty.md" "$SANDBOX/fx/ids.tsv"
case "$(ms_first)" in
  gap"$t"*) : ;;
  *) fail "S972 empty table file — never an ok; got (rc=$ms_rc): $ms_out" ;;
esac

# --- a missing mapping is never an ok either (the code is not pinned) ---------
ms_lookup_t alpha-1 high candidate "$SANDBOX/fx/table.md" "$SANDBOX/does-not-exist.tsv"
case "$(ms_first)" in
  gap"$t"*) : ;;
  *) fail "S972 no mapping file — never an ok; got (rc=$ms_rc): $ms_out" ;;
esac

# --- the code set is closed -----------------------------------------------------
# The line is split in the shell, not matched with a regexp: `\t` in `grep -E` is a
# tab for BSD grep and a plain `t` for GNU grep, so a pattern would pass on one
# platform and reject correct output on the other. `$t` is a real tab byte.
closed_codes=" table-missing table-invalid id-unmapped id-ambiguous entry-missing entry-ambiguous effort-unrecorded "
for case_args in "nope-1 high" "amb-1 high" "ghost-1 high" "dup-1 high" "alpha-1 medium"; do
  # shellcheck disable=SC2086
  set -- $case_args
  ms_lookup_t "$1" "$2" candidate
  first="$(ms_first)"
  code=''
  case "$first" in
    gap"$t"*"$t"*) rest="${first#gap"$t"}"; code="${rest%%"$t"*}" ;;
  esac
  case "$code" in
    ''|*" "*) fail "S972 closed code set — $case_args: not gap<TAB>code<TAB>...: got $ms_out" ;;
    *) case "$closed_codes" in
         *" $code "*) : ;;
         *) fail "S972 closed code set — $case_args: code '$code' is not one of the seven: got $ms_out" ;;
       esac ;;
  esac
done

test_done
