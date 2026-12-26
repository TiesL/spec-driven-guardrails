#!/usr/bin/env bash
# check-scenario-file-sync.sh — #260: nothing mechanically enforced the 1:1
# correspondence between test/cases/<prefix><n>_*.sh files and their
# ### <PREFIX><n> heading in TEST-SCENARIOS.md — the exact gap that let
# #241/PR#249 and #250/PR#259 each pick a scenario number colliding with an
# unrelated pre-existing heading, caught only by hand during
# pre-merge-review, twice.
#
# Ground truth for which IDs a file covers is its own header comment (the
# line right after the shebang), not the filename: convention is
# "# <ID[, ID|ID-ID]*> — <description>" — e.g. "S19-S23" (a range, hyphen),
# "S52, S53, S59" (a discrete list, comma), "T1, T2, S30" (prefixes may
# mix). The filename itself is a human mnemonic, not authoritative:
# s19_s23_*.sh only names a range's two endpoints, while its header line
# is what actually enumerates every ID the file covers.
#
# Reports, one line per problem, and exits non-zero if any are found:
#   - a file's header names an ID with no matching heading in
#     TEST-SCENARIOS.md
#   - (a) a heading in TEST-SCENARIOS.md with neither a file whose header
#     claims it nor a review-only marker (below)
#   - the same ID claimed by more than one file's header
#   - (e) the same heading (### <ID>) appearing more than once in
#     TEST-SCENARIOS.md; a marker never suppresses it
# and, for the review-only marker:
#   - (b) a marked heading that a file's header still claims
#   - (c) a marker line anywhere but directly under a heading line
#   - (d) a line that starts like a marker but is not one of the two exact
#     forms
#   - (f) a named guard that has no ### heading, (g) a named guard that no
#     file claims, (h) a guard named twice in one marker
#
# The review-only marker (#1022, A134 D1; S1296, S1297). A heading line
# "### <ID>" whose NEXT line is exactly one of
#   **Review-only:** no test case (#<issue>)
#   **Review-only:** no test case; guarded by <ID>[, <ID>]... (#<issue>)
# needs no claiming file: the scenario is kept as a statement and checked in
# review, not by a test case. <issue> is one or more digits; <ID> has the shape
# of a heading ID ([A-Z][0-9]+); the separator is one comma and one space;
# nothing else is tolerated (no range, no lower case, no leading or trailing
# space; one trailing CR is stripped, as check-traceability.sh strips it). The
# guarded form names the scenarios that guard the rule the removed test case
# used to pin; every named ID must be a heading that a file claims, so a guard
# needs a test and deleting that test turns each dependent marker red. A guard
# that is itself marked, or names itself, has no file and is refused by (g).
# The guarded IDs are checked against the tree under test, every run.
#
# When at least one heading is marked, the success line adds the counts:
# "...correspond 1:1; <N> review-only (no case file), <M> name a guard." With no
# marker it is the line it always was.
#
# Usage: ./check-scenario-file-sync.sh [dir]
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

set -uo pipefail

own_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="${1:-$own_dir}"
target="$(cd "$target" 2>/dev/null && pwd)" || {
  echo "check-scenario-file-sync: directory does not exist: ${1:-}" >&2
  exit 1
}

scenarios="$target/TEST-SCENARIOS.md"
cases_dir="$target/test/cases"

# Pending exclusions — same two-tier pattern as check-no-dutch.sh, kept
# empty now that #272 resolved every entry that used to be here. Add a
# line the moment a new pre-existing orphan is found; remove it the
# moment it's resolved.
pending_excluded=''

# Nothing to check for a project that hasn't scaffolded either — same
# not-applicable-here as check-traceability.sh's own gating in `check`.
[ -f "$scenarios" ] || exit 0
[ -d "$cases_dir" ] || exit 0

file_ids="$(mktemp)"
heading_ids="$(mktemp)"
trap 'rm -f "$file_ids" "$heading_ids"' EXIT

