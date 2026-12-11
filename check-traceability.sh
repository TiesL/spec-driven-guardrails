#!/usr/bin/env bash
# Link 1 of the traceability chain: every functionality has a scenario,
# and every coverage reference resolves.
#
# Called from the project's own `check`:
#
#   ./check-traceability.sh .
#   ./check-traceability.sh --allow-pending .   # commit time only
#
# Deliberately offline and without `gh`: this is the only link that needs
# no network, and a check that needs network doesn't belong in a local
# `check`. The scenario -> issue -> PR links live in `pre-merge-review` and
# in CI.
#
# No `eval`. This script reads text that isn't fully under its own control;
# an ID that accidentally is a command must never execute anything.
# --allow-pending (first argument; only check-commit's path passes it) accepts
# valid PRD markers only outside CI. No environment variable enables it.
#
# Refresh: this file is scaffolded once and never updated on pull. Diff it against templates/check-traceability.sh in the spec-driven-guardrails checkout (that shows your local edits),
# then cp that file over it and chmod +x it; the copy discards local edits.

set -uo pipefail

allow_pending=0
if [ "${1:-}" = "--allow-pending" ]; then
  [ -z "${CI:-}" ] && allow_pending=1
  shift
fi
for arg in "$@"; do
  case "$arg" in
    -*)
      echo "traceability: unknown option $arg" >&2
      exit 2
      ;;
  esac
done

project="${1:-.}"
prd="$project/PRD.md"
scenarios="$project/TEST-SCENARIOS.md"

errors=0
report() { echo "traceability: $1" >&2; errors=$((errors + 1)); }
warn() { echo "traceability: warning — $1" >&2; }

# Missing input is an error, not a warning: a check that prints "ok" for a
# path it could not read promises something it did not verify.
if [ ! -d "$project" ]; then
  echo "traceability: $project is not a directory" >&2
  exit 1
fi
for file in "$prd" "$scenarios"; do
  if [ ! -f "$file" ]; then
    report "${file#"$project"/} is missing in $project"
  fi
done
[ "$errors" -eq 0 ] || exit 1

