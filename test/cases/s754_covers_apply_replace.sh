#!/usr/bin/env bash
# S754 — The apply script replaces the one existing Covers line with QA's line, byte for byte, and touches nothing else
# Covers: F13
#
# #767, AC2, A71 Module 4. Seam: covers-apply.sh <issue> <comment-id|url>
# run from a yes project, with a fake gh on PATH (Apply Interface). The
# expected body is built here from the fixture, not by the script's logic.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S754 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"

run_apply() { # args... -> $out, $status
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" "$@" 2>&1)"
  status=$?
}

setup() {
  link2_state
  printf '## Description\nSee S9 for context.\n\n## Related\n**Epic:** none\n**Covers:** F13\n**Blocks:** none\n\n## Notes\ntrailing  \n' \
    > "$FAKE_LINK2/issue-767.body"
  printf '## Description\nSee S9 for context.\n\n## Related\n**Epic:** none\n**Covers:** F13, S1, S2b\n**Blocks:** none\n\n## Notes\ntrailing  \n' \
    > "$SANDBOX/expected"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
}

# 1. First run, comment by id: replaced, one JSON PATCH, byte-equal body.
setup
run_apply 767 555
[ "$status" -eq 0 ] || fail "S754/1 — exit $status, expected 0: $out"
assert_contains "S754/1 — stdout says replaced" "replaced" "$out"
assert_contains "S754/1 — stdout says read back equal" "read back equal" "$out"
assert_contains "S754/1 — stdout shows the line" "**Covers:** F13, S1, S2b" "$out"
[ "$(link2_patches)" -eq 1 ] || fail "S754/1 — expected exactly one PATCH, got $(link2_patches)"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" \
  || fail "S754/1 — the body is not the original with only the Covers line replaced"
python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))["body"]' "$FAKE_LINK2/patch-1.json" 2>/dev/null \
  || fail "S754/1 — the PATCH was not sent as a JSON object with a body"

# 2. Second run, same arguments: unchanged, no PATCH.
: > "$FAKE_LINK2/calls.log"
run_apply 767 555
[ "$status" -eq 0 ] || fail "S754/2 — exit $status, expected 0: $out"
assert_contains "S754/2 — stdout says unchanged" "unchanged" "$out"
[ "$(link2_patches)" -eq 0 ] || fail "S754/2 — an identical line was PATCHed again"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" || fail "S754/2 — the body changed on the rerun"

# 3. The comment given as a URL: the same result.
setup
run_apply 767 "https://github.com/o/r/issues/767#issuecomment-555"
[ "$status" -eq 0 ] || fail "S754/3 — URL form: exit $status, expected 0: $out"
assert_contains "S754/3 — URL form says replaced" "replaced" "$out"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" || fail "S754/3 — URL form: the body differs"

# 4. CRLF body: the replaced line keeps its CRLF, every other byte kept.
setup
printf '## Related\r\n**Covers:** F13\r\nend\r\n' > "$FAKE_LINK2/issue-767.body"
printf '## Related\r\n**Covers:** F13, S1, S2b\r\nend\r\n' > "$SANDBOX/expected"
run_apply 767 555
[ "$status" -eq 0 ] || fail "S754/4 — CRLF: exit $status: $out"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" || fail "S754/4 — CRLF: a terminator or another byte changed"

# 5. The line comes from the comment, byte for byte (trailing blanks too).
setup
link2_qa_comment "$SANDBOX/comment.md" '**Covers:**  F13,S1 ,  S2b  '
link2_comment 555 767 "$SANDBOX/comment.md"
printf '## Description\nSee S9 for context.\n\n## Related\n**Epic:** none\n**Covers:**  F13,S1 ,  S2b  \n**Blocks:** none\n\n## Notes\ntrailing  \n' \
  > "$SANDBOX/expected"
run_apply 767 555
[ "$status" -eq 0 ] || fail "S754/5 — exit $status: $out"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/expected" || fail "S754/5 — the written line differs from the comment's line"

test_done
