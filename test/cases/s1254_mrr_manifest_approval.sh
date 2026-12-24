#!/usr/bin/env bash
# S1254 — `run` needs a current approval of exactly this manifest by the one approver the run was fetched
#         for: GPT-6.2 Astra xhigh, or the fallback chosen at `fetch` when Codex does not list that model; and
#         `approve` keeps no store value (#1035 AC1; A107 addendum 6 §3; Decision 203). `run` executes only a
#         stored manifest with the approved hash
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). `approve --record FILE`; `fetch
# --approver-fallback-told`, with a synthetic `models_cache.json` in the lab's
# CODEX_HOME; commits pushed to the lab origin from a second clone; refusal
# codes of `fetch`, `approve` and `run`; `approval` ledger entries; the
# manifest; the run's evidence files.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1254)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1254 — the matrix exited $status without naming a problem"
test_done
