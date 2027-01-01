#!/usr/bin/env bash
# Records the goldens of #842 (A154 decision 5): the output of docs/measure-ci-timing.sh at the BASE commit, run through
# the stub `gh` on each fixture, as stdout, stderr and status in one file per invocation under golden/.
#
# Usage: bash test/fixtures/ci-timing-842/record-goldens.sh <path of the helper as it is at the base commit>
#   e.g.  git show 1aa7220:docs/measure-ci-timing.sh > <file outside the work tree>, then pass that file.
#
# A golden is never edited by hand and never recorded from the changed helper: if origin/main's helper changes before
# the work item merges, run this again from the new base. Bash 3.2-compatible.

set -uo pipefail

helper="${1:?the path of the helper at the base commit}"
[ -f "$helper" ] || { echo "record-goldens: no such file: $helper" >&2; exit 1; }

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=helpers.sh
. "$here/helpers.sh"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/ci842-record.XXXXXXXXXX")" || exit 1
trap 'rm -rf "$scratch"' EXIT

CI842_HELPER="$(cd "$(dirname "$helper")" && pwd)/$(basename "$helper")"
ci842_setup "$scratch"
mkdir -p "$here/golden"

for name in $(ci842_golden_names); do
  ci842_invoke_golden "$name" || exit 1
  cp "$CI842_OUT/$name.rec" "$here/golden/$name.rec"
  echo "recorded golden/$name.rec"
done
