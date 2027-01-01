#!/usr/bin/env bash
# S1461 — Each Codex session of the runner gets both switches off, and the probe reads the switches Codex lists (#1238; AC4)
# Covers: F74
#
# Seam: launch_session with the Codex Adapter and a fake Runner that keeps the
# session's config.toml; the runner's own probe script run by /bin/bash with a
# stand-in codex, and parse_probe over its output. No model, network or
# keychain, on any host (test/fixtures/merge-risk-run-1035/a189.py).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

problems="$(python3 -I -B "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/a189.py" s1461 "$TEST_REPO_ROOT" "$SANDBOX")"
status=$?
if [ "$status" != 0 ] || [ -n "$problems" ]; then
  fail "S1461 — exit $status: $problems"
fi

test_done
