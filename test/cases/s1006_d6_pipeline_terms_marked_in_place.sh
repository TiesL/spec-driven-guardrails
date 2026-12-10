#!/usr/bin/env bash
# S1006 — OR48, the Developer brief and the Pipeline log are marked pipeline-only in the D6 paragraph (#903 AC4, decision 4)
# Covers: F76
#
# Seam: test/fixtures/wf903.py, group pipeline, read in the D6 paragraph only
# (line 26 keeps its "Pipeline log": decision 8). Each sentence of the paragraph
# with OR48, "Developer brief" or "Pipeline log" also says "multi-agent
# pipeline"; the Developer brief sentence keeps "affected check" and the
# Pipeline log sentence keeps "PR comment" as the non-pipeline equivalent.
# Controls: each term unmarked; a marked term without its equivalent; the same
# terms unmarked in line 26 or in an unrelated paragraph raise nothing.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf903_real pipeline S1006
wf903_good S1006
wf903_positive pipeline S1006
wf903_plant pipeline S1006 "2:25" "OR48(2) applies." "pipeline term without its mark (multi-agent pipeline): OR48"
wf903_plant pipeline S1006 "2:25" "The Developer brief names the checks." "pipeline term without its mark (multi-agent pipeline): Developer brief"
wf903_plant pipeline S1006 "2:25" "Results go in the Pipeline log." "pipeline term without its mark (multi-agent pipeline): Pipeline log"
wf903_plant pipeline S1006 "2:25" "In the multi-agent pipeline, the Developer brief names them." "without its non-pipeline equivalent (affected check): Developer brief"
wf903_plant pipeline S1006 "2:25" "In the multi-agent pipeline, results go in the Pipeline log." "without its non-pipeline equivalent (PR comment): Pipeline log"
# Scope: line 26 and an unrelated paragraph are not the D6 paragraph.
wf903 plant "$SANDBOX/good.md" 3 "the Pipeline log, OR48 and the Developer brief" > "$SANDBOX/l26.md"
p="$(wf903 check pipeline "$SANDBOX/l26.md")"
[ -z "$p" ] || fail "S1006/neg-scope-l26 — a pipeline term in line 26 was read as the D6 paragraph: $p"
wf903 append "$SANDBOX/good.md" "Elsewhere: the Developer brief, OR48 and the Pipeline log." > "$SANDBOX/else.md"
p="$(wf903 check pipeline "$SANDBOX/else.md")"
[ -z "$p" ] || fail "S1006/neg-scope-else — a pipeline term outside the D6 paragraph was read as the paragraph: $p"

test_done
