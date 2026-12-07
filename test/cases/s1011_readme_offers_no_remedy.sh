#!/usr/bin/env bash
# S1011 — the README names no remedy and no unrecorded friction (#762 AC4)
# Covers: F9, F37
#
# Seam: the same README text as S1010. Forbidden: a Read(...) allow rule, an
# additionalDirectories entry, blockReadsExemptPaths, settings.local.json, an allow key,
# disabling the setting, /add-dir as anything but the write fact, a Bash read not refused,
# a Claude Code version other than the recorded 2.1.337. Each is planted in a scratch
# copy that holds the proposed paragraph and must be reported by name.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

rb_real readme-remedy S1011 "$TEST_REPO_ROOT/README.md"
rb_pos readme-remedy S1011 "$TEST_REPO_ROOT/README.md"
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant allow-rule
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant additional-directories
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant exempt-paths
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant settings-local
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant disable-setting
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant add-dir-remedy add-dir-as-remedy
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant bash-read
rb_mut readme-remedy S1011 "$TEST_REPO_ROOT/README.md" plant other-version

test_done
