#!/usr/bin/env bash
# S770 — Our own truncated write is restored after a re-read and exits 4; a failed restore exits 5 and saves the original; other failures write nothing
# Covers: F13
#
# #767, AC3, A71 Module 4; #780, AC3-AC5, A71 addendum 2. Seam:
# covers-apply.sh (Apply Interface) with the S770 fake gh (reads count from
# 1: the first read, the re-read just before the write, the read-back, the
# re-read before a restore, the restore's read-back). "Truncated" is the
# planned body cut right after `**Covers:** F13, S1` (`own`).
#
# Live probe (A71 [U] item), 2026-11-29, scratch issue
# https://github.com/TiesL/spec-driven-guardrails/issues/772 (closed):
# PATCH /issues/<n> with a JSON body, then GET /issues/<n>, kept the body
# byte-unchanged in all five cases tried (CRLF and LF, each with and without
# a final newline, and LF with three trailing newlines). GitHub's REST read
# makes no trailing-newline change, so the script tolerates no difference;
# a body that is neither planned, original nor own is S771.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S770 — covers-apply.sh is missing or not executable"; test_done; }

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
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" "$@" 2>&1)"
  status=$?
}

# (a) our first PATCH lands truncated: re-read, restore, exit 4.
setup
link2_truncate_patch 1 "$SANDBOX/truncated"
run_apply 767 555
[ "$status" -eq 4 ] || fail "S770/a — exit $status, expected 4: $out"
assert_contains "S770/a — says restored" "restored" "$out"
assert_contains "S770/a — routes to Product" "route=Product" "$out"
[ "$(link2_patches)" -eq 2 ] || fail "S770/a — expected two PATCHes (write, restore), got $(link2_patches)"
[ "$(link2_read_before_patch 2)" -eq 4 ] \
  || fail "S770/a — the call just before the restore PATCH is not an issue read after the read-back (read $(link2_read_before_patch 2), expected 4)"
link2_patch_sent 2 "$SANDBOX/original" || fail "S770/a — the second PATCH did not send the original body back"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S770/a — the body held at the end is not the original"

# (b) as (a), and the restoring PATCH fails: exit 5, the original saved.
setup
link2_truncate_patch 1 "$SANDBOX/truncated"
: > "$FAKE_LINK2/fail-patch-2"
run_apply 767 555
[ "$status" -eq 5 ] || fail "S770/b — exit $status, expected 5: $out"
assert_contains "S770/b — says partially edited" "partially edited" "$out"
saved="$(printf '%s\n' "$out" | sed -n 's/.*original body is saved in: //p' | head -n 1)"
[ -n "$saved" ] && [ -f "$saved" ] || fail "S770/b — no saved file named, or it does not exist: '$saved'"
[ -z "$saved" ] || cmp -s "$saved" "$SANDBOX/original" || fail "S770/b — the saved file is not the original body"

# (b2) as (a), and a third party saves a body just before the read that
# follows the restoring PATCH (read 5): exit 5, both bodies kept in files.
setup
link2_truncate_patch 1 "$SANDBOX/truncated"
cp "$SANDBOX/third" "$FAKE_LINK2/edit-before-read-5.body"
run_apply 767 555
[ "$status" -eq 5 ] || fail "S770/b2 — exit $status, expected 5 (not 4): $out"
saved="$(printf '%s\n' "$out" | sed -n 's/.*original body is saved in: //p' | head -n 1)"
if ! { [ -n "$saved" ] && [ -f "$saved" ] && cmp -s "$saved" "$SANDBOX/original"; }; then
  fail "S770/b2 — the saved original is not named, missing or differs: '$saved'"
fi
post="$(printf '%s\n' "$out" | sed -n 's/.*after the restore differs from the original; it is saved in: //p' | head -n 1)"
if ! { [ -n "$post" ] && [ -f "$post" ] && cmp -s "$post" "$SANDBOX/third"; }; then
  fail "S770/b2 — no file named for the third party's body, or it differs: '$post': $out"
fi

# (c) the first issue read fails: exit 3, no PATCH.
setup
: > "$FAKE_LINK2/fail-issue-read-1"
run_apply 767 555
[ "$status" -eq 3 ] || fail "S770/c — exit $status, expected 3: $out"
[ "$(link2_patches)" -eq 0 ] || fail "S770/c — a PATCH was made"

# (d) the re-read before the write differs (concurrent edit): exit 6.
setup
printf '## Description\nEdited by someone else.\n\n## Related\n**Covers:** F13\n' > "$FAKE_LINK2/issue-read-2.body"
run_apply 767 555
[ "$status" -eq 6 ] || fail "S770/d — exit $status, expected 6 (A71): $out"
assert_contains "S770/d — names the concurrent change" "changed since it was read" "$out"
[ "$(link2_patches)" -eq 0 ] || fail "S770/d — a PATCH was made"

# (e) wrong argument count: exit 2, usage, no gh call.
setup
run_apply 767
[ "$status" -eq 2 ] || fail "S770/e — one argument: exit $status, expected 2"
assert_contains "S770/e — usage" "usage: covers-apply.sh" "$out"
run_apply 767 555 extra
[ "$status" -eq 2 ] || fail "S770/e — three arguments: exit $status, expected 2"
[ ! -s "$FAKE_LINK2/calls.log" ] || fail "S770/e — gh was called: $(cat "$FAKE_LINK2/calls.log")"

# (f) the first PATCH fails and changes nothing: the read-back is the
# original, exit 3, exactly one PATCH, no restore.
setup
: > "$FAKE_LINK2/fail-patch-1"
run_apply 767 555
[ "$status" -eq 3 ] || fail "S770/f — exit $status, expected 3: $out"
[ "$(link2_patches)" -eq 1 ] || fail "S770/f — expected exactly one PATCH, got $(link2_patches)"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S770/f — the body held at the end is not the original"

test_done
