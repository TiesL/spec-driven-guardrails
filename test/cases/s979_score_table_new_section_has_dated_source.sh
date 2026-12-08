#!/usr/bin/env bash
# S979 — every row of the live score table is well formed, and every row that carries the D1 Read date and index version equals a row of the maintainer's answer cell for cell; a refreshed row leaves that comparison.
# Covers: F87
#
# Issue #735 AC1 (A95, The table file and Table parsing; A97 addendum 3, D7: "The live table's own tests"). Seam: the real policy/MODEL-SCORES.md as text, and
# test/fixtures/maintainer-scores-735.md, QA's verbatim copy of the rows of the maintainer's D1 comment (#735 issue comment 7456739601; four cells per row, in
# D1's order). The table and the copy are two transcriptions of one source, compared here; neither is derived from the other, and no value is written in this file.
# The rule is provenance, so it survives a score refresh:
#   (a) every data row has six cells: a non-empty Provider and Model, an Effort that is one of the six table labels, a Score of digits, a Read date `YYYY-MM-DD`
#       and a non-empty Index;
#   (b) every row whose Read is 2026-12-06 and whose Index is v5.0.2 (the day and the index version of D1) equals, cell for cell, a row of the maintainer's copy
#       with those two cells appended. A value changed without a new Read date fails; a refreshed row carries a new Read date and is not compared.
# Not asserted, on purpose: that any row carries the D1 date (a full refresh moves them all), that all 60 rows are present (a refresh may remove a model; completeness against the comment is a one-time check in #735's Test
# and Review), and any value of the dated file policy/MODEL-SCORES-2026-11-11.md (S715 pins that file as a frozen snapshot).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

table="$TEST_REPO_ROOT/$MS_TABLE_REL"
answer="$TEST_REPO_ROOT/test/fixtures/maintainer-scores-735.md"
[ -r "$table" ] || { fail "S979 — the score table $MS_TABLE_REL does not exist"; test_done; }
[ -r "$answer" ] || { fail "S979 — the maintainer's answer test/fixtures/maintainer-scores-735.md does not exist"; test_done; }
sandbox_create
trap sandbox_destroy EXIT

# The maintainer's rows, normalised: one line per row, the four cells trimmed and joined by a tab, then the D1 Read and Index.
norm_answer() {
  awk -F'|' '
    /^\|/ {
      if ($0 ~ /^\|[-|: ]+\|[ ]*$/) next
      n = split($0, c, "|")
      for (i = 2; i < n; i++) gsub(/^[ \t]+|[ \t]+$/, "", c[i])
      if (n == 6 && c[2] == "Provider" && c[3] == "Model" && c[4] == "Effort" && c[5] == "Score") next
      if (n != 6) { print "BAD\t" $0; next }
      print c[2] "\t" c[3] "\t" c[4] "\t" c[5] "\t2026-12-06\tv5.0.2"
    }' "$1"
}
# The table's rows, normalised the same way (six cells); a pipe line that is not the header, a separator or a six-cell row is BAD.
norm_table() {
  awk -F'|' '
    /^\|/ {
      if ($0 ~ /^\|[-|: ]+\|[ ]*$/) next
      n = split($0, c, "|")
      for (i = 2; i < n; i++) gsub(/^[ \t]+|[ \t]+$/, "", c[i])
      if (n == 8 && c[2] == "Provider" && c[3] == "Model" && c[4] == "Effort" && c[5] == "Score" && c[6] == "Read" && c[7] == "Index") next
      if (n != 8) { print "BAD\t" $0; next }
      print c[2] "\t" c[3] "\t" c[4] "\t" c[5] "\t" c[6] "\t" c[7]
    }' "$1"
}
norm_answer "$answer" | sort >"$SANDBOX/want"
norm_table "$table" >"$SANDBOX/have"
! grep -q '^BAD' "$SANDBOX/want" || fail "S979 — the maintainer's copy has a pipe line that is not a four-cell row: $(grep '^BAD' "$SANDBOX/want" | head -2)"
[ -s "$SANDBOX/want" ] || fail "S979 — the maintainer's copy has no row"

# (a) every data row is well formed
! grep -q '^BAD' "$SANDBOX/have" || fail "S979 (a) — the table has a pipe line that is not the header, a separator or a six-cell row: $(grep '^BAD' "$SANDBOX/have" | head -2)"
[ -s "$SANDBOX/have" ] || fail "S979 (a) — the table has no data row"
while IFS="$(printf '\t')" read -r prov model eff score read idx; do
  [ "$prov" != BAD ] || continue
  [ -n "$prov" ] && [ -n "$model" ] || fail "S979 (a) — a row has an empty Provider or Model: $prov / $model / $eff"
  case "$eff" in max | xhigh | high | medium | low | non-reasoning) : ;; *) fail "S979 (a) — '$model' has an effort that is not a table label: '$eff'" ;; esac
  case "$score" in '' | *[!0-9]*) fail "S979 (a) — '$model' $eff has a Score that is not digits: '$score'" ;; esac
  case "$read" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) : ;; *) fail "S979 (a) — '$model' $eff has a Read that is not YYYY-MM-DD: '$read'" ;; esac
  [ -n "$idx" ] || fail "S979 (a) — '$model' $eff has an empty Index"
done <"$SANDBOX/have"

# (b) a row carrying D1's Read and Index is the maintainer's row, cell for cell
tab="$(printf '\t')"
grep -F "${tab}2026-12-06${tab}v5.0.2" "$SANDBOX/have" | sort >"$SANDBOX/d1rows"
extra="$(comm -13 "$SANDBOX/want" "$SANDBOX/d1rows" | head -3)"
[ -z "$extra" ] || fail "S979 (b) — a row dated 2026-12-06 / v5.0.2 is not a row of the maintainer's answer (a value was changed or invented without a new Read date): $(printf '%s' "$extra" | tr '\t' '|')"

test_done
