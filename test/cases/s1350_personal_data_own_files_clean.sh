#!/usr/bin/env bash
# S1350 — The check's own files, the security document and this item's cases
# add no finding: no sample is committed as a whole literal (#748 AC10; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT
pd_require_script S1350

pd_new_repo own
base="$PD_SHA"
for file in .github/personal-data/report.py .github/personal-data/allow.tsv \
  .github/workflows/ci.yml docs/threat-model.md test/fixtures/personal-data-fixture.sh \
  test/cases/s134[4-9]_*.sh test/cases/s1350_*.sh; do
  matched=0
  for path in "$TEST_REPO_ROOT"/$file; do
    [ -f "$path" ] || continue
    matched=1
    rel="${path#"$TEST_REPO_ROOT"/}"
    mkdir -p "$PD_REPO/$(dirname "$rel")"
    cp "$path" "$PD_REPO/$rel"
  done
  [ "$matched" -eq 1 ] || fail "S1350 — $file does not exist"
done
# This item's scenario text.
awk '/^## / { inside = index($0, "## #748 ") == 1 } inside' "$TEST_REPO_ROOT/TEST-SCENARIOS.md" > "$PD_REPO/scenarios.md"
[ -s "$PD_REPO/scenarios.md" ] || fail "S1350 — TEST-SCENARIOS.md has no '## #748 ' section"
pd_commit

pd_run "$base" "$PD_SHA"
pd_expect "S1350 own files" "$(pd_done 0 0 0 0)"

test_done
