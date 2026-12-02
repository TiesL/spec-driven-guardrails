#!/usr/bin/env bash
# S847 — a chained report's first comment supplies Link 2; a continuation is refused
# Covers: F13, F60
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"
script="$TEST_REPO_ROOT/covers-apply.sh"
sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
link2_state
printf '## Description\nchain\n\n## Related\n**Covers:** F13, F60\n' > "$FAKE_LINK2/issue-767.body"
cat > "$SANDBOX/first.md" <<'EOF'
<!-- model-record: stage=Test model="gpt-6-sol" -->
base: 0123456789012345678901234567890123456789
base_sha256: 0000000000000000000000000000000000000000000000000000000000000000
result_sha256: 1111111111111111111111111111111111111111111111111111111111111111
empty: no
chunks: 2
~~~diff
first line
~~~
**Covers:** F13, F60, S847
qa_commits: 0123456789012345678901234567890123456789
qa_tests: test/cases/s847_chain_link2.sh
EOF
link2_comment 555 767 "$SANDBOX/first.md"
out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"; status=$?
[ "$status" -eq 0 ] || fail "S847/first — exit $status: $out"
grep -Fqx '**Covers:** F13, F60, S847' "$FAKE_LINK2/issue-767.body" || fail 'S847/first — issue lacks QA Covers line'
cp "$FAKE_LINK2/issue-767.body" "$SANDBOX/before"
cat > "$SANDBOX/continuation.md" <<'EOF'
qa-chunk: 2/2 of 555
~~~diff
second line
~~~
EOF
link2_comment 556 767 "$SANDBOX/continuation.md"
out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 556 2>&1)"; status=$?
[ "$status" -eq 1 ] || fail "S847/continuation — exit $status, expected 1: $out"
assert_contains 'S847/continuation — route QA' 'route=QA' "$out"
cmp -s "$SANDBOX/before" "$FAKE_LINK2/issue-767.body" || fail 'S847/continuation — issue changed'
grep -Fq 'continuation comments are never Test reports' "$TEST_REPO_ROOT/skills/role-contracts/SKILL.md" || fail 'S847/contract — continuation must not count as a second Test report'
test_done