# The one reader of a spec file. It runs once per file and prints one
# tab-separated row per finding, in file order: kind, line number, free text.
#
#   id <line> <ID>                    an ID heading outside a code fence
#   pending <line> <ID> <issue>       a valid pending marker under an ID heading
#   bad-marker <line>                 any other Covered by marker
#   token <line> <ID>                 a valid piece of a Covers: field
#   bad-piece <line> <text>           a piece that is not an ID or a placeholder
#   empty-piece <line> <field text>   a trailing or doubled comma
#   empty-field <line> <line text>    a Covers: line with nothing after the label
#   near-miss <line> <line text>      looks like a Covers: field but is not one
#   unclosed-fence <line>             a code fence opened here is never closed
#
# Only headings define IDs. An ID in running text is not a definition, and a
# spelling like "F13a" in a sentence would otherwise bring a non-existent
# item into being. The prefix isn't fixed: `F`/`S` is customary, but
# `R`/`A`/`B`/`P` and `OP` occur in existing projects, and a hardcoded list
# would make this script unusable there on day one.
#
# A line inside a fenced code block counts for nothing: no heading, no Covers:
# or Covered by: line, no near miss. A Covers: field counts only at the start
# of a line, which prevents false positives by construction: a sentence that
# happens to contain "S1" is not a reference.
# A piece that is one whole <...> placeholder is skipped: a freshly
# scaffolded project carries `**Covers:** <F1>` from the template, and a
# check that fails on that immediately would be disabled by tomorrow. Every
# other broken piece is reported, so a typo like `F-2`, a list with spaces
# instead of commas, or a field that runs across two lines never vanishes.
scan() {
  LC_ALL=C awk '
    function trim(s) {
      sub(/^[[:space:]]+/, "", s)
      sub(/[[:space:]]+$/, "", s)
      return s
    }
    function runlen(s, c,   n) {
      n = 0
      while (substr(s, n + 1, 1) == c) n++
      return n
    }
    function whole_placeholder(p,   i, n, d, ch) {
      n = length(p)
      if (substr(p, 1, 1) != "<" || substr(p, n, 1) != ">") return 0
      d = 0
      for (i = 1; i <= n; i++) {
        ch = substr(p, i, 1)
        if (ch == "<") d++
        else if (ch == ">" && d > 0) d--
        if (d == 0 && i < n) return 0
      }
      return d == 0
    }
    function field(txt, ln,   i, n, ch, d, cur, empty) {
      txt = trim(txt)
      n = length(txt); d = 0; cur = ""; empty = 0
      for (i = 1; i <= n + 1; i++) {
        ch = (i <= n) ? substr(txt, i, 1) : ","
        if (i > n || (ch == "," && d == 0)) {
          cur = trim(cur)
          if (cur == "") empty = 1
          else if (cur ~ /^[A-Z][A-Z]?[0-9]+[a-z]?$/) print "token\t" ln "\t" cur
          else if (!whole_placeholder(cur)) print "bad-piece\t" ln "\t" cur
          cur = ""
          continue
        }
        if (ch == "<") d++
        else if (ch == ">" && d > 0) d--
        cur = cur ch
      }
      if (empty) print "empty-piece\t" ln "\t" txt
    }
    BEGIN { em = "\342\200\224"; fence = 0; id = ""; first = 0 }
    {
      line = $0
      sub(/\r$/, "", line)
      s = line
      sub(/^[[:space:]]+/, "", s)
      if (fence) {
        n = runlen(s, fch)
        if (n >= flen && substr(s, n + 1) ~ /^[[:space:]]*$/) {
          fence = 0; first = 0
        }
        next
      } else {
        c = substr(s, 1, 1)
        if (c == "`" || c == "~") {
          n = runlen(s, c)
          if (n >= 3 && !(c == "`" && index(substr(s, n + 1), "`") > 0)) {
            fence = 1; fch = c; flen = n; fline = NR; first = 0
            next
          }
        }
        if (line ~ /^#+[[:space:]]+/) {
          t = line
          sub(/^#+[[:space:]]+/, "", t)
          id = ""
          if (match(t, /^[A-Z][A-Z]?[0-9]+[a-z]?/)) {
            r = substr(t, RLENGTH + 1)
            if (r == "" || r ~ /^[[:space:]]/ || r ~ /^[:.]([[:space:]]|$)/ || substr(r, 1, 3) == em) {
              id = substr(t, 1, RLENGTH)
              print "id\t" NR "\t" id
            }
          }
          first = 1
          next
        }
      }
      if (line ~ /^\*\*Covered by:\*\*/) {
        if (id != "" && first && line ~ /^\*\*Covered by:\*\* pending \(#[0-9]+\)$/) {
          iss = line
          sub(/^\*\*Covered by:\*\* pending \(#/, "", iss)
          sub(/\)$/, "", iss)
          print "pending\t" NR "\t" id "\t" iss
        } else {
          print "bad-marker\t" NR
        }
      } else if (line ~ /^\*\*Covers:\*\*/) {
        rest = substr(line, 12)
        if (trim(rest) == "") print "empty-field\t" NR "\t" line
        else field(rest, NR)
      } else if (tolower(line) ~ /^[[:space:]]*(([-*+>]|[0-9]+[.)])[[:space:]]+)*[*_]*covers[*_]*[[:space:]]*[*_]*:/) {
        print "near-miss\t" NR "\t" line
      }
      if (line !~ /^[[:space:]]*$/) first = 0
    }
    END { if (fence) print "unclosed-fence\t" fline }
  ' "$1"
}

# Select rows by kind from a scan result (here-strings, see the SIGPIPE note
# above check_references).
ids_of() { awk -F'\t' '$1 == "id" { print $3 }' <<<"$1"; }
tokens_of() { awk -F'\t' '$1 == "token" { print $3 }' <<<"$1"; }

# spec-driven-guardrails W42, TiesL/spec-driven-guardrails#114: a
# **Dekt:** field left over from before the Covers: cutover
# must not silently vanish (AC3) — neither treated as a valid Covers:
# reference nor silently ignored as if the file carried no coverage field
# at all.
dekt_leftover() {
  grep -c '^\*\*Dekt:\*\*' "$1" 2>/dev/null || true
}

# A file that exists but cannot be read is missing input, not an empty file:
# the run stops here, as it does for a missing file. awk's own message stays
# on stderr.
prd_scan="$(scan "$prd")" || report "PRD.md could not be read in $project"
scenarios_scan="$(scan "$scenarios")" || report "TEST-SCENARIOS.md could not be read in $project"
[ "$errors" -eq 0 ] || exit 1
prd_ids="$(ids_of "$prd_scan")"
scenario_ids="$(ids_of "$scenarios_scan")"
scenario_tokens="$(tokens_of "$scenarios_scan")"
prd_tokens="$(tokens_of "$prd_scan")"

# The pending-marker rows of PRD.md; only PRD.md participates. A row is
# ID<TAB>issue or ERROR<TAB>line.
pending_rows="$(awk -F'\t' '
  $1 == "pending" { print $3 "\t" $4 }
  $1 == "bad-marker" { print "ERROR\t" $2 }
' <<<"$prd_scan")"
pending_ids=""
while IFS="$(printf '\t')" read -r id issue; do
  [ -n "$id" ] || continue
  if [ "$id" = ERROR ]; then
    report "PRD.md:$issue has a malformed or misplaced Covered by marker"
  else
    pending_ids="${pending_ids}${id}"$'\t'"${issue}"$'\n'
    if [ "$allow_pending" = 1 ]; then
      if grep -qx "$id" <<<"$(printf '%s\n' "$scenario_tokens" | sort -u)"; then
        warn "$id is covered but still marked pending (#$issue): delete the marker line"
      else
        warn "$id is pending its scenarios (#$issue): accepted at commit time only; promotion and CI reject the marker"
      fi
    else
      report "$id still carries a pending marker (#$issue) — it must not reach a merge"
    fi
  fi
done <<<"$pending_rows"

# Duplicate IDs within one file. That's a real error, not a style issue: a
# reference to such an ID can no longer resolve unambiguously.
for pair in "PRD.md:$prd_ids" "TEST-SCENARIOS.md:$scenario_ids"; do
  name="${pair%%:*}"
  duplicate="$(printf '%s\n' "${pair#*:}" | grep -v '^$' | sort | uniq -d)"
  if [ -n "$duplicate" ]; then
    for id in $duplicate; do
      report "$name contains $id more than once — a reference to it is ambiguous"
    done
  fi
done

# A PRD with no IDs is not an error but a warning. One of the four
# existing projects is exactly this case; failing hard there would disable
# the script immediately, and then it checks nothing anywhere.
#
# No early exit here (TiesL/spec-driven-guardrails#275): this used to
# return immediately, which silently dropped the leftover Dekt: field check, the malformed-Covers-field
# check, and PRD.md's own Covers-token resolution below — none of which
# actually depend on PRD.md having ID headings at all. Only the one check
# that genuinely can't be evaluated without prd_ids (scenario Covers:
# tokens resolving against PRD functionality IDs) is skipped specifically,
# where it's called.
if [ -z "$prd_ids" ]; then
  warn "PRD.md has no ID headings — link 1 can't be checked here"
fi

# A leftover Dekt: field, in either file, is reported explicitly rather
# than silently parsed as prose or silently treated as "no coverage field
# at all" — see AC3, spec-driven-guardrails W42,
# TiesL/spec-driven-guardrails#114.
for pair in "PRD.md:$prd" "TEST-SCENARIOS.md:$scenarios"; do
  name="${pair%%:*}"
  count="$(dekt_leftover "${pair#*:}")"
  if [ "${count:-0}" -gt 0 ]; then
    report "$name still carries $count pre-migration Dekt: field(s) — convert them to Covers: (see TiesL/spec-driven-guardrails#114)"
  fi
done

# Every Covers: token resolves in the IDs of the *other* file.
#
# <<< here-string, not `printf ... | grep -qx`: under `set -o pipefail`,
# grep -q exits as soon as it finds a match, and the writer end of a pipe
# can then get SIGPIPE before it's done — pipefail then reports that
# non-zero SIGPIPE exit, not grep's real (successful) one, and a token that
# genuinely does exist gets wrongly reported as missing. Rare enough on a
# quiet machine to go unnoticed; found because spec-driven-guardrails' own test suite
# started running its cases in parallel (TiesL/spec-driven-guardrails#216)
# and the resulting CPU
# contention made the race far likelier to actually land.
check_references() {
  local tokens="$1" name="$2" targets="$3" target_name="$4" token
  for token in $tokens; do
    grep -qx "$token" <<<"$targets" \
      || report "$name refers to $token, but that ID doesn't exist in $target_name"
  done
}
# Reporting what the reader found wrong, in both files: each line names
# the file, the line and the text.
report_findings() {
  local name="$1" rows="$2" kind line text
  while IFS=$'\t' read -r kind line text; do
    case "$kind" in
      bad-piece)
        report "$name:$line: '$text' in a Covers: field is not a valid ID — expected comma-separated tokens like F1, S2, or S2b"
        ;;
      empty-field)
        report "$name:$line: '$text' is a Covers: field with nothing after the label — a Covers: field is one line of comma-separated IDs, with at least one ID after the label"
        ;;
      empty-piece)
        report "$name:$line: '$text' in a Covers: field has an empty piece — a Covers: field is one line of comma-separated IDs, with no trailing comma"
        ;;
      near-miss)
        report "$name:$line: '$text' looks like a Covers: field but is not one — write **Covers:** at the start of the line"
        ;;
      unclosed-fence)
        report "$name:$line: a code fence opened here is never closed — no heading after it is read"
        ;;
    esac
  done <<<"$rows"
}
report_findings "PRD.md" "$prd_scan"
report_findings "TEST-SCENARIOS.md" "$scenarios_scan"

