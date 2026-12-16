#!/usr/bin/env bash
# S1152 — every kept session keeps its captured stream as stream.jsonl, scanned and in its file map, with an availability entry per probe; a stream past 64 MiB keeps its head only, and no byte past the cap is stored in any form while its final event is still parsed (#1096 AC4; A107 addendum 5 amendment 11 B5, B9, note 1 C3)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations to grade) with the
# offline Adapter and the offline session's `stream_bytes` and `stream_lines`,
# the run branch's ledger and attempt records, as
# test/fixtures/merge-risk-run-1035/seam.md sections 3 and 6 propose; driven
# by test/fixtures/merge-risk-run-1035/matrix.py s1152.
# Red on 3e9098d: no session keeps a stream.jsonl, no availability entry is
# written, and the attempt record has no stream block.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1152)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1152 — the matrix exited $status without naming a problem"
test_done
