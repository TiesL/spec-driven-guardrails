#!/usr/bin/env bash
# S1159 — the live preflight starts every item not-shown and shows each only by its evidence under preflight/p<k>/; where no contained session can start every probe item stays not-shown with a closed code and run refuses; an offline manifest records the offline runtimes (#1063 AC6; A107 addendum 5 amendment 11 B6)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run preflight and run through main, loaded
# as a module in a child without network beyond loopback (so P3 cannot be
# shown), with stand-in runtimes first on the runner's PATH; plan with the
# offline Adapter for the manifest; as
# test/fixtures/merge-risk-run-1035/seam.md sections 4, 6 and 8 propose;
# driven by test/fixtures/merge-risk-run-1035/live_1063.py s1159.
# Arms (a) and (d) run on every host; (b) and (c) need macOS with
# /usr/bin/sandbox-exec, and elsewhere print a note.
# Host gate (S1161; note 7, Decision 137): the arms (b) and (c) and the
# admission and import arms after them are gated. The harness prints
# `import sha256=<digest>`; they run only where that digest is reviewed. On a
# GitHub-hosted runner with another digest the hosted refusal arm runs instead
# and logs the digest and the bytes; on any other host with another digest the
# case fails. The unlisted-import and import-drift arms change the import bytes
# the runner reads and expect its refusal, so the gate's skew control exempts them.
# Red on de2023f: the offline manifest has no runtimes, and a live preflight
# refuses live-adapter-unbuilt instead of reporting each item.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/live_1063.py" s1159)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1159 — the live harness exited $status without naming a problem"
test_done
