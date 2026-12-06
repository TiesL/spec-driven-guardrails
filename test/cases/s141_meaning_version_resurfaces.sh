#!/usr/bin/env bash
# S141 — A materially tightened CHANGES.md row re-surfaces for a project
# that already answered it, distinct from "never answered" (#254).
# Covers: F9
#
# Found via #244: quality-review-before-merge's own "Yes means" was
# tightened (a genuinely different reviewer model, not just "at least as
# skilled") after this project itself had already answered it "yes" under
# the older, looser meaning. Nothing re-surfaced that — this project's own
# WORKFLOW-ADOPTION.md silently kept the stale answer until noticed by
# hand. quality-review-before-merge is the real, live case exercised here
# (bumped to meaning v2 in CHANGES.md as part of #254's own fix) — not a
# synthetic fixture entry. Issue #392 bumped it again (v3: the different-model
# requirement was replaced by "at least as capable as Implementation, model
# and effort together"), and #424 once more (v4: the floor is on the model
# alone, effort is neither chosen nor checked), and #735 once more (v5: the
# Review floor is a score against the maintainer's table; A97 "Meaning
# versions"), so a project that re-confirmed at v2, v3 or v4 is re-surfaced in
# turn (cases 5, 6 and 7) and only a `(meaning v5)` row is quiet (case 2).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# Case 1: answered before the version bump (no "(meaning v<N>)" marker at
# all) -> resurfaces.
project="$(fresh_project stale-answer)"
git -C "$project" commit -q --allow-empty -m start
cat > "$project/WORKFLOW-ADOPTION.md" <<'EOF'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-01-01 | answered before #244 |
EOF

output="$("$TEST_REPO_ROOT/pending-changes.sh" "$project" 2>&1)"
case "$output" in
  *"quality-review-before-merge"*"answered under meaning v1, now v5"*) : ;;
  *) fail "S141 — expected quality-review-before-merge to resurface, got: $output" ;;
esac

# And: it must not appear in the plain "Pending workflow changes" list —
# resurfacing is its own, distinct report, not folded into "never
# answered". Checked as a precise bullet-line match, not a whole-output
# substring: quality-review-before-merge legitimately appears later, in
# the resurfaced section, so a loose "does X appear anywhere after Y"
# check would pass regardless of which section it's actually in.
if grep -qE '^  - quality-review-before-merge — Must every PR' <<<"$output"; then
  fail "S141 — resurfaced row wrongly appeared in the never-answered list too, got: $output"
fi

# Case 2: re-confirmed with the current version marker -> no longer
# resurfaces (AC2's spirit: a real re-confirmation, once made, is quiet).
project_confirmed="$(fresh_project reconfirmed)"
git -C "$project_confirmed" commit -q --allow-empty -m start
cat > "$project_confirmed/WORKFLOW-ADOPTION.md" <<'EOF'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-09-19 | re-confirmed for #735 (meaning v5) |
EOF

output_confirmed="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_confirmed" 2>&1)"
case "$output_confirmed" in
  *"quality-review-before-merge"*) fail "S141 — a row re-confirmed at the current version still resurfaced, got: $output_confirmed" ;;
esac

# Case 5 (#392 AC7): a project that answered at v2 (re-confirmed for #244)
# is re-surfaced with the v2 -> v5 notice, not silently carried over under
# the replaced rule.
project_v2="$(fresh_project answered-v2)"
git -C "$project_v2" commit -q --allow-empty -m start
cat > "$project_v2/WORKFLOW-ADOPTION.md" <<'EOF2'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-09-19 | re-confirmed for #244 (meaning v2) |
EOF2

output_v2="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_v2" 2>&1)"
case "$output_v2" in
  *"quality-review-before-merge"*"answered under meaning v2, now v5"*) : ;;
  *) fail "S141 — a row answered at (meaning v2) did not resurface as v2 -> v5 (#392, #424, #735), got: $output_v2" ;;
esac
case "$output_v2" in
  *"meaning has changed"*) : ;;
  *) fail "S141 — the v2 row must be in the 'meaning has changed' block, got: $output_v2" ;;
