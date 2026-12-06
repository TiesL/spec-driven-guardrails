#!/usr/bin/env bash
# S978 — the real score table and the real id mapping parse cleanly, every mapped table model has rows, and the Module returns the table's own scores for them.
# Covers: F87
#
# Issue #735 AC1, AC2 (A95: "One recommended scenario parses the real table and mapping"; no `table-invalid`, and every mapped table-model has a row, so a maintainer
# typo fails CI instead of referring late). Seam: the maintainer's REAL files, read by an independent awk parse and by the Module. This is the only case that reads
# them: every behaviour test uses fixtures. No score is written or pinned here: the expected score of each row is read from the table itself.
# The mapping's path (D5) and the table's path (D7) are the two constants in test/fixtures/model-score-helpers.sh. The table has six cells per row (D7). The mapping rows wait
# for the maintainer's confirmation (D10), so a header-only mapping passes; a refresh that drops a still-mapped model fails (the mapping and the table disagree).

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

# --- the table, by an independent parse: every pipe line is the header, a separator or a six-cell row (D7)
rows="$SANDBOX/rows.tsv"
awk -F'|' '
  /^\|/ {
    if ($0 ~ /^\|[-|: ]+\|[ ]*$/) next
    n = split($0, c, "|")
    for (i = 2; i < n; i++) { gsub(/^[ \t]+|[ \t]+$/, "", c[i]) }
    if (n == 8 && c[2] == "Provider" && c[3] == "Model" && c[4] == "Effort" && c[5] == "Score" && c[6] == "Read" && c[7] == "Index") next
    if (n != 8 || c[2] == "" || c[3] == "" || c[4] == "" || c[5] !~ /^[0-9]+$/ || c[6] !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ || c[7] == "") { print "BAD\t" $0; next }
    print c[3] "\t" c[4] "\t" c[5]
  }' "$table" >"$rows"
! grep -q '^BAD' "$rows" || fail "S978 — the table has a pipe line that is not the header, a separator or a six-cell row with a digit score, a YYYY-MM-DD Read and an Index: $(grep '^BAD' "$rows" | head -3)"
[ -s "$rows" ] || fail "S978 — the table has no data row"
dupkeys="$(cut -f1,2 "$rows" | sort | uniq -d | head -3)"
[ -z "$dupkeys" ] || fail "S978 — a (model, effort) key appears twice (it would be entry-ambiguous): $dupkeys"

# --- the Module parses the real table: an id on no mapping line is id-unmapped only after the table parsed (Lookup order), never table-invalid
ms_run ms_lookup "$table" "$map" "no-such-runtime-id-735" high candidate
case "$(printf '%s' "$ms_out" | head -n 1)" in
  "gap${t}id-unmapped${t}"*) : ;;
  *) fail "S978 — the Module must parse the real table and the mapping and then report id-unmapped for an id on no line; got (rc=$ms_rc): $ms_out" ;;
esac

# --- the mapping, by an independent parse: the header line `runtime-id TAB table-model`, then rows of exactly those two columns (D5)
# The rows themselves are the maintainer's to name or confirm (D10, open); a header with no row is valid, so no row count is asserted.
[ "$(head -n 1 "$map")" = "runtime-id${t}table-model" ] || fail "S978 — the mapping's first line must be 'runtime-id<TAB>table-model', got: $(head -n 1 "$map")"
ids="$SANDBOX/ids.tsv"
awk -F'\t' 'NR == 1 { next } /^[ \t]*$/ { next } /^#/ { next } { print $1 "\t" $2 "\t" NF }' "$map" >"$ids"
awk -F'\t' '$1 == "" || $2 == "" || $3 != 2 { bad = 1; print "empty cell or not two columns (a default-effort column is not allowed): " $0 } END { exit bad }' "$ids" >"$SANDBOX/badmap" \
  || fail "S978 — a mapping row is malformed: $(head -2 "$SANDBOX/badmap")"
dupids="$(cut -f1 "$ids" | sort | uniq -d | head -3)"
[ -z "$dupids" ] || fail "S978 — a runtime id is on two mapping lines (it would be id-ambiguous): $dupids"
! grep -q "^caveman-auto${t}" "$ids" || fail "S978 — no mapping row may name caveman-auto (A95: its model changes per turn)"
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

test_done
