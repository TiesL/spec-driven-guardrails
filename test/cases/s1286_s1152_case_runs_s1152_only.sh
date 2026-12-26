#!/usr/bin/env bash
# S1286 — the S1152 case file runs S1152 only and refuses every other argument before it dispatches a scenario (#1138 AC1)
# Covers: F74
#
# Seam: the S1152 case file's arguments, exit status, output and its call to matrix.py. The case file runs from a
# scratch copy of the tree whose matrix.py only records its arguments, so no lab run happens, whatever the argument.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

name=s1152_mrr_stream_kept_scanned_capped.sh
T="$SANDBOX/tree"
mkdir -p "$T/test/cases" "$T/test/fixtures/merge-risk-run-1035" "$T/lib"
cp "$TEST_REPO_ROOT/test/cases/$name" "$T/test/cases/$name"
cp "$TEST_REPO_ROOT/test/lib.sh" "$T/test/lib.sh"
# lib.sh sources this file (A143 amendment 4); guarded so the copy holds before the file exists.
[ ! -f "$TEST_REPO_ROOT/test/remove-tree.sh" ] || cp "$TEST_REPO_ROOT/test/remove-tree.sh" "$T/test/remove-tree.sh"
cp "$TEST_REPO_ROOT/lib/git-env.sh" "$T/lib/git-env.sh"
cat >"$T/test/fixtures/merge-risk-run-1035/matrix.py" <<'PY'
import os, sys
with open(os.environ["S1286_CALLS"], "a", encoding="utf-8") as f:
    f.write(repr(sys.argv[1:]) + "\n")
PY

calls="$SANDBOX/calls"
out="" rc=0
run() { # args of the case file
  : >"$calls"
  out="$(S1286_CALLS="$calls" bash "$T/test/cases/$name" "$@" 2>&1)"
  rc=$?
}

run
[ "$rc" -eq 0 ] && [ "$(cat "$calls")" = "['s1152']" ] \
  || fail "S1286 no argument — expected exit 0 and one matrix call with s1152 (all arms), got rc=$rc calls='$(cat "$calls")' out='$out'"
run s1152c
[ "$rc" -eq 0 ] && [ "$(cat "$calls")" = "['s1152c']" ] \
  || fail "S1286 s1152c — expected exit 0 and one matrix call with s1152c (arm (c) alone), got rc=$rc calls='$(cat "$calls")' out='$out'"

refused() { # label, args
  local label="$1"
  shift
  run "$@"
  [ "$rc" -ne 0 ] || fail "S1286 refuse $label — expected a non-zero exit, got 0"
  [ ! -s "$calls" ] || fail "S1286 refuse $label — no scenario may be dispatched, but matrix.py was called with: $(cat "$calls")"
  grep -q 'S1152.*usage' <<<"$out" || fail "S1286 refuse $label — expected an S1152 usage problem, got: '$out'"
}
refused s1151 s1151
refused s1152 s1152
refused s1152a s1152a
refused s1197 s1197
refused unknown bogus
refused empty ''
refused two-arguments s1152c x

test_done
