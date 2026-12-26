#!/usr/bin/env bash
# S1279 — shellcheck parses check-commit and reports nothing, and check-commit still runs the fast check (#1121 AC1-AC3).
# Covers: F17
# Seam: `shellcheck -s bash -x check-commit`, the command ./check's shellcheck step runs per script; a copy of
# check-commit next to a recording `check`.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

if command -v shellcheck >/dev/null 2>&1; then
  out="$(cd "$TEST_REPO_ROOT" && shellcheck -s bash -x check-commit 2>&1)"
  st=$?
  { [ "$st" = 0 ] && [ -z "$out" ]; } \
    || fail "S1279/shellcheck-clean — shellcheck exited $st on check-commit: $(printf '%s' "$out" | grep -E 'SC[0-9]+' | head -n 3 | tr '\n' ' ')"
else
  echo "    note: shellcheck not installed — the shellcheck assertion is skipped" >&2
fi

mkdir -p "$SANDBOX/cc"
cp "$TEST_REPO_ROOT/check-commit" "$SANDBOX/cc/check-commit"
cat >"$SANDBOX/cc/check" <<'STUB'
#!/usr/bin/env bash
printf 'args=%s skip=%s\n' "$*" "${CHECK_SKIP_SHELLCHECK:-}" >"$(dirname "$0")/called"
exit 7
STUB
chmod +x "$SANDBOX/cc/check" "$SANDBOX/cc/check-commit"
"$SANDBOX/cc/check-commit"
st=$?
[ "$st" = 7 ] || fail "S1279/exit-status — check-commit exited $st, not the status 7 of ./check"
got="$(cat "$SANDBOX/cc/called" 2>/dev/null)"
[ "$got" = "args=--no-tests --allow-pending skip=1" ] \
  || fail "S1279/invocation — check-commit ran ./check as '$got'"

test_done
