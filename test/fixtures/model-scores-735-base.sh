# test/fixtures/model-scores-735-base.sh — SNAPSHOT of lib/model-scores.sh as of commit 416d35d (#735, the `>=` Review predicate).
# Why a snapshot: S985's M-735 mutant needs that Module's bytes, and the release squash makes 416d35d unreachable, so the case
# reads this tracked copy instead of `git show 416d35d:lib/model-scores.sh` (the S412 precedent, 6a37dc1). Never edit it.
# Everything after the blank line 5 is the byte-exact blob (sha256 ac9f47b4...18dc); S985 checks its SHA-256 before using it.

#!/usr/bin/env bash
# lib/model-scores.sh — the one lookup of the tracked score table (A95, #735).
#
# Source, don't execute. This file owns the table and mapping paths, the table
# parse, the rule for an unrecorded launch effort, and the Review comparison.
# Callers: model-record-gate.sh and compliance-evidence.sh gate 2 (A97). No other
# file parses the table or the mapping.
#
#   ms_lookup <table> <mapping> <runtime-id> <launch-effort-or-empty> <side>
#     <side> is author or candidate. Prints one line:
#       ok TAB <table-model> TAB <provider> TAB <effort-used> TAB <score>
#       gap TAB <code> TAB <detail>
#     <effort-used> is the recorded label, or `unrecorded` when an author
#     without one counts at its model's highest row (D2-ii).
#   ms_compare <table> <mapping> <author-id> <author-effort> <reviewer-id> <reviewer-effort>
#     Prints `pass`, `fail` or `gap`, then one detail line. The author is
#     Implementation (author side), the reviewer is Review (candidate side).
#
# Closed gap codes: table-missing, table-invalid, id-unmapped, id-ambiguous,
# entry-missing, entry-ambiguous, effort-unrecorded. Lookup order: the table,
# the mapping, the model, the effort (A95). Status is 0 for every verdict; a
# usage error is 2.
#
# The paths are parameters, so a test passes fixture files; there is no
# environment override. Callers pass MS_TABLE and MS_MAPPING, which resolve
# next to this file as the caller sourced it; both callers source it by their
# own physical directory.
#
# Exact bytes only: no case folding, no prefix match, no normalising of ids,
# no interpolation and no ordering of effort labels. Read and Index are checked
# for form only; there is no staleness rule.
#
# Bash 3.2-compatible: no declare -A, no mapfile.

MS_TABLE="$(dirname "${BASH_SOURCE[0]}")/../policy/MODEL-SCORES.md"
MS_MAPPING="$(dirname "${BASH_SOURCE[0]}")/../policy/model-ids.tsv"

# The table parse and the row choice, in one awk pass over the table. Reads the
# table-model (empty when the mapping gave none), the label, the side and the
# runtime id from ENVIRON, so no value goes through awk's -v escape processing. Prints exactly
# one line: `invalid TAB <line number>`, `valid` (no table-model given), or the
# lookup result in ms_lookup's form.
_MS_TABLE_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
/^\|/ {
  n = split($0, c, "|")
  last = trim(c[n])
  rule = 1
  for (i = 2; i < n; i++) { c[i] = trim(c[i]); if (c[i] !~ /^[-:]+$/) rule = 0 }
  if (n >= 3 && last == "" && rule) next
  if (n == 8 && last == "" && c[2] == "Provider" && c[3] == "Model" && c[4] == "Effort" && c[5] == "Score" && c[6] == "Read" && c[7] == "Index") next
  if (n != 8 || last != "" || c[2] == "" || c[3] == "" || c[4] == "" || c[7] == "" || c[5] !~ /^[0-9]+$/ || c[6] !~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) {
    bad = NR
    exit
  }
  if (c[3] != model) next
  rows++
  seen[c[4]]++
  if (seen[c[4]] > 1) dup = c[4]
  score[c[4]] = c[5]
  prov[c[4]] = c[2]
  if (rows == 1 || c[5] + 0 > top + 0) { top = c[5]; topprov = c[2] }
}
END {
  if (bad) { print "invalid\t" bad; exit }
  if (model == "") { print "valid"; exit }
  if (rows == 0) { print "gap\tentry-missing\tthe table has no row for " model; exit }
  if (label != "") {
    if (!(label in seen)) print "gap\tentry-missing\tthe table has no row for (" model ", " label ")"
    else if (seen[label] > 1) print "gap\tentry-ambiguous\t(" model ", " label ") is on " seen[label] " rows of the table"
    else print "ok\t" model "\t" prov[label] "\t" label "\t" score[label]
    exit
  }
  if (side != "author") { print "gap\teffort-unrecorded\t" id " has no launch-effort; dispatch the Review again with an explicit effort"; exit }
  if (dup != "") { print "gap\tentry-ambiguous\t(" model ", " dup ") is on " seen[dup] " rows of the table"; exit }
  print "ok\t" model "\t" topprov "\tunrecorded\t" top
}'

# The mapping lines that name the runtime id, as `<table-model> TAB <field count>`.
# Skips the header line, blank lines and `#` lines.
_MS_MAP_AWK='
$0 == "runtime-id\ttable-model" { next }
/^[ \t]*$/ || /^#/ { next }
$1 == ENVIRON["MS_ID"] { print $2 "\t" NF }'

_ms_gap() { printf 'gap\t%s\t%s\n' "$1" "$2"; }

