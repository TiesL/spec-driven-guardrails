#!/usr/bin/env bash
# S758 — In a project that does not answer the row yes, the apply script refuses without calling `gh`
# Covers: F13
#
# #767, AC9, A71 Module 4. Seam: covers-apply.sh (Apply Interface), the
# fake gh's call log. Four non-yes controls: no, pending, absent row, no file.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S758 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"

for answer in no pending absent nofile; do
  project="$(link2_project "p-$answer" "$answer")"
  link2_state
  printf '## Related\n**Covers:** F13\n' > "$FAKE_LINK2/issue-767.body"
  cp "$FAKE_LINK2/issue-767.body" "$SANDBOX/original"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"
  status=$?
  [ "$status" -eq 1 ] || fail "S758/$answer — exit $status, expected 1: $out"
  assert_contains "S758/$answer — the refusal names the row" "traceability-link-2" "$out"
  [ ! -s "$FAKE_LINK2/calls.log" ] || fail "S758/$answer — gh was called: $(cat "$FAKE_LINK2/calls.log")"
  cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S758/$answer — the body changed"
done

test_done
