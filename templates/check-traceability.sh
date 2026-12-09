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

for file in "$prd" "$scenarios"; do
  if [ ! -f "$file" ]; then
    warn "${file#"$project"/} is missing — nothing to check"
    exit 0
  fi
done

# The IDs from a file's headings, one per line.
#
# Only headings count. An ID in running text is not a definition, and a
# spelling like "F13a" in a sentence would otherwise bring a non-existent
# item into being. The prefix isn't fixed: `F`/`S` is customary, but
# `R`/`A`/`B`/`P` and `OP` occur in existing projects, and a hardcoded list
# would make this script unusable there on day one.
ids_from_headings() {
  grep -oE '^#+[[:space:]]+[A-Z]{1,2}[0-9]+[a-z]?([[:space:]]|$)' "$1" \
    | sed 's/^#*[[:space:]]*//; s/[[:space:]]*$//'
}

# The raw content of the Covers: fields, one comma-separated piece per line.
#
# Only the field counts, at the start of a line. That prevents false
# positives by construction: a sentence that happens to contain "S1" is
# not a reference.
covers_raw() {
  grep '^\*\*Covers:\*\*' "$1" \
    | sed 's/^\*\*Covers:\*\*[[:space:]]*//' \
    | tr ',' '\n' \
    | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
    | grep -v '^$'
}

# The valid IDs from the Covers: fields.
#
# A placeholder between angle brackets is skipped: a freshly scaffolded
# project carries `**Covers:** <F1>` from the template, and a check that
# fails on that immediately would be disabled by tomorrow.
covers_tokens() {
  covers_raw "$1" | grep -E '^[A-Z]{1,2}[0-9]+[a-z]?$'
}

# Everything in a Covers: field that's neither an ID nor a placeholder.
#
# Reporting this separately instead of silently filtering it out. A typo
# like `F-2`, a list with spaces instead of commas, or a field that runs
# across two lines would otherwise vanish without a trace — and then the
# check promises that every token resolves while it's exactly the broken
# tokens it doesn't see.
covers_invalid() {
  covers_raw "$1" | grep -vE '^[A-Z]{1,2}[0-9]+[a-z]?$' | grep -v '<'
}

# spec-driven-guardrails W42, TiesL/spec-driven-guardrails#114: a
# **Dekt:** field left over from before the Covers: cutover
# must not silently vanish (AC3) — neither treated as a valid Covers:
# reference nor silently ignored as if the file carried no coverage field
# at all.
dekt_leftover() {
  grep -c '^\*\*Dekt:\*\*' "$1" 2>/dev/null || true
}

prd_ids="$(ids_from_headings "$prd")"
scenario_ids="$(ids_from_headings "$scenarios")"

# Keep the marker grammar and its placement in one reader. A row is either
# ID<TAB>issue or ERROR<TAB>line; only PRD.md participates.
pending_rows="$(awk '
  /^#+[[:space:]]+/ {
    split($0, parts, /[[:space:]]+/)
    id = parts[2] ~ /^[A-Z][A-Z]?[0-9]+[a-z]?$/ ? parts[2] : ""
    first = 1
    next
  }
  /^\*\*Covered by:\*\*/ {
    if (id != "" && first && $0 ~ /^\*\*Covered by:\*\* pending \(#[0-9]+\)$/) {
      issue = $0
      sub(/^\*\*Covered by:\*\* pending \(#/, "", issue)
      sub(/\)$/, "", issue)
      print id "\t" issue
    } else {
      print "ERROR\t" NR
    }
  }
  !/^[[:space:]]*$/ { first = 0 }
' "$prd")"
pending_ids=""
while IFS="$(printf '\t')" read -r id issue; do
  [ -n "$id" ] || continue
  if [ "$id" = ERROR ]; then
    report "PRD.md:$issue has a malformed or misplaced Covered by marker"
  else
    pending_ids="${pending_ids}${id}"$'\t'"${issue}"$'\n'
    if [ "$allow_pending" = 1 ]; then
      if grep -qx "$id" <<<"$(covers_tokens "$scenarios" | sort -u)"; then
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
  local file="$1" name="$2" targets="$3" target_name="$4" token
  for token in $(covers_tokens "$file"); do
    grep -qx "$token" <<<"$targets" \
      || report "$name refers to $token, but that ID doesn't exist in $target_name"
  done
}
# Reporting broken tokens, in both files.
for pair in "PRD.md:$prd" "TEST-SCENARIOS.md:$scenarios"; do
  name="${pair%%:*}"
  while IFS= read -r piece; do
    [ -n "$piece" ] || continue
    report "$name: '$piece' in a Covers: field is not a valid ID — expected comma-separated tokens like F1, S2, or S2b"
  done <<EOF
$(covers_invalid "${pair#*:}")
EOF
done

# Skipped specifically, not via an early exit, when PRD.md has no ID
# headings: every scenario's Covers: token would otherwise be reported as
# "doesn't exist in PRD.md" against an empty target set — noise, not a
# real finding, exactly the flood the original warn-instead-of-fail
# design already avoids. PRD.md's own Covers-token resolution below
# doesn't depend on prd_ids at all, so it isn't guarded.
if [ -n "$prd_ids" ]; then
  check_references "$scenarios" "TEST-SCENARIOS.md" "$prd_ids" "PRD.md"
fi
check_references "$prd" "PRD.md" "$scenario_ids" "TEST-SCENARIOS.md"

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
covered="$(covers_tokens "$scenarios" | sort -u)"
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