# --- Collect every ID a test file's header comment claims, one
# "<ID> <basename>" pair per line. [rst] deliberately, not a wildcard:
# R/S/T is this repo's own fixed, documented prefix set (CONTEXT.md's
# "F/S/R/T ID prefixes" — F is PRD-only). Unlike check-traceability.sh
# (link 1, F13 decision c), which deliberately never hardcodes F/S so an
# adopted project's own prefixes (tennis-admin's R/A/B/P) work unchanged,
# this check is this repo's own internal test-suite convention, not
# something scaffolded for adopted projects — a differently-prefixed
# test/cases file here would be a naming mistake to fix, not a new
# convention to silently support. Found during PR #273's pre-merge-review.
for f in "$cases_dir"/[rst][0-9]*.sh; do
  [ -e "$f" ] || continue
  base="$(basename "$f")"
  header="$(sed -n '2p' "$f")"
  ids_part="${header#\# }"
  ids_part="${ids_part%% — *}"

  old_ifs="$IFS"
  IFS=','
  set -- $ids_part
  IFS="$old_ifs"
  for token in "$@"; do
    token="$(printf '%s' "$token" | tr -d '[:space:]')"
    [ -n "$token" ] || continue
    case "$token" in
      *-*)
        prefix="${token%%[0-9]*}"
        rest="${token#"$prefix"}"
        start="${rest%%-*}"
        endpart="${rest#*-}"
        end="${endpart#[A-Za-z]}"
        case "$start" in
          ''|*[!0-9]*) echo "check-scenario-file-sync: $base's header ($header) has an unparseable range start in \"$token\"" >&2; continue ;;
        esac
        case "$end" in
          ''|*[!0-9]*) echo "check-scenario-file-sync: $base's header ($header) has an unparseable range end in \"$token\"" >&2; continue ;;
        esac
        i="$start"
        while [ "$i" -le "$end" ]; do
          echo "$prefix$i $base" >> "$file_ids"
          i=$((i + 1))
        done
        ;;
      *)
        echo "$token $base" >> "$file_ids"
        ;;
    esac
  done
done

# --- Collect every ### <ID> heading, one "<ID> <line-number>" pair per line.
# hid_at[<line>] also holds the ID of the heading on that line: the one reader,
# looked up by line number to place a review-only marker (it is line N+1 of
# the heading on line N).
hid_at=()
while IFS=: read -r line rest; do
  id="${rest#\#\#\# }"
  echo "$id $line" >> "$heading_ids"
  hid_at[line]="$id"
done < <(grep -noE '^### [A-Z][0-9]+' "$scenarios")

error=0

# The IDs some file's header claims, and the IDs that are headings, each as one
# space-separated string for the membership tests below.
claimed_ids=" $(cut -d' ' -f1 "$file_ids" | tr '\n' ' ')"
known_ids=" $(cut -d' ' -f1 "$heading_ids" | tr '\n' ' ')"

# --- Collect the review-only markers (see the header comment). mark_form[<line>]
# is "p" for a plain marker and "g <ID> <ID>..." for a guarded one. The label
# search is deliberately wider than the exact forms, so a near miss is reported
# and never silently ignored: after optional list or quote marks and emphasis,
# the label in any case (or with "-", " " or "_" between its words), optional
# emphasis and a colon. A line that merely says "review only" in prose does not
# start that way and is not a candidate.
mark_re='^\*\*Review-only:\*\* no test case(; guarded by [A-Z][0-9]+(, [A-Z][0-9]+)*)? \(#[0-9]+\)$'
near_re='^([[:space:]>*+_-]|[0-9]+[.)])*review[-_ ]only[*_]*:'
cr=$'\r'
mark_form=()
while IFS=: read -r line text; do
  text="${text%"$cr"}"
  if ! [[ $text =~ $mark_re ]]; then
    echo "check-scenario-file-sync: TEST-SCENARIOS.md line $line looks like a review-only marker but is not one of the two exact forms: \"**Review-only:** no test case (#<issue>)\" or \"**Review-only:** no test case; guarded by <ID>[, <ID>]... (#<issue>)\"" >&2
    error=1
  elif [ -z "${hid_at[$((line - 1))]:-}" ]; then
    echo "check-scenario-file-sync: TEST-SCENARIOS.md line $line is a review-only marker, but not the line directly under a ### <ID> heading line" >&2
    error=1
  elif [ -n "${BASH_REMATCH[1]}" ]; then
    guards="${BASH_REMATCH[1]#; guarded by }"
    mark_form[line]="g ${guards//, / }"
  else
    mark_form[line]="p"
  fi
done < <(grep -nEi "$near_re" "$scenarios")

