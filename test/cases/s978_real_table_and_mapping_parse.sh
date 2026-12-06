#!/usr/bin/env bash
# S978 — the real score table and the real id mapping parse cleanly, every mapped table model has rows, and the Module returns the table's own scores for them.
# Covers: F87
#
# Issue #735 AC1, AC2 (A95: "One recommended scenario parses the real table and mapping"; no `table-invalid`, and every mapped table-model has a row, so a maintainer
# typo fails CI instead of referring late). Seam: the maintainer's REAL files, read by an independent awk parse and by the Module. This is the only case that reads
# them: every behaviour test uses fixtures. No score is written or pinned here: the expected score of each row is read from the table itself.
# D5 (the mapping's path) and D7 (the table's path) are the two constants in test/fixtures/model-score-helpers.sh; nothing else here depends on a decision.

set -uo pipefail
# shellcheck disable=SC2154 # ms_out and ms_rc are set by test/fixtures/model-score-helpers.sh
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

table="$TEST_REPO_ROOT/$MS_TABLE_REL"
map="$TEST_REPO_ROOT/$MS_MAP_REL"
t=$'\t'
[ -r "$table" ] || { fail "S978 — the score table $MS_TABLE_REL does not exist"; test_done; }
[ -r "$map" ] || { fail "S978 — the id mapping $MS_MAP_REL does not exist (A95, D5)"; test_done; }
[ -r "$TEST_REPO_ROOT/$MS_MODULE_REL" ] || { fail "S978 — $MS_MODULE_REL does not exist"; test_done; }
sandbox_create
trap sandbox_destroy EXIT

# --- the table, by an independent parse: every pipe line is a header, a separator or a four-cell row with a digit score
rows="$SANDBOX/rows.tsv"
awk -F'|' '
  /^\|/ {
    if ($0 ~ /^\|[-|: ]+\|[ ]*$/) next
    n = split($0, c, "|")
    for (i = 2; i < n; i++) { gsub(/^[ \t]+|[ \t]+$/, "", c[i]) }
    if (n == 6 && c[2] == "Provider" && c[3] == "Model" && c[4] == "Effort" && c[5] == "Score") next
    if (n != 6 || c[5] !~ /^[0-9]+$/ || c[3] == "" || c[4] == "") { print "BAD\t" $0; next }
    print c[3] "\t" c[4] "\t" c[5]
  }' "$table" >"$rows"
! grep -q '^BAD' "$rows" || fail "S978 — the table has a pipe line that is not a header, a separator or a four-cell row with a digit score: $(grep '^BAD' "$rows" | head -3)"
[ -s "$rows" ] || fail "S978 — the table has no data row"
dupkeys="$(cut -f1,2 "$rows" | sort | uniq -d | head -3)"
[ -z "$dupkeys" ] || fail "S978 — a (model, effort) key appears twice (it would be entry-ambiguous): $dupkeys"

# --- the mapping, by an independent parse: a header, then `runtime-id TAB table-model` (a third column is allowed to exist)
ids="$SANDBOX/ids.tsv"
awk -F'\t' 'NR == 1 { next } /^[ \t]*$/ { next } /^#/ { next } { print $1 "\t" $2 "\t" NF }' "$map" >"$ids"
[ -s "$ids" ] || fail "S978 — the mapping has no row"
awk -F'\t' '$1 == "" || $2 == "" || $3 < 2 { bad = 1; print "empty cell or missing column: " $0 } END { exit bad }' "$ids" >"$SANDBOX/badmap" \
  || fail "S978 — a mapping row is malformed: $(head -2 "$SANDBOX/badmap")"
dupids="$(cut -f1 "$ids" | sort | uniq -d | head -3)"
[ -z "$dupids" ] || fail "S978 — a runtime id is on two mapping lines (it would be id-ambiguous): $dupids"
while IFS="$t" read -r id model _; do
  [ -n "$id" ] || continue
  grep -q "^${model}${t}" "$rows" 2>/dev/null || fail "S978 — runtime id '$id' maps to '$model', which has no row in the table (entry-missing late)"
done <"$ids"

# --- the Module agrees with the table, for every mapped id and every row of its model
checked=0
while IFS="$t" read -r id model _; do
  [ -n "$id" ] || continue
  while IFS="$t" read -r m effort score; do
    [ "$m" = "$model" ] || continue
    ms_run ms_lookup "$table" "$map" "$id" "$effort" candidate
    first="$(printf '%s' "$ms_out" | head -n 1)"
    case "$first" in
      "ok${t}${model}${t}"*"${t}${effort}${t}${score}") checked=$((checked + 1)) ;;
      *) fail "S978 — ms_lookup '$id' '$effort': want ok with $model, $effort, $score; got (rc=$ms_rc): $first" ;;
    esac
  done <"$rows"
done <"$ids"
[ "$checked" -gt 0 ] || fail "S978 — no mapped row was looked up"

test_done