# Skipped specifically, not via an early exit, when PRD.md has no ID
# headings: every scenario's Covers: token would otherwise be reported as
# "doesn't exist in PRD.md" against an empty target set — noise, not a
# real finding, exactly the flood the original warn-instead-of-fail
# design already avoids. PRD.md's own Covers-token resolution below
# doesn't depend on prd_ids at all, so it isn't guarded.
if [ -n "$prd_ids" ]; then
  check_references "$scenario_tokens" "TEST-SCENARIOS.md" "$prd_ids" "PRD.md"
fi
check_references "$prd_tokens" "PRD.md" "$scenario_ids" "TEST-SCENARIOS.md"

# Link 1 itself: every functionality is covered by at least one scenario.
#
# If no scenario carries a Covers: field at all, this project isn't using
# the convention yet. Then every functionality is by definition uncovered,
# and this script would complain about *all* items at once on introduction.
# That's exactly the retrofit the design avoids: the convention applies
# starting with the next piece of work. Hence a warning, and enforcement
# once the first reference appears.
#
# A leftover Dekt: field is a different situation, already reported above,
# and must not also trigger this warning: the project *is* using the
# convention, just on the pre-migration field name — saying it "doesn't
# carry any Covers: fields yet" would be misleading on top of redundant.
covered="$(printf '%s\n' "$scenario_tokens" | sort -u | grep -v '^$')"
if [ -z "$covered" ] && [ "$(dekt_leftover "$scenarios")" -eq 0 ]; then
  warn "TEST-SCENARIOS.md doesn't carry any Covers: fields yet — link 1 is only enforced once the first reference appears"
  [ "$errors" -eq 0 ] && exit 0
  exit 1
fi

# Same SIGPIPE/pipefail race as check_references() above — <<< instead of
# a piped printf.
for id in $prd_ids; do
  if ! grep -qx "$id" <<<"$covered"; then
    if [ "$allow_pending" = 1 ] \
      && grep -q "^${id}"$'\t' <<<"$pending_ids"; then
      continue
    fi
    report "$id has no scenario covering it"
  fi
done

[ "$errors" -eq 0 ] || exit 1
echo "traceability: ok"
