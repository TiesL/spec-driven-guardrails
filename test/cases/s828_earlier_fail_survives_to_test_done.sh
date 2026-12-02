#!/usr/bin/env bash
# S828 — a fail before a later block still fails a case: S742 with a planted first-block failure exits non-zero, and no case re-sources test/lib.sh at top level (#825 AC1, AC3)
# Covers: F78
# shellcheck disable=SC2016,SC1091
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"
S742="$R/test/cases/s742_resource_core_unchanged_log_fields.sh"
LIBSRC='^(\.|source)[[:space:]].*[/"]lib\.sh'

echo "S828.1: S742 itself exits 0 on the committed tree (control)"
bash "$S742" >/dev/null 2>&1 || fail "S828.1 — S742 does not exit 0 on the committed tree"

echo "S828.2: a failure planted in S742's first block still makes it exit non-zero (AC1)"
# absolute lib path so the copy runs from the sandbox; plant right after R= (before any later block)
sed -e "s#\"\$(dirname \"\${BASH_SOURCE\[0\]}\")/../lib.sh\"#\"$R/test/lib.sh\"#" \
    -e '/^R="\$TEST_REPO_ROOT"/a\
fail "planted first-block failure"' "$S742" > "$SANDBOX/s742_planted.sh"
grep -q 'planted first-block failure' "$SANDBOX/s742_planted.sh" || fail "S828.2 control — the failure was not planted"
grep -q "$R/test/lib.sh" "$SANDBOX/s742_planted.sh" || fail "S828.2 control — the lib path was not rewritten"
bash "$SANDBOX/s742_planted.sh" >"$SANDBOX/planted.out" 2>&1; rc=$?
[ "$rc" != 0 ] || fail "S828.2 — S742 with a planted first-block failure exited 0 (a later block erased the failure counter)"

echo "S828.3: no case sources test/lib.sh at top level more than once (AC3)"
for f in "$R"/test/cases/*.sh; do
  n="$(grep -cE "$LIBSRC" "$f")"
  [ "$n" -le 1 ] || fail "S828.3 — $(basename "$f") sources lib.sh $n times at top level (a re-source resets the failure counter)"
done
printf '. "$R/test/lib.sh"\nfail x\n. "$R/test/lib.sh"\n' > "$SANDBOX/two.sh"
[ "$(grep -cE "$LIBSRC" "$SANDBOX/two.sh")" = 2 ] || fail "S828.3 control — the sweep misses a planted second top-level source"
printf 'bash -c ". \\"$R/test/lib.sh\\"; fail x"\n  . "$R/test/lib.sh"\n' > "$SANDBOX/sub.sh"
[ "$(grep -cE "$LIBSRC" "$SANDBOX/sub.sh")" = 0 ] || fail "S828.3 control — the sweep counts a subshell or indented source"

test_done
