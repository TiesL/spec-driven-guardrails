#!/usr/bin/env bash
# S1327 — The shared compose, apply, restore and controls of the freeze accept a synthetic chain over the base's bytes, refuse each mutant of it, and are themselves mutation-tested, so a link registered after a restart runs through tested code (#1028 AC5, AC14; A141 D6; A142 D2, D6)
# Covers: F115
#
# Seam: the loader test/fixtures/wip-706-substitutions.py, run in a private namespace by
# test/fixtures/freeze-synthetic-1028.py. The seam sets BASE_TABLE, AMENDMENT_CHAIN and TABLE in
# compose.__globals__ (the functions' live namespace; runpy.run_path returns a copy that cannot be patched) and
# runs compose, apply, restore and controls on a synthetic chain over the bytes of `git show <record base>:<path>`
# of each path of the loader's TABLE. No parameter is added to compose: the new code is the old code with its data
# removed. Red until the chain is reset: the loader's compose takes (path, through), and this case calls the end
# state, compose(path). The loader as A142 D2 shapes it, derived in memory, passes every arm and each mutant of its
# shared functions turns an arm red, so the red below is the loader's and not the arms'. Not asserted: the real
# pair files and the consumers' own loops, which are evidence at each restart.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
out="$(python3 -I "$R/test/fixtures/freeze-synthetic-1028.py" check "$R")" || {
  fail "S1327 — the seam could not run"
  test_done
}
if [ -n "$out" ]; then
  while IFS= read -r line; do fail "S1327 — $line"; done <<<"$out"
fi

test_done
