#!/usr/bin/env bash
# S772 — Before any restore the body is read again; a foreign re-read or an unreadable body stops the restore
# Covers: F13
#
# #780, AC1, AC3, AC4, A71 addendum 2 steps 3 and 4. Seam: covers-apply.sh
# (Apply Interface) with the S770 fake gh: fail-issue-read-<k>,
# truncate-patch-<k> and edit-before-read-<k>.body; PATCH count and call
# order from calls.log. Reads: 1 first, 2 pre-write re-read, 3 read-back,
# 4 re-read before a restore, 5 the restore's read-back.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S772 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
export TMPDIR="$SANDBOX/tmp"
mkdir -p "$TMPDIR"

printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13\n' > "$SANDBOX/original"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1' > "$SANDBOX/truncated"
printf '## Description\nRewritten by a maintainer.\n\n## Related\n**Covers:** F13\n' > "$SANDBOX/third"

setup() {
  link2_state
  cp "$SANDBOX/original" "$FAKE_LINK2/issue-767.body"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
}
run_apply() {
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"
  status=$?
}
check_foreign() { # <case>: exit 7, one PATCH, third body kept and copied
  [ "$status" -eq 7 ] || fail "S772/$1 — exit $status, expected 7: $out"
  [ "$(link2_patches)" -eq 1 ] || fail "S772/$1 — expected exactly one PATCH, got $(link2_patches)"
  cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/third" || fail "S772/$1 — the body held at the end is not the third party's body"
  assert_contains "S772/$1 — says a concurrent edit was detected" "concurrent edit detected" "$out"
  assert_contains "S772/$1 — says the issue still holds that body" "the issue still holds that body" "$out"
  assert_contains "S772/$1 — says QA's line may or may not be present" "**Covers:** line may or may not be in it" "$out"
  assert_contains "S772/$1 — routes to Product" "route=Product" "$out"
  case "$out" in *restored*) fail "S772/$1 — the output says restored: $out" ;; esac
  copy="$(printf '%s\n' "$out" | sed -n 's/.*a copy is saved in: \([^;]*\);.*/\1/p' | head -n 1)"
  if ! { [ -n "$copy" ] && [ -f "$copy" ] && cmp -s "$copy" "$SANDBOX/third"; }; then
    fail "S772/$1 — the named file is missing or not the third party's body: '$copy'"
  fi
}

# (a) own read-back (truncated), a third party saves a body before read 4.
setup
link2_truncate_patch 1 "$SANDBOX/truncated"
cp "$SANDBOX/third" "$FAKE_LINK2/edit-before-read-4.body"
run_apply
check_foreign a

# (b) the first PATCH lands in full; reads 3 and 4 both fail: exit 5.
setup
: > "$FAKE_LINK2/fail-issue-read-3"
: > "$FAKE_LINK2/fail-issue-read-4"
run_apply
[ "$status" -eq 5 ] || fail "S772/b — exit $status, expected 5: $out"
[ "$(link2_patches)" -eq 1 ] || fail "S772/b — expected exactly one PATCH, got $(link2_patches)"
assert_contains "S772/b — says partially edited" "partially edited" "$out"
saved="$(printf '%s\n' "$out" | sed -n 's/.*original body is saved in: //p' | head -n 1)"
if ! { [ -n "$saved" ] && [ -f "$saved" ] && cmp -s "$saved" "$SANDBOX/original"; }; then
  fail "S772/b — the saved original is not named, missing or differs: '$saved'"
fi

# (c) the first PATCH lands in full; read 3 fails; a third party saves a
# body before read 4: as (a).
setup
: > "$FAKE_LINK2/fail-issue-read-3"
cp "$SANDBOX/third" "$FAKE_LINK2/edit-before-read-4.body"
run_apply
check_foreign c

# (d) read 3 fails; later reads serve the truncated body until a restore
# lands: re-read, restore, exit 4.
setup
link2_truncate_patch 1 "$SANDBOX/truncated"
: > "$FAKE_LINK2/fail-issue-read-3"
run_apply
[ "$status" -eq 4 ] || fail "S772/d — exit $status, expected 4: $out"
[ "$(link2_patches)" -eq 2 ] || fail "S772/d — expected exactly two PATCHes, got $(link2_patches)"
link2_patch_sent 2 "$SANDBOX/original" || fail "S772/d — the second PATCH did not send the original"
before="$(link2_read_before_patch 2)"
[ "$before" -ge 4 ] \
  || fail "S772/d — the call just before the restore PATCH is not a successful issue read (read $before; read 3 failed)"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S772/d — the body held at the end is not the original"
assert_contains "S772/d — says restored" "restored" "$out"
assert_contains "S772/d — routes to Product" "route=Product" "$out"

test_done
