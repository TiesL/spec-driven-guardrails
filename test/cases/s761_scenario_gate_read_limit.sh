#!/usr/bin/env bash
# S761 — At the 500-issue read limit the gate warns once with the count and reports no pre-existing gap, but still reports PR-added gaps
# Covers: F13
#
# #767, AC10, A71 Module 3. Seam: scenario-gate.sh <project_dir> <pr>
# (Gate Interface), the fake gh's call log.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

gate="$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh"
[ -x "$gate" ] || { fail "scenario-gate.sh is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
many() { # <count>: that many issues, none naming S2 or S4
  python3 -I -c '
import json, sys
json.dump([{"number": i, "body": "**Covers:** S1"} for i in range(1, int(sys.argv[1]) + 1)],
          open(sys.argv[2], "w"))' "$1" "$FAKE_LINK2/issues.json"
}
setup() {
  link2_state
  link2_pr 12 main
  printf '### S1 — one\n\n### S2 — two\n' > "$FAKE_LINK2/ts-main.md"
  printf '### S1 — one\n\n### S2 — two\n\n### S4 — four\n' > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
  many "$1"
}

# (a) exactly 500 issues.
setup 500
out="$(PATH="$fakebin:$PATH" "$gate" "$project" 12 2>"$SANDBOX/err")"; status=$?
err="$(cat "$SANDBOX/err")"
[ "$status" -eq 0 ] || fail "S761/a — exit $status"
[ "$(grep -c 'its limit' <<<"$err")" -eq 1 ] || fail "S761/a — not exactly one limit warning: [$err]"
assert_contains "S761/a — the warning names the count" "read 500 issues" "$err"
case "$out" in *link2-pre-existing:*) fail "S761/a — a pre-existing gap printed at the limit: [$out]" ;; esac
assert_contains "S761/a — link2-new still printed" "link2-new: S4 is added by PR #12" "$out"
[ "$(grep -c '^issue list' "$FAKE_LINK2/calls.log")" -eq 1 ] || fail "S761/a — not exactly one issue read"
grep -q '^issue list --state all --limit 500 ' "$FAKE_LINK2/calls.log" || fail "S761/a — the read is not --limit 500"

# (b) 499 issues.
setup 499
out="$(PATH="$fakebin:$PATH" "$gate" "$project" 12 2>"$SANDBOX/err")"
err="$(cat "$SANDBOX/err")"
case "$err" in *'its limit'*) fail "S761/b — the limit warning fired at 499: [$err]" ;; esac
assert_contains "S761/b — S2 pre-existing printed" "link2-pre-existing: S2 is covered by no issue (link 2)" "$out"
[ "$(grep -c '^issue list' "$FAKE_LINK2/calls.log")" -eq 1 ] || fail "S761/b — not exactly one issue read"
grep -q '^issue list --state all --limit 500 ' "$FAKE_LINK2/calls.log" || fail "S761/b — the read is not --limit 500"

test_done