esac
if grep -qE '^  - quality-review-before-merge — Must every PR' <<<"$output_v2"; then
  fail "S141 — a v2 row wrongly appeared in the never-answered list, got: $output_v2"
fi

# Case 6 (#424 AC4): a project that re-confirmed at v3 (for #392: the floor on
# model AND effort together) is re-surfaced with the v3 -> v5 notice, not
# silently carried over under the replaced rule.
project_v3="$(fresh_project answered-v3)"
git -C "$project_v3" commit -q --allow-empty -m start
cat > "$project_v3/WORKFLOW-ADOPTION.md" <<'EOF3'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-10-03 | re-confirmed for #392 (meaning v3) |
EOF3

output_v3="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_v3" 2>&1)"
case "$output_v3" in
  *"quality-review-before-merge"*"answered under meaning v3, now v5"*) : ;;
  *) fail "S141 — a row answered at (meaning v3) did not resurface as v3 -> v5 (#424, #735), got: $output_v3" ;;
esac
case "$output_v3" in
  *"meaning has changed"*) : ;;
  *) fail "S141 — the v3 row must be in the 'meaning has changed' block, got: $output_v3" ;;
esac

# Case 7 (#735, A97 "Meaning versions"): a project that re-confirmed at v4 (for #424: the
# floor on the model alone) is re-surfaced with the v4 -> v5 notice, once: the Review floor
# is now a table score.
project_v4="$(fresh_project answered-v4)"
git -C "$project_v4" commit -q --allow-empty -m start
cat > "$project_v4/WORKFLOW-ADOPTION.md" <<'EOF7'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-11-11 | re-confirmed for #424 (meaning v4) |
EOF7

output_v4="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_v4" 2>&1)"
case "$output_v4" in
  *"quality-review-before-merge"*"answered under meaning v4, now v5"*) : ;;
  *) fail "S141 — a row answered at (meaning v4) did not resurface as v4 -> v5 (#735), got: $output_v4" ;;
esac
case "$output_v4" in
  *"meaning has changed"*) : ;;
  *) fail "S141 — the v4 row must be in the 'meaning has changed' block, got: $output_v4" ;;
esac

# Case 3 (AC2): an entry never touched by a version bump (no Meaning
# version field at all) never resurfaces, regardless of how it was
# answered — a cosmetic/untouched entry must stay quiet.
project_untouched="$(fresh_project untouched-entry)"
git -C "$project_untouched" commit -q --allow-empty -m start
cat > "$project_untouched/WORKFLOW-ADOPTION.md" <<'EOF'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| ci-gate-on-merge | yes | 2026-01-01 | never touched by a version bump |
EOF

output_untouched="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_untouched" 2>&1)"
case "$output_untouched" in
  *"meaning has changed"*) fail "S141 — an untouched entry wrongly triggered a resurface, got: $output_untouched" ;;
esac

# Case 4 (found during PR #261's pre-merge-review): a row whose text
# happens to contain the "(meaning vN)" pattern twice — this repo's own
# re-confirmed quality-review-before-merge row briefly did, once in prose
# and once as the real trailing marker — must still resolve to one
# version (the row's own final word), not silently break the comparison
# and never resurface at all.
project_double_marker="$(fresh_project double-marker)"
git -C "$project_double_marker" commit -q --allow-empty -m start
cat > "$project_double_marker/WORKFLOW-ADOPTION.md" <<'EOF'
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| quality-review-before-merge | yes | 2026-09-19 | mentions (meaning v1) in prose, then the real trailing marker (meaning v1) |
EOF

output_double_marker="$("$TEST_REPO_ROOT/pending-changes.sh" "$project_double_marker" 2>&1)"
case "$output_double_marker" in
  *"quality-review-before-merge"*"answered under meaning v1, now v5"*) : ;;
  *) fail "S141 — a row with a duplicated (meaning vN) marker did not resurface, got: $output_double_marker" ;;
esac

test_done
