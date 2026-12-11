#!/usr/bin/env bash
# S990 — write-spec states the three conditions for the pending marker (#902 AC1; #1018 AC1, AC3)
# Covers: F13
#
# Seam: the installed skills/write-spec/SKILL.md, read whitespace-normalized
# through test/fixtures/pending-902-facts.py (text interface). Each fact is a
# regex on one named fact, not on one wording. Falsifiers: the section lacks
# (a) commit time only plus the CI variable, (b) the refresh of the scaffolded
# check-traceability.sh because adopt.sh never overwrites it, (c) a project
# check-commit that reaches --allow-pending and that adopt.sh does not create;
# or the old "Only check-commit accepts this marker" survives; or one of the two
# existing sentences (strict rejects, QA deletes) is lost; or (#1018) the text
# does not say that a non-empty CI keeps the marker rejected and that an empty
# CI counts as unset (the script tests -z "${CI:-}"), says the opposite of the
# empty-CI clause, or still says "a set CI". Each fact that holds is also killed
# in a scratch text and must then be reported missing; the two guards (the
# negated clause, the old sentence) are planted in a scratch text and must then
# be reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"

missing="$(python3 -I "$facts" "$ws" ac1)" || fail "S990 — the pending-marker section of write-spec was not found"
[ -z "$missing" ] || fail "S990 — write-spec does not state: $(printf '%s' "$missing" | tr '\n' ' ')"
hyg="$(python3 -I "$facts" "$ws" hygiene)"
[ -z "$hyg" ] || fail "S990 — the section carries a line number or a spec ID: $(printf '%s' "$hyg" | tr '\n' ' ')"

# The Link 2 paragraph stays its own paragraph: a blank line before its lead,
# and the grammar sentence it relies on is still in the section above it.
lead='**Link 2, recorded at Test'
n="$(grep -n -F -- "$lead" "$ws" | head -1 | cut -d: -f1)"
[ -n "$n" ] && [ "$n" -gt 1 ] || fail "S990 — the Link 2 lead is missing"
prev="$(sed -n "$((n - 1))p" "$ws")"
[ -z "$prev" ] || fail "S990 — the pending text runs into the Link 2 paragraph (no blank line before its lead)"
grep -q -F 'The token form is a fixed grammar:' "$ws" || fail "S990 — the grammar sentence is gone"

# Mutation controls: every fact that holds must turn missing when killed.
for name in a-commit-time-only a-flag a-ci-rejects a-ci-nonempty a-empty-ci-unset \
  b-never-overwrites b-needs-refresh \
  c-adopt-no-check-commit c-path-reaches-flag keep-strict-rejects keep-qa-deletes; do
  case " $missing " in *"$name"*) continue ;; esac
  killed="$(python3 -I "$facts" "$ws" ac1 --kill "$name")"
  case "$killed" in
    *"$name"*) ;;
    *) fail "S990 — killing '$name' did not turn the check red" ;;
  esac
done

# Plant controls (#1018): a clause that contradicts the empty-CI clause, and the
# old "a set CI" sentence, each added to the section, must be reported by name.
for plant in empty-ci-negated:h-empty-ci-not-negated old-ci-sentence:h-old-ci-sentence-gone; do
  planted="$(python3 -I "$facts" "$ws" ac1 --add "${plant%%:*}")"
  case "$planted" in
    *"${plant##*:}"*) ;;
    *) fail "S990 — planting '${plant%%:*}' did not turn the check red" ;;
  esac
done
test_done
