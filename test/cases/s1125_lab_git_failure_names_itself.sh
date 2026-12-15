#!/usr/bin/env bash
# S1125-S1129 — the MRR lab's git failures name themselves: the Stop shows the full command, directory, exit code and redacted, bounded stderr on one line (S1125-S1127); a failing clone is tried once (S1128); success and ok=False callers are unchanged (S1129) (#1075 AC1, AC2, AC4; A112 D1, D5)
# Covers: F74
#
# Seam: the REAL_GIT module attribute of test/fixtures/merge-risk-run-1035/
# matrix.py (A112 D1, Seam): test/fixtures/merge-risk-run-1035/lab_git_failure.py
# loads matrix.py as a module, assigns REAL_GIT an executable stand-in that
# fails chosen git commands and logs every call, and drives git() and
# Lab.setup(). It reads the Stop text, the returned process and the stand-in's
# call log; it runs no scenario of the matrix and no case of the suite.
# The case name carries no "mrr" fragment on purpose: the stress run of A112 D2
# selects the 15 MRR cases with `./test/run.sh mrr`, and this case is not one.
# Red on 841bfb0: S1125, S1126 and S1127 are red, because git() raises
# "setup: git <subcommand> exited <rc>" and drops the directory, the stderr
# and every argument but the first (A112 Problem). S1128 and S1129 are green
# there by design: they hold what must not change (one clone, no retry; the
# return of a succeeding or ok=False call; the lab's own Stop text).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lab_git_failure.py")"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1125 — the checks exited $status without naming a problem"
sandbox_destroy
test_done
