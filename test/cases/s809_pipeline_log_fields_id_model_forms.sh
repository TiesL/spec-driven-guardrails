#!/usr/bin/env bash
# S809 — pipeline-log-fields.sh reads every agent-id form and model form, binds an id line, and ignores prose and resource-line ids (#803 AC1, AC2; A73)
# Covers: F38
#
# Seam: `pipeline-log-fields.sh <issue>` against a fake `gh` on PATH serving a
# fixture Pipeline log body (the S319 pattern, no network). Observed: stdout,
# stderr and exit status.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

SCRIPT="$TEST_REPO_ROOT/pipeline-log-fields.sh"
[ -x "$SCRIPT" ] || { fail "pipeline-log-fields.sh is missing or not executable"; test_done; }
sandbox_create
trap sandbox_destroy EXIT

mkdir -p "$SANDBOX/bin"
cat > "$SANDBOX/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$FAKE_GH_LOG"
[ "${FAKE_GH_MODE:-ok}" = fail ] && { echo "gh: boom" >&2; exit 1; }
[ -f "$FAKE_GH_BODY" ] && cat "$FAKE_GH_BODY"
exit 0
GH
chmod +x "$SANDBOX/bin/gh"
export FAKE_GH_LOG="$SANDBOX/gh-calls" FAKE_GH_BODY="$SANDBOX/body"

# run <body or ''> [mode]: sets out (stdout) and st
run() {
  if [ -n "${1:-}" ]; then printf '%s\n' "$1" > "$FAKE_GH_BODY"; else rm -f "$FAKE_GH_BODY"; fi
  out="$(PATH="$SANDBOX/bin:$PATH" FAKE_GH_MODE="${2:-ok}" "$SCRIPT" 803 2>"$SANDBOX/err")"
  st=$?
}
H='Pipeline log'

# Six pair fixtures: id form x model form, one missing continued each.
idf=("agent=ab12cd34ef" "agent id ab12cd34ef" "agent ab12cd34ef")
modf=("model=claude-sonnet-5-5" "(model claude-sonnet-5-5; floor: opus)")
for i in 0 1 2; do for m in 0 1; do
  run "$H
- Implementation ${idf[$i]} ${modf[$m]} rule=OR13 tokens=1k tools=1"
  [ "$st" = 0 ] || fail "S809/pair-$i$m — exit $st"
  [ "$out" = "line 2 (agent=ab12cd34ef): missing continued" ] || fail "S809/pair-$i$m — expected one missing-continued line for ab12cd34ef: $out"
done; done

D='- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=1'
DNC='- Test model=claude-opus-5-5 rule=OR13 tokens=1k tools=1'

# (iv) an id line binds to the dispatch line above
run "$H
$DNC
agent id ab12cd34ef (for the dispatch line above)"
[ "$out" = "line 2 (agent=ab12cd34ef): missing continued" ] || fail "S809/iv — $out"

# (v) two id-less lines, id after B: binds to B only
run "$H
$DNC
- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=1 (B)
agent id ab12cd34ef"
[ "$out" = "line 2 (agent unknown): missing continued" ] || fail "S809/v-A — $out"
run "$H
- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=1
$DNC
agent id ab12cd34ef"
[ "$out" = "line 3 (agent=ab12cd34ef): missing continued" ] || fail "S809/v-B — $out"

# (vi) an id line never rebinds a line that has an id
run "$H
- Test agent=zy98xw76vu model=claude-opus-5-5 rule=OR13 tokens=1k tools=1
agent id ab12cd34ef
$D"
[ "$out" = "line 2 (agent=zy98xw76vu): missing continued" ] || fail "S809/vi — $out"

# (vii) no id anywhere
run "$H
$DNC"
[ "$out" = "line 2 (agent unknown): missing continued" ] || fail "S809/vii — $out"

# (viii) prose agent words
run "$H
- Test model=claude-opus-5-5 rule=OR13 tokens=1k tools=1 agent for the Test stage, agent covers the cases
the agent id was lost"
[ "$out" = "line 2 (agent unknown): missing continued" ] || fail "S809/viii — $out"

# (ix) subagent is not agent
run "$H
- Test subagent ab12cd34ef model=claude-opus-5-5 rule=OR13 tokens=1k tools=1"
[ "$out" = "line 2 (agent unknown): missing continued" ] || fail "S809/ix — $out"

# (x) a resource: line never binds and its reason does not clear
BIG='- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=120'
RS='resource: kind=scratch path=/tmp/x session=S-1 agent=zy98xw76vu reason="x"'
for pre in "" "- "; do
  run "$H
$BIG
$pre$RS"
  [ "$out" = "line 2 (agent unknown): reported size over the limit without a reason" ] || fail "S809/x[$pre] — $out"
done

# (xi) agent=<id> on a model-less non-resource line binds nothing
run "$H
$BIG
- Note agent=zy98xw76vu done"
[ "$out" = "line 2 (agent unknown): reported size over the limit without a reason" ] || fail "S809/xi — $out"
[ "$st" = 0 ] || fail "S809/xi — exit $st"


# (xii) an id line never binds across an intervening dispatch line
run "$H
- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=200000 tools=1
- Test agent=zy98xw76vu model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=1
agent id Zzzzzzzz9 reason=big"
[ "$out" = "line 2 (agent unknown): reported size over the limit without a reason" ] || fail "S809/xii — $out"
[ "$st" = 0 ] || fail "S809/xii — exit $st"

test_done