# check_guards <ID> <heading line> <guard IDs>: the guards a marker names.
# (f) a guard with no heading, (g) a guard no file claims (a guard must have a
# test; a marked heading has no file, so this also refuses a guard that is
# itself marked and a heading that names itself), (h) a guard named twice.
check_guards() {
  local gid="$1" gline="$2" g seen=' ' twice=' '
  for g in $3; do
    case "$seen" in
      *" $g "*)
        case "$twice" in
          *" $g "*) ;;
          *)
            echo "check-scenario-file-sync: TEST-SCENARIOS.md line $gline (### $gid) names $g twice" >&2
            error=1
            twice="$twice$g "
            ;;
        esac
        continue
        ;;
    esac
    seen="$seen$g "
    case "$known_ids" in
      *" $g "*) ;;
      *)
        echo "check-scenario-file-sync: TEST-SCENARIOS.md line $gline (### $gid) is guarded by $g, but there is no ### $g heading" >&2
        error=1
        continue
        ;;
    esac
    case "$claimed_ids" in
      *" $g "*) ;;
      *)
        echo "check-scenario-file-sync: TEST-SCENARIOS.md line $gline (### $gid) is guarded by $g, but no test/cases file claims $g (a guard must have a test)" >&2
        error=1
        ;;
    esac
  done
}

# A file ID with no matching heading. Process substitution, not a pipe:
# the loop body must run in this shell for `error=1` to survive it.
while read -r id base; do
  [ -n "${id:-}" ] || continue
  if ! grep -qE "^$id " "$heading_ids"; then
    echo "check-scenario-file-sync: $base claims $id, but TEST-SCENARIOS.md has no ### $id heading" >&2
    error=1
  fi
done < "$file_ids"

# Each heading: marked review-only (accepted, and counted), or claimed by a
# file. A marked heading that a file still claims is refused (b): a marked
# scenario cannot keep a stale test.
marked_count=0
guarded_count=0
while read -r id line; do
  [ -n "${id:-}" ] || continue
  form="${mark_form[$((line + 1))]:-}"
  if [ -n "$form" ]; then
    marked_count=$((marked_count + 1))
    case " $claimed_ids " in
      *" $id "*)
        claimants="$(grep -E "^$id " "$file_ids" | cut -d' ' -f2 | tr '\n' ' ')"
        echo "check-scenario-file-sync: TEST-SCENARIOS.md line $line (### $id) carries the review-only marker on line $((line + 1)), but $claimants still claims $id (a marked scenario cannot keep a stale test case)" >&2
        error=1
        ;;
    esac
    if [ "${form%% *}" = g ]; then
      guarded_count=$((guarded_count + 1))
      check_guards "$id" "$line" "${form#g }"
    fi
    continue
  fi
  # A heading with no file claiming it (and no marker).
  case " $pending_excluded " in
    *" $id "*) continue ;;
  esac
  case "$claimed_ids" in
    *" $id "*) ;;
    *)
      echo "check-scenario-file-sync: TEST-SCENARIOS.md line $line (### $id) has no test/cases file whose header claims $id" >&2
      error=1
      ;;
  esac
done < "$heading_ids"

# The same ID claimed by more than one file.
while read -r dup; do
  [ -n "${dup:-}" ] || continue
  claimants="$(grep -E "^$dup " "$file_ids" | cut -d' ' -f2 | tr '\n' ' ')"
  echo "check-scenario-file-sync: $dup is claimed by more than one file: $claimants" >&2
  error=1
done < <(cut -d' ' -f1 "$file_ids" | sort | uniq -d)

# The same heading appearing more than once.
while read -r dup; do
  [ -n "${dup:-}" ] || continue
  lines="$(grep -E "^$dup " "$heading_ids" | cut -d' ' -f2 | tr '\n' ' ')"
  echo "check-scenario-file-sync: ### $dup appears more than once in TEST-SCENARIOS.md, at lines: $lines" >&2
  error=1
done < <(cut -d' ' -f1 "$heading_ids" | sort | uniq -d)

if [ "$error" -eq 0 ]; then
  if [ "$marked_count" -gt 0 ]; then
    echo "check-scenario-file-sync: every test/cases file and TEST-SCENARIOS.md heading correspond 1:1; $marked_count review-only (no case file), $guarded_count name a guard."
  else
    echo "check-scenario-file-sync: every test/cases file and TEST-SCENARIOS.md heading correspond 1:1."
  fi
fi
exit "$error"
