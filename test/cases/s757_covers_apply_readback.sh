#!/usr/bin/env bash
# S757 — A failed read-back restores the original and exits 4; a failed restore exits 5 and saves the original; other failures write nothing
# Covers: F13
#
# #767, AC3, A71 Module 4. Seam: covers-apply.sh (Apply Interface) with a
# fake gh scripted per read (reads count from 1: the first read, the
# re-read just before the write, the read-back, the restore's read-back).
#
# Live probe (A71 [U] item), 2026-11-29, scratch issue
# https://github.com/TiesL/spec-driven-guardrails/issues/772 (closed):
# PATCH /issues/<n> with a JSON body, then GET /issues/<n>, kept the body
# byte-unchanged in all five cases tried (CRLF and LF, each with and without
# a final newline, and LF with three trailing newlines). GitHub's REST read
# makes no trailing-newline change, so the script tolerates no difference:
# every read-back difference is case (a).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

script="$TEST_REPO_ROOT/covers-apply.sh"
[ -x "$script" ] || { fail "S757 — covers-apply.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
export TMPDIR="$SANDBOX/tmp"
mkdir -p "$TMPDIR"

setup() {
  link2_state
  printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13\n' > "$FAKE_LINK2/issue-767.body"
  cp "$FAKE_LINK2/issue-767.body" "$SANDBOX/original"
  link2_qa_comment "$SANDBOX/comment.md"
  link2_comment 555 767 "$SANDBOX/comment.md"
}
run_apply() {
  out="$(cd "$project" && PATH="$fakebin:$PATH" "$script" "$@" 2>&1)"
  status=$?
}

# (a) the read-back differs in one byte outside the Covers line: restored.
setup
printf '## Description\nSee S8.\n\n## Related\n**Covers:** F13, S1, S2b\n' > "$FAKE_LINK2/issue-read-3.body"
run_apply 767 555
[ "$status" -eq 4 ] || fail "S757/a — exit $status, expected 4: $out"
assert_contains "S757/a — says restored" "restored" "$out"
assert_contains "S757/a — routes to Product" "route=Product" "$out"
[ "$(link2_patches)" -eq 2 ] || fail "S757/a — expected two PATCHes (write, restore), got $(link2_patches)"
python3 -I -c '
import json, sys
sent = json.load(open(sys.argv[1]))["body"].encode()
sys.exit(0 if sent == open(sys.argv[2], "rb").read() else 1)' "$FAKE_LINK2/patch-2.json" "$SANDBOX/original" \
  || fail "S757/a — the second PATCH did not send the original body back"
cmp -s "$FAKE_LINK2/issue-767.body" "$SANDBOX/original" || fail "S757/a — the body held at the end is not the original"

# (b) as (a), and the restoring PATCH fails: exit 5, the original saved.
setup
printf '## Description\nSee S8.\n\n## Related\n**Covers:** F13, S1, S2b\n' > "$FAKE_LINK2/issue-read-3.body"
: > "$FAKE_LINK2/fail-patch-2"
run_apply 767 555
[ "$status" -eq 5 ] || fail "S757/b — exit $status, expected 5: $out"
assert_contains "S757/b — says partially edited" "partially edited" "$out"
saved="$(printf '%s\n' "$out" | sed -n 's/.*saved in: //p' | head -n 1)"
[ -n "$saved" ] && [ -f "$saved" ] || fail "S757/b — no saved file named, or it does not exist: '$saved'"
[ -z "$saved" ] || cmp -s "$saved" "$SANDBOX/original" || fail "S757/b — the saved file is not the original body"

# (c) the first issue read fails: exit 3, no PATCH.
setup
: > "$FAKE_LINK2/fail-issue-read-1"
run_apply 767 555
[ "$status" -eq 3 ] || fail "S757/c — exit $status, expected 3: $out"
[ "$(link2_patches)" -eq 0 ] || fail "S757/c — a PATCH was made"

# (d) the re-read before the write differs (concurrent edit): exit 6.
setup
printf '## Description\nEdited by someone else.\n\n## Related\n**Covers:** F13\n' > "$FAKE_LINK2/issue-read-2.body"
run_apply 767 555
case "$status" in 0|4|5) fail "S757/d — exit $status, expected non-zero and neither 4 nor 5: $out" ;; esac
[ "$status" -eq 6 ] || fail "S757/d — exit $status, expected 6 (A71): $out"
assert_contains "S757/d — names the concurrent change" "changed since it was read" "$out"
[ "$(link2_patches)" -eq 0 ] || fail "S757/d — a PATCH was made"

# (e) wrong argument count: exit 2, usage, no gh call.
setup
run_apply 767
[ "$status" -eq 2 ] || fail "S757/e — one argument: exit $status, expected 2"
assert_contains "S757/e — usage" "usage: covers-apply.sh" "$out"
run_apply 767 555 extra
[ "$status" -eq 2 ] || fail "S757/e — three arguments: exit $status, expected 2"
[ ! -s "$FAKE_LINK2/calls.log" ] || fail "S757/e — gh was called: $(cat "$FAKE_LINK2/calls.log")"

# And: a single trailing-newline difference is not tolerated (the probe
# above shows GitHub makes none), so it is case (a).
setup
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1, S2b\n\n' > "$FAKE_LINK2/issue-read-3.body"
run_apply 767 555
[ "$status" -eq 4 ] || fail "S757/and — a trailing-newline difference passed as equal (exit $status): $out"

test_done
