#!/usr/bin/env bash
# S810 — pipeline-log-fields.sh prints a visible no-dispatch report on stdout when it recognised nothing, and still exits 0 (#803 AC3; A73, A33a)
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

NOD="no dispatch line recognised in the Pipeline log of issue 803: nothing was checked"
for body in "$H
- Test agent=a1 continued=no rule=OR13" \
            "$H
- ran ./check on branch: 276 passed, 0 failed (OR46 a)
some prose" \
            "$H"; do
  run "$body"
  [ "$st" = 0 ] || fail "S810/none — exit $st"
  [ "$out" = "$NOD" ] || fail "S810/none — expected exactly the no-dispatch line on stdout: $out"
done

run "$H
- Test agent=a-x model=claude-opus-5-5 continued=no tokens=1k tools=1"
[ "$out" = "line 2 (agent=a-x): missing rule" ] || fail "S810/iv — $out"
run "$H
- Test agent=a-x model=claude-opus-5-5 continued=no rule=OR13 tokens=1k tools=1"
[ -z "$out" ] || fail "S810/v — a complete line printed: $out"

run ""
[ "$st" = 0 ] || fail "S810/vi — exit $st"
grep -qi 'no Pipeline log' <<<"$err" || fail "S810/vi — expected the warning on stderr: $err"
grep -q 'no dispatch line recognised' <<<"$out$err" && fail "S810/vi — no-dispatch line printed for an unreadable log"
run "$H" fail
[ "$st" = 0 ] || fail "S810/vii — exit $st"
grep -qi 'could not read' <<<"$err" || fail "S810/vii — expected the warning on stderr: $err"
grep -q 'no dispatch line recognised' <<<"$out$err" && fail "S810/vii — no-dispatch line printed for a failing gh"

test_done
