#!/usr/bin/env bash
# S1012 — the README paragraph sits between the two anchors, alone, under no new heading (#762 AC1, A92 D1)
# Covers: F9, F37
#
# Seam: README.md between the symlink paragraph and "Upgrading later": exactly one
# paragraph, naming the setting, with no heading in between (S774 keeps its heading order).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

rb_real readme-place S1012 "$TEST_REPO_ROOT/README.md"
rb_pos readme-place S1012 "$TEST_REPO_ROOT/README.md"
rb_mut readme-place S1012 "$TEST_REPO_ROOT/README.md" plant heading heading-in-region
rb_mut readme-place S1012 "$TEST_REPO_ROOT/README.md" plant second-paragraph not-one-paragraph
rb_mut readme-place S1012 "$TEST_REPO_ROOT/README.md" kill paragraph no-paragraph

test_done
