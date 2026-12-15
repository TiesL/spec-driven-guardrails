#!/usr/bin/env bash
# S1136 — the lab's commit in src starts no background git maintenance, so no detached process can write into src while the next lab command copies it (#1075 AC5; A112 addendum 1, H7, F1)
# Covers: F74
#
# Seam: the REAL_GIT module attribute of test/fixtures/merge-risk-run-1035/
# matrix.py (A112 D1, Seam), a third adapter after the failing stand-in of
# S1125-S1129: test/fixtures/merge-risk-run-1035/lab_src_no_maintenance.py
# loads matrix.py as a module, assigns REAL_GIT a pass-through that turns on
# git's trace2 event log and runs the real git, points the module's ROOT at a
# scratch checkout (full history, one untracked file), runs Lab.setup() and
# reads the trace. It asserts the spawn (a `maintenance`, `gc` or `commit-graph`
# process of the lab's src), never the timing race and never the text of a
# configuration key. It runs no scenario of the matrix and no case of the suite.
# The case name carries no "mrr" fragment on purpose: the stress run of A112 D2
# selects the 15 MRR cases with `./test/run.sh mrr`, and this case is not one.
# Red on 3ca2039: the lab's `git commit -m 'lab: this working tree'` in src
# starts `git maintenance run --auto --quiet --detach`, whether or not the
# checkout has a commit-graph. Green when src is created with auto-maintenance
# off (F1). A control in the same run commits in a fresh repository with default
# configuration: if that starts no maintenance, this git has no such cause and
# the case reports "not applicable" and passes.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lab_src_no_maintenance.py")"
status=$?
while IFS= read -r line; do
  case "$line" in
    "") ;;
    "NOT-APPLICABLE "*) echo "    $line" ;;
    *) fail "$line" ;;
  esac
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1136 — the check exited $status without naming a problem"
sandbox_destroy
test_done
