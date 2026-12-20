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
# G5's tool path as P7 and P9 checks (A107 addendum 5 amendment 11 note 8 U2,
# Review round 2 on PR #1111): five arms after the P5 arms, each a live
# preflight the runner computes itself for both runtimes (provider CONNECTs end
# at a loopback listener; no synthetic `preflight` ledger entry), in both stream
# formats (Claude: a Read tool_use with an id and its tool_result by
# tool_use_id; Codex: a command_execution with an exit code). U2 (a) the denied
# read fails with no tagged denial of it in the records: P7 shown, P9 not-shown,
# and `run` refuses preflight-not-shown before any run-start or launch; (b) the
# denied read succeeds: P7 not-shown; (c) no read is made: P7 not-shown; (d) the
# grader-tool-path and codex-tool-path sessions never launch: their P7 and P9
# are not-shown and their per-profile checks in `<runtime>-checks.json` are
# false; (e) the control: both reads as expected and the denial recorded, P7 and
# P9 shown, and `run` passes the gate where the host shows every other item.
# Red on 9c66599: (a)-(d) print P7 and P9 shown whatever the reads were, no
# `<profile>-tool-path` check exists in any `<runtime>-checks.json`, and (a)'s
# preflight exits 0 and its `run` is admitted (a run-start entry); (e)'s printed
# lines and its gate half are green there, its checks files are not. The stand-in
# reads each path of the prompt without the full stop that ends the sentence, so
# the denied read is a read of the real denied file.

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
