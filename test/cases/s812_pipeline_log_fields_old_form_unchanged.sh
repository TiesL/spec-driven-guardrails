#!/usr/bin/env bash
# S812 — a log in the old agent=<id> model=<m> form prints byte-identical output to the base, and the change touches nothing under skills/ or lib/ (#803 AC5; A73)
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

BASE=5466525
GOLDEN_SHA=9d150ab3ee444684d8fe24764455e25b2b93e8bae0baf28fd37830df7a3dea49

run "$H
- Test agent=a-ok model=claude-opus-5-5 continued=no rule=OR13 tokens=57k tools=7
- Test agent=a-nocont model=claude-opus-5-5 rule=OR13 tokens=90k tools=40
- Test agent=a-norule model=claude-opus-5-5 continued=maybe tokens=90k tools=40
- Test agent=a-nosize model=claude-opus-5-5 continued=no rule=OR13
- Implementation agent=a-big model=claude-opus-5-5 continued=no rule=OR13 tokens=310k tools=120
- Implementation agent=a-cleared model=claude-opus-5-5 continued=no rule=OR13 tokens=2m tools=3 reason=\"long spec\"
- ran ./check on branch: 276 passed, 0 failed (OR46 a)"
[ "$st" = 0 ] || fail "S812 — exit $st"
got="$(printf '%s\n' "$out" | shasum -a 256 | cut -d' ' -f1)"
[ "$got" = "$GOLDEN_SHA" ] || fail "S812 — stdout differs from the golden bytes: $out"
grep -q 'no dispatch line recognised' <<<"$out" && fail "S812 — no-dispatch line printed for a log with dispatch lines"

# Change set: nothing under skills/ or lib/ (skipped when the base is not in this clone).
if git -C "$TEST_REPO_ROOT" rev-parse -q --verify "$BASE^{commit}" >/dev/null 2>&1; then
  if git -C "$TEST_REPO_ROOT" diff --name-only "$BASE" HEAD 2>/dev/null | grep -qE '^(skills|lib)/'; then
    fail "S812 — the change set touches skills/ or lib/"
  fi
fi

test_done
