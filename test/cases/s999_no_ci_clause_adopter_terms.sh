#!/usr/bin/env bash
# S999 — the no-CI clause uses no term or file only this repository has (#763 AC4)
# Covers: F55
#
# Seam: the same clause text as S996, scanned only in the clause. No D6, no
# ./check, no --no-tests, no "whole-file stamp gate", no repository path or
# repository-only file; any script name or #N / A-F-S-R id in the clause also
# appears elsewhere in the file. Each forbidden term is planted in the sample
# and must be reported; a D6 elsewhere in the file is not the clause's (S1001).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf763-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf763_real forbid S999
wf763_good S999
wf763_positive forbid S999
wf763_plant forbid S999 "D6 passes." "forbidden term: D6"
wf763_plant forbid S999 "Run ./check." "forbidden term: ./check"
wf763_plant forbid S999 "Run it with --no-tests." "forbidden term: --no-tests"
wf763_plant forbid S999 "The whole-file stamp gate passes." "forbidden term: whole-file stamp gate"
wf763_plant forbid S999 "See hooks/git-guardrails." "forbidden term: repo-only path"
wf763_plant forbid S999 "See ARCHITECTURE.md." "forbidden term: repo-only file"
wf763_plant forbid S999 "Run verify-nothing.sh." "not defined elsewhere in the file: verify-nothing.sh"
wf763_plant forbid S999 "See #99999." "not defined elsewhere in the file: #99999"

test_done
