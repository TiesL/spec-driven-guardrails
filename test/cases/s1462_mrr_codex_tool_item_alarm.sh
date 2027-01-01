#!/usr/bin/env bash
# S1462 — A tool item in a Codex stream prints one closed `tool-item` line and classifies as tool-not-allowed; harmless items do neither (#1238; AC5)
# Covers: F74
#
# Seam: the Codex Adapter, launch_session and classify with a fake Runner that
# supplies stand-in stream events, the gap past the cap included. No model or
# network, on any host (test/fixtures/merge-risk-run-1035/a189.py). The event
# names are the stand-in format, not checked against a real Codex.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

problems="$(python3 -I -B "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/a189.py" s1462 "$TEST_REPO_ROOT" "$SANDBOX")"
status=$?
if [ "$status" != 0 ] || [ -n "$problems" ]; then
  fail "S1462 — exit $status: $problems"
fi

test_done
