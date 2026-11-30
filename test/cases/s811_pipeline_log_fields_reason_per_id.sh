#!/usr/bin/env bash
# S811 — pipeline-log-fields.sh clears an over-limit report per agent id, whichever form carries the id (#803 AC4; A73)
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

# run <body or ''> [mode]: sets out (stdout), err (stderr), st
run() {
  if [ -n "${1:-}" ]; then printf '%s\n' "$1" > "$FAKE_GH_BODY"; else rm -f "$FAKE_GH_BODY"; fi
  out="$(PATH="$SANDBOX/bin:$PATH" FAKE_GH_MODE="${2:-ok}" "$SCRIPT" 803 2>"$SANDBOX/err")"
  st=$?
  err="$(cat "$SANDBOX/err")"
}
H='Pipeline log'

OV='- Test model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=1'
GONE="line 2 (agent=ab12cd34ef): reported size over the limit without a reason"

run "$H
- Test agent id ab12cd34ef model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=1
- note agent=ab12cd34ef reason=\"long\""
[ -z "$out" ] || fail "S811/i — $out"
run "$H
- Test agent=ab12cd34ef model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=120
- note agent ab12cd34ef reason=\"long\""
[ -z "$out" ] || fail "S811/ii — $out"
run "$H
$OV
agent id ab12cd34ef reason=\"long\""
[ -z "$out" ] || fail "S811/iii — $out"

for f in "agent=ab12cd34ef" "agent id ab12cd34ef" "agent ab12cd34ef"; do
  run "$H
- Test $f model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=1
- note agent=zy98xw76vu reason=\"other\""
  [ "$out" = "$GONE" ] || fail "S811/iv[$f] — $out"
done

run "$H
- Test agent=ab12cd34ef model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=1"
[ "$out" = "$GONE" ] || fail "S811/v — $out"
[ "$st" = 0 ] || fail "S811 — exit $st"

test_done
