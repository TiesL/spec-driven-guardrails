#!/usr/bin/env bash
# S1001 — the clause is found in step 4 of all four copies and the checks look only there (#763 AC1, AC2, AC4 scope)
# Covers: F55
#
# Seam: test/fixtures/wf763.py. The clause is the sentences step 4 gained
# beyond a13fa84; each of policy/WORKFLOW.md, WORKFLOW.md,
# adapters/codex/AGENTS.md and the root AGENTS.md has one in the merge-approval
# step, and the four are the same text. Controls: a D6 or ./check elsewhere in
# the file (another step, another paragraph) is not the clause's and raises
# nothing; the same text in step 5 instead of step 4 is not a clause.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real locate S1001
ref=""
for f in $WF763_FILES; do
  c="$(wf763 clause "$TEST_REPO_ROOT/$f" 2>/dev/null)"
  [ -n "$c" ] || continue
  [ -n "$ref" ] || ref="$c"
  [ "$c" = "$ref" ] || fail "S1001 — $f carries a different clause than the first copy"
done

wf763_good S1001
wf763_positive locate S1001
# D6 and ./check in another paragraph: not the clause's.
wf763 append "$SANDBOX/good.md" 'Elsewhere: D6 runs ./check --no-tests (the whole-file stamp gate).' > "$SANDBOX/else.md"
for g in forbid ac2 terms; do
  p="$(wf763 check "$g" "$SANDBOX/else.md")"
  [ -z "$p" ] || fail "S1001/neg-scope-$g — a D6 outside step 4 was read as the clause: $p"
done
[ "$(wf763 clause "$SANDBOX/else.md")" = "$WF763_SAMPLE" ] || fail "S1001/neg-scope — the clause changed when a paragraph was appended"
# The sample's sentences planted in step 5 (no step 4 clause) are not a clause.
wf763 plant "$WF763_SRC" "" > "$SANDBOX/noclause.md"
python3 -I - "$SANDBOX/noclause.md" "$WF763_SAMPLE" > "$SANDBOX/step5.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read().split("\n")
out = []
for ln in t:
    out.append(ln)
    if ln.startswith("5. "):
        out[-1] = ln + " " + sys.argv[2]
print("\n".join(out), end="")
PY
grep -q '^no clause' <<<"$(wf763 check locate "$SANDBOX/step5.md")" || fail "S1001/neg-step5 — a clause in step 5 was found in step 4"

test_done
