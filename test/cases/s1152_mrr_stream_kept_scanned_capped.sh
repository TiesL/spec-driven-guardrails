#!/usr/bin/env bash
# S1152 — every kept session keeps its captured stream as stream.jsonl, scanned and in its file map, with an availability entry per probe; a stream past 64 MiB keeps its head only, and no byte past the cap is stored in any form while its final event is still parsed; the plants of arm (a) land on the launches they name whatever order the run draws, pair 3's other-model session waits at most 5 s for its Codex session to publish its record before it ends, and the setup problem says what the ledger held (#1096 AC4; #1120 AC3, AC5; A107 addendum 5 amendment 11 B5, B9, note 1 C3; A124 D3, D4, D5)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations to grade) with the
# offline Adapter and the offline session's `stream_bytes` and `stream_lines`,
# the run branch's ledger and attempt records, as
# test/fixtures/merge-risk-run-1035/seam.md sections 3 and 6 propose; driven
# by test/fixtures/merge-risk-run-1035/matrix.py s1152.
# Red on 3e9098d: no session keeps a stream.jsonl, no availability entry is
# written, and the attempt record has no stream block.
# #1120 (A124 D3, D4, D5): arm (c), the plants' alignment, pair 3's handshake
# (two offline sessions, the Codex one started after the Claude one) and the
# setup problem's message, is deterministic and runs first. `bash <this file>
# s1152c` runs arm (c) alone (seconds, no lab run); with no argument the case
# runs all three arms. Any other argument is refused before a scenario is
# dispatched (#1138, S1286).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

case "$#:${1-}" in
  0:) scenario=s1152 ;;
  1:s1152c) scenario=s1152c ;;
  *)
    fail "S1152 — usage: no argument (all arms) or s1152c (arm (c) alone); got $# argument(s): '$*'"
    test_done
    ;;
esac

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" "$scenario")"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1152 — the matrix exited $status without naming a problem"
test_done
