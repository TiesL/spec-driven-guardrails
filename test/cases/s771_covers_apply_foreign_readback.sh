#!/usr/bin/env bash
# S771 — A third body after the write is kept on the issue and in a named file; no further write; exit 7 routes to Product
# Covers: F13
#
# #780, AC1, AC2, AC4, A71 addendum 2 step 2. Seam: covers-apply.sh (Apply
# Interface) with the S770 fake gh; the planned write lands in full, then a
# third party saves a body just before the read-back (read 3) via
# edit-before-read-3.body. Expected bodies are fixed bytes here.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S771 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
export TMPDIR="$SANDBOX/tmp"

printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13\n' > "$SANDBOX/original"
mkdir -p "$SANDBOX/third"
printf '## Description\nRewritten by a maintainer.\n\n## Related\n**Covers:** F13\n' > "$SANDBOX/third/a"
printf '## Description\nSee S8.\n\n## Related\n**Covers:** F13, S1, S2b\n' > "$SANDBOX/third/b"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1, S2b\n\n' > "$SANDBOX/third/c"
: > "$SANDBOX/third/d"

for c in a b c d; do
  rm -rf "$TMPDIR"
  mkdir -p "$TMPDIR"
  link2_state
  cp "$SANDBOX/original" "$FAKE_LINK2/issue-767.body"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
  cp "$SANDBOX/third/$c" "$FAKE_LINK2/edit-before-read-3.body"

  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" 767 555 2>&1)"
  status=$?

  [ "$status" -eq 7 ] || fail "S771/$c — exit $status, expected 7: $out"
  [ "$(link2_patches)" -eq 1 ] || fail "S771/$c — expected exactly one PATCH (the planned write), got $(link2_patches)"
  cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/third/$c" \
    || fail "S771/$c — the body held at the end is not the third party's body"
  assert_contains "S771/$c — says a concurrent edit was detected" "concurrent edit detected" "$out"
  assert_contains "S771/$c — says the issue still holds that body" "the issue still holds that body" "$out"
  assert_contains "S771/$c — says QA's line may or may not be present" "**Covers:** line may or may not be in it" "$out"
  assert_contains "S771/$c — routes to Product" "route=Product" "$out"
  case "$out" in *restored*) fail "S771/$c — the output says restored: $out" ;; esac
  copy="$(printf '%s\n' "$out" | sed -n 's/.*a copy is saved in: \([^;]*\);.*/\1/p' | head -n 1)"
  [ -n "$copy" ] && [ -f "$copy" ] || fail "S771/$c — no file named, or it does not exist: '$copy'"
  [ -z "$copy" ] || cmp -s "$copy" "$SANDBOX/third/$c" || fail "S771/$c — the named file is not the third party's body"
  left="$(find "$TMPDIR" -name 'covers-apply-767-original.*' 2>/dev/null)"
  [ -z "$left" ] || fail "S771/$c — a saved original is left in \$TMPDIR: $left"
done

test_done
