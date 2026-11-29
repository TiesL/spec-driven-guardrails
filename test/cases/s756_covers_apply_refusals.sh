#!/usr/bin/env bash
# S756 — Every refusal exits 1, names its reason and route, and makes no write
# Covers: F13
#
# #767, AC3, A71 Module 4. Seam: covers-apply.sh (Apply Interface). Each
# fixture differs from the S754 happy path in exactly one property.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S756 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
marker='<!-- model-record: stage=Test model="claude-opus-5-5" -->'
good_body='## Description\ntext\n\n## Related\n**Covers:** F13\n'
reasons="$SANDBOX/reasons"
: > "$reasons"

# fixture <body-printf> <comment-text> [<comment-issue>]
fixture() {
  link2_state
  # shellcheck disable=SC2059
  printf "$1" > "$FAKE_LINK2/issue-767.body"
  cp "$FAKE_LINK2/issue-767.body" "$SANDBOX/original"
  printf '%s' "$2" > "$SANDBOX/comment.md"
  link2_comment 555 "${3:-767}" "$SANDBOX/comment.md"
}

refused() { # label route
  local out status reason
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"
  status=$?
  [ "$status" -eq 1 ] || fail "S756/$1 — exit $status, expected 1: $out"
  assert_contains "S756/$1 — refusal names route $2" "; route=$2" "$out"
  assert_contains "S756/$1 — refusal prefix" "covers-apply: refused: " "$out"
  [ "$(link2_patches)" -eq 0 ] || fail "S756/$1 — a PATCH was made"
  cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S756/$1 — the issue body changed"
  reason="$(printf '%s\n' "$out" | grep 'covers-apply: refused: ' | head -n 1)"
  # Two different refusals must not print the same reason (one fixture
  # group per reason: f1-f3 share the non-token reason but name the piece).
  if grep -qxF -- "$reason" "$reasons"; then
    fail "S756/$1 — the same reason as an earlier fixture: $reason"
  fi
  printf '%s\n' "$reason" >> "$reasons"
}

qa() { printf '%s\n## QA report\n\n%s\n' "$marker" "$1"; }

# Route QA
fixture "$good_body" "$(qa '**Covers:** F13, S1')" 999;                                   refused a QA
fixture "$good_body" "$(printf '## QA report\n%s\n\n**Covers:** F13, S1\n' "$marker")";     refused b QA
fixture "$good_body" "$(qa '**Covers:** F13, S1' | sed 's/stage=Test/stage=Planning/')";   refused c QA
fixture "$good_body" "$(qa '  **Covers:** F13, S1
> **Covers:** F13, S1')";                                                                  refused d QA
fixture "$good_body" "$(qa '**Covers:** F13, S1
**Covers:** F13, S2')";                                                                     refused e QA
fixture "$good_body" "$(qa '**Covers:** F13, S753-S765')";                                 refused f1 QA
fixture "$good_body" "$(qa '**Covers:** F13, S753 (new)')";                                refused f2 QA
fixture "$good_body" "$(qa '**Covers:** none')";                                           refused f3 QA

# Route Product
fixture '## Related\n**Covers:** F13\n**Covers:** S1\n' "$(qa '**Covers:** F13, S1')";   refused g Product
fixture '## Related\n**Covers:** F13, S1\n' "$(qa '**Covers:** S1, S2')";                refused h Product
fixture '## Related\n**Covers:** F13, reserved S534-S548\n' "$(qa '**Covers:** F13, S1')"; refused i Product
fixture '## Description\ntext\n' "$(qa '**Covers:** F13, S1')";                           refused j Product
fixture '## Related\na\n\n## Related\nb\n' "$(qa '**Covers:** F13, S1')";                refused k Product

# And: an indented or quoted body line is not a Covers line for (g), and a
# superset in another order is not a dropped token.
fixture '## Related\n**Covers:** F13, S1\n  **Covers:** X1\n> **Covers:** X2\n' "$(qa '**Covers:** S2, F13, S1')"
out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"; status=$?
[ "$status" -eq 0 ] || fail "S756/and — indented/quoted lines or reordered superset refused (exit $status): $out"
printf '## Related\n**Covers:** S2, F13, S1\n  **Covers:** X1\n> **Covers:** X2\n' > "$SANDBOX/expected"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" || fail "S756/and — the reordered superset was not written as QA's line"

test_done
