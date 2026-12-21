#!/usr/bin/env bash
# S1160 — each live preflight session keeps its raw stream as stream.jsonl, scanned and in a ledger file map; a store value in it is withheld and stops the operation; a stream past 64 MiB keeps its head only while its final event is still parsed (#1063 AC9; A107 addendum 5 amendment 11 B9)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run preflight through main, loaded as a
# module in a child without network beyond loopback, with stand-in runtimes
# that emit a marker, the session's own token, or 70 MiB of padding; as
# test/fixtures/merge-risk-run-1035/seam.md sections 6 and 8 propose; driven
# by test/fixtures/merge-risk-run-1035/live_1063.py s1160.
# macOS with /usr/bin/sandbox-exec only; elsewhere a note and a pass.
# Host gate (S1161; note 7, Decision 137): every arm below is gated. The harness
# prints `import sha256=<digest>`; the arms run only where that digest is
# reviewed. On a GitHub-hosted runner with another digest the hosted refusal arm
# runs instead and logs the digest and the bytes; on any other host with another
# digest the case fails.
# Red on de2023f: a live preflight refuses live-adapter-unbuilt and keeps no
# session.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1160)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1160 — the live harness exited $status without naming a problem"
test_done
