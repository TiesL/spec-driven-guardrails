#!/usr/bin/env bash
# S768 — With no Covers line, the apply script adds QA's line after the last non-blank line of `## Related`, keeping each line's own terminator
# Covers: F13
#
# #767, AC2, A71 Module 4. Seam: covers-apply.sh (Apply Interface), byte
# comparison against expected bodies built here.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S768 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"

check_add() { # label body-printf expected-printf
  link2_state
  # shellcheck disable=SC2059
  printf "$2" > "$FAKE_LINK2/issue-767.body"
  # shellcheck disable=SC2059
  printf "$3" > "$SANDBOX/expected"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"
  status=$?
  [ "$status" -eq 0 ] || fail "S768/$1 — exit $status, expected 0: $out"
  assert_contains "S768/$1 — stdout says added" "added" "$out"
  assert_contains "S768/$1 — stdout says read back equal" "read back equal" "$out"
  cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" \
    || fail "S768/$1 — the body is not the original with QA's line inserted in place: $(od -c "$FAKE_LINK2/issue-767.body" | head -20)"
}

# (a) LF: two content lines, two blank lines, then another section.
check_add a \
  '## Description\ntext\n\n## Related\n**Epic:** none\n**Blocks:** none\n\n\n## Notes\nmore\n' \
  '## Description\ntext\n\n## Related\n**Epic:** none\n**Blocks:** none\n**Covers:** F13, S1, S2b\n\n\n## Notes\nmore\n'

# (b) the same body with CRLF line ends: the inserted line takes CRLF.
check_add b \
  '## Description\r\ntext\r\n\r\n## Related\r\n**Epic:** none\r\n**Blocks:** none\r\n\r\n\r\n## Notes\r\nmore\r\n' \
  '## Description\r\ntext\r\n\r\n## Related\r\n**Epic:** none\r\n**Blocks:** none\r\n**Covers:** F13, S1, S2b\r\n\r\n\r\n## Notes\r\nmore\r\n'

# (c) Related is the last section, no final newline: the predecessor gains
# the body's terminator, QA's line goes last without one.
check_add c-lf \
  '## Description\ntext\n\n## Related\n**Epic:** none\n**Blocks:** none' \
  '## Description\ntext\n\n## Related\n**Epic:** none\n**Blocks:** none\n**Covers:** F13, S1, S2b'
check_add c-crlf \
  '## Description\r\ntext\r\n\r\n## Related\r\n**Epic:** none\r\n**Blocks:** none' \
  '## Description\r\ntext\r\n\r\n## Related\r\n**Epic:** none\r\n**Blocks:** none\r\n**Covers:** F13, S1, S2b'

test_done
