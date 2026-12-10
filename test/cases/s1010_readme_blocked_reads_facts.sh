#!/usr/bin/env bash
# S1010 — the README states the recorded facts of the read-restricted case (#762 AC1)
# Covers: F9, F37
#
# Seam: the text between the symlink paragraph ("This symlinks `CLAUDE.md`, ...") and
# "Upgrading later" in README.md, read through test/fixtures/read-block-762.py. One
# regex group per named fact, not per wording. Each fact is killed in a scratch copy
# that holds the proposed paragraph and must then be reported by name.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

rb_real readme-facts S1010 "$TEST_REPO_ROOT/README.md"
rb_pos readme-facts S1010 "$TEST_REPO_ROOT/README.md"
for n in setting-named links-outside-read-refuses skill-files-refused templates-policy-rules-refused \
  skill-tool-works hooks-and-git-hooks-work add-dir-write-fact limits-tied-to-925 stops-and-reports \
  no-bash-or-other-tool link-925; do
  rb_mut readme-facts S1010 "$TEST_REPO_ROOT/README.md" kill "$n"
done

test_done
