#!/usr/bin/env bash
# S1007 — the D6 scan reads every D6 sentence and only those, in four identical copies (#903 AC8, AC9)
# Covers: F76
#
# Seam: test/fixtures/wf903.py. policy/WORKFLOW.md, WORKFLOW.md,
# adapters/codex/AGENTS.md and the root AGENTS.md carry the same D6 paragraph.
# Scope controls: a repo-only term in a paragraph without D6 raises nothing
# (the scan is not a file-wide grep); the same term in an appended sentence with
# D6 is reported (the scan reaches every D6 sentence); a file without a D6
# paragraph is reported, not passed.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

ref=""
for f in $WF903_FILES; do
  c="$(wf903 paragraph "$TEST_REPO_ROOT/$f" 2>/dev/null)"
  [ -n "$c" ] || { fail "S1007 — $f has no D6 paragraph"; continue; }
  [ -n "$ref" ] || ref="$c"
  [ "$c" = "$ref" ] || fail "S1007 — $f carries a different D6 paragraph than the first copy"
done
wf903_good S1007
for g in removed flag gloss noproject pipeline; do wf903_positive "$g" S1007; done
wf903 append "$SANDBOX/good.md" "Elsewhere: the whole-file stamp gate, the runner-generated stamp, fast-check adopters and ./check --no-tests." > "$SANDBOX/else.md"
for g in removed flag; do
  p="$(wf903 check "$g" "$SANDBOX/else.md")"
  [ -z "$p" ] || fail "S1007/neg-scope-$g — a repo-only term outside any D6 sentence was read as one: $p"
done
wf903 append "$SANDBOX/good.md" "Under D6 the whole-file stamp gate and ./check --no-tests apply." > "$SANDBOX/d6else.md"
wf903_expect S1007 "a D6 sentence elsewhere with a removed term" "removed term: whole-file stamp gate" "$SANDBOX/d6else.md" removed
wf903_expect S1007 "a D6 sentence elsewhere with the flag" "flag without its definition" "$SANDBOX/d6else.md" flag
grep -v "^- \*\*D6" "$SANDBOX/good.md" > "$SANDBOX/nopara.md"
wf903_expect S1007 "a file without a D6 paragraph" "no D6 paragraph" "$SANDBOX/nopara.md" removed

test_done
