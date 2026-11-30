#!/usr/bin/env bash
# S760 — Non-token Covers pieces get one warning line per issue, never count as coverage and never block
# Covers: F13
#
# #767, AC7, A71 Module 3. Seam: scenario-gate.sh <project_dir> <pr>
# (Gate Interface), stdout and stderr read separately.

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
link2_state
link2_pr 12 main
printf '### S1 — one\n\n### S382 — range-named\n' > "$FAKE_LINK2/ts-main.md"
printf '### S1 — one\n\n### S382 — range-named\n' > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
link2_issues \
  31 '## Related
**Covers:** F13, S382-S395, reserved S534-S548' \
  32 '**Covers:** none' \
  33 '**Covers:** S1, first prose
text
**Covers:** S382 (later)'

out="$(PATH="$fakebin:$PATH" "$gate" "$project" 12 2>"$SANDBOX/err")"; status=$?
err="$(cat "$SANDBOX/err")"
[ "$status" -eq 0 ] || fail "S760 — exit $status, expected 0"
for n in 31 32 33; do
  [ "$(grep -c "#$n " <<<"$err")" -eq 1 ] || fail "S760 — not exactly one warning line for #$n: [$err]"
done
assert_contains "S760 — #31 names both pieces in body order" \
  '#31 **Covers:** pieces that are not tokens count as no coverage: "S382-S395"; "reserved S534-S548"' "$err"
assert_contains "S760 — #32 names none" '#32 **Covers:** pieces that are not tokens count as no coverage: "none"' "$err"
assert_contains "S760 — #33 names both lines' pieces in body order" \
  '#33 **Covers:** pieces that are not tokens count as no coverage: "first prose"; "S382 (later)"' "$err"
case "$err" in *'"F13"'*|*'"S1"'*) fail "S760 — a warning names a token piece: [$err]" ;; esac
[ "$out" = 'link2-pre-existing: S382 is covered by no issue (link 2)' ] \
  || fail "S760 — stdout is not exactly the S382 pre-existing line (a range counted as coverage, or warning text on stdout): [$out]"

test_done
