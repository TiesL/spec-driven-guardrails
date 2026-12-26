#!/usr/bin/env bash
# S265 — gate_meaning_and_docs; #427, independent CLI assertions (A31a/A34a/A37).
# Covers: F9, F26, F38, F39, F40
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/gate-v2-helpers.sh"

. "$TEST_REPO_ROOT/lib/changes.sh"
section() { awk -v id="$2" '$0 == "## " id {f=1;next} f && /^## / {exit} f {print}' "$1"; }
changes="$TEST_REPO_ROOT/CHANGES.md"
[ "$(changes_meaning_version process-multi-agent-roles "$changes")" = 5 ] || fail 'multi-agent meaning must be v5 (#1169)'
# #735 (A97 "Meaning versions", addendum 4 finding 3): both moved up one version, once: review 4 to 5, model-choice 2 to 3.
[ "$(changes_meaning_version quality-review-before-merge "$changes")" = 5 ] || fail 'review meaning must be v5 (#735)'
# #1047 (Decision 59 = B; A96 addendum 1 Decision 8): process-model-choice moves 3 to 4 for the Review provider order; quality-review-before-merge stays 5.
[ "$(changes_meaning_version process-model-choice "$changes")" = 4 ] || fail 'model-choice meaning must be v4 (#1047, Decision 59)'
v2_out="$(section "$changes" process-multi-agent-roles)"; has 'inline-only'; has '<'; has '>'; has 'stage-selection'; has 'epic stage-inheritance obligations'; has '#427'; has '#663'; has '#645'; has '#646'; has '#1169'; has 'inert'; has 'enabled:false'
v2_out="$(section "$changes" quality-review-before-merge)"; has 'column 0'; has 'control'; has '"'; has '<'; has '>'
v2_out="$(grep '^| process-multi-agent-roles ' "$TEST_REPO_ROOT/WORKFLOW-ADOPTION.md")"; has '(meaning v2)'; has '#427'; has '(meaning v4)'
# #1169: the own row's last marker stays v4 until the maintainer confirms v5.
last="$(grep -oE '\(meaning v[0-9]+\)' <<<"$v2_out" | tail -1)"
case "$last" in "(meaning v4)" | "(meaning v5)") : ;; *) fail "own multi-agent row must end with (meaning v4) or (meaning v5), got '${last:-none}'" ;; esac
v2_out="$(sed -n '/\*\*Marker grammar\.\*\*/,/^## /p' "$TEST_REPO_ROOT/skills/model-choice/SKILL.md")"; has 'A31'; has 'rec_scan_bundle'; has 'rec_field'; has 'latest'; has 'near-miss'
v2_out="$(sed -n '/^### A18 /,/^### /p' "$TEST_REPO_ROOT/ARCHITECTURE.md")"; has 'column 0'; has 'control'; has '<'; has '>'
for version in implicit v1 v2 v3 v4 v5; do
 for answer in yes no; do
  p="$(fresh_project "$version-$answer")"
  note='original answer'; [ "$version" = implicit ] || note="reconfirmed (meaning $version)"
  printf '| process-multi-agent-roles | %s | 2026-10-01 | %s |\n' "$answer" "$note" > "$p/WORKFLOW-ADOPTION.md"
  v2_out="$("$TEST_REPO_ROOT/pending-changes.sh" "$p" 2>&1)"
  if [ "$version" = v5 ]; then
    absent '  - process-multi-agent-roles'
  else
    old_version=1; [ "$version" = implicit ] || old_version="${version#v}"
    has "answered under meaning v$old_version, now v5"
  fi
 done
done

test_done