ms_lookup() {
  local table="${1-}" mapping="${2-}" id="${3-}" label="${4-}" side="${5-}"
  local out rc hits model="" mapgap="" count fields
  if [ "$#" -ne 5 ] || { [ "$side" != author ] && [ "$side" != candidate ]; }; then
    echo "ms_lookup: usage: ms_lookup <table> <mapping> <runtime-id> <launch-effort-or-empty> author|candidate" >&2
    return 2
  fi
  [ -r "$table" ] && [ -f "$table" ] || { _ms_gap table-missing "no readable score table at $table"; return 0; }
  # (2) the mapping, read now and reported after the table (lookup order)
  if [ ! -r "$mapping" ] || [ ! -f "$mapping" ]; then
    mapgap="id-unmapped"$'\t'"no readable id mapping at $mapping, so $id is mapped to nothing"
  else
    hits="$(MS_ID="$id" LC_ALL=C awk -F'\t' "$_MS_MAP_AWK" "$mapping")"
    rc=$?
    if [ "$rc" -ne 0 ]; then
      mapgap="id-unmapped"$'\t'"the id mapping $mapping could not be read (awk exit $rc)"
    elif [ -z "$hits" ]; then
      mapgap="id-unmapped"$'\t'"$id is on no line of the id mapping"
    else
      count="$(printf '%s\n' "$hits" | LC_ALL=C grep -ac '')"
      if [ "$count" != 1 ]; then
        mapgap="id-ambiguous"$'\t'"$id is on $count lines of the id mapping"
      else
        model="${hits%$'\t'*}"
        fields="${hits##*$'\t'}"
        if [ "$fields" != 2 ] || [ -z "$model" ]; then
          mapgap="id-unmapped"$'\t'"the mapping line for $id does not have exactly two columns"
          model=""
        fi
      fi
    fi
  fi
  # (1), (3), (4): the table parse, then the model's rows
  out="$(MS_MODEL="$model" MS_LABEL="$label" MS_SIDE="$side" MS_ID="$id" LC_ALL=C awk \
    'BEGIN { model = ENVIRON["MS_MODEL"]; label = ENVIRON["MS_LABEL"]; side = ENVIRON["MS_SIDE"]; id = ENVIRON["MS_ID"] }'"$_MS_TABLE_AWK" "$table")"
  rc=$?
  if [ "$rc" -ne 0 ] || [ -z "$out" ]; then
    _ms_gap table-missing "the score table $table could not be read (awk exit $rc)"
    return 0
  fi
  case "$out" in
    invalid$'\t'*) _ms_gap table-invalid "line ${out#*$'\t'} of the score table is not the header, a separator or a six-cell row"; return 0 ;;
  esac
  if [ -n "$mapgap" ]; then
    printf 'gap\t%s\n' "$mapgap"
    return 0
  fi
  case "$out" in
    ok$'\t'* | gap$'\t'*) printf '%s\n' "$out" ;;
    *) _ms_gap table-missing "the score table $table gave no lookup result" ;;
  esac
  return 0
}

# _ms_gap_detail <Implementation|Review> <id> <lookup line>: the detail of a gap.
_ms_gap_detail() {
  local code="${3#gap$'\t'}" action='refer to the maintainer'
  code="${code%%$'\t'*}"
  [ "$code" != effort-unrecorded ] || action='dispatch the Review again with an explicit effort'
  printf '%s %s: %s; %s\n' "$1" "$2" "$code" "$action"
}

# _ms_row <id> <lookup line>: `<id> (<table-model>, <effort-used>, <score>)`.
_ms_row() {
  local rest="${2#ok$'\t'}" model used score
  model="${rest%%$'\t'*}"; rest="${rest#*$'\t'}"
  rest="${rest#*$'\t'}"   # the provider is not part of the detail
  used="${rest%%$'\t'*}"; score="${rest#*$'\t'}"
  printf '%s (%s, %s, %s)' "$1" "$model" "$used" "$score"
}

# The #735 predicate: the Review's score at least Implementation's (A95, A96:
# #699 makes it strictly higher and a different table model, here only).
ms_compare() {
  local table="${1-}" mapping="${2-}" aid="${3-}" aeff="${4-}" rid="${5-}" reff="${6-}"
  local a r as rs pair
  if [ "$#" -ne 6 ]; then
    echo "ms_compare: usage: ms_compare <table> <mapping> <author-id> <author-effort> <reviewer-id> <reviewer-effort>" >&2
    return 2
  fi
  a="$(ms_lookup "$table" "$mapping" "$aid" "$aeff" author)" || a=""
  r="$(ms_lookup "$table" "$mapping" "$rid" "$reff" candidate)" || r=""
  case "$a" in ok$'\t'*) : ;; *)
    printf 'gap\n'
    _ms_gap_detail Implementation "$aid" "${a:-gap$'\t'table-missing}"
    return 0 ;;
  esac
  case "$r" in ok$'\t'*) : ;; *)
    printf 'gap\n'
    _ms_gap_detail Review "$rid" "${r:-gap$'\t'table-missing}"
    return 0 ;;
  esac
  as="${a##*$'\t'}"; rs="${r##*$'\t'}"
  pair="Review $(_ms_row "$rid" "$r") against Implementation $(_ms_row "$aid" "$a")"
  if [ "$rs" -ge "$as" ]; then
    printf 'pass\n%s: score at least\n' "$pair"
  else
    printf 'fail\n%s: score below\n' "$pair"
  fi
  return 0
}
