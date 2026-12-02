#!/usr/bin/env bash
# S818 — classify-review-depth.sh still names a category from a Markdown path, keeps prose on an empty file list and fails open on a lookup failure (#761 AC2, AC3)
# Covers: F36
#
# Architect A75 D1. Seam: the S154 two-call fake gh (test/fixtures/classify-depth-761-helpers.sh).
# Kill table:
#   md-path-dropped  paths of Markdown files dropped with the prose  -> .1, .2 print quick
#   prose-leak       prose kept on a Markdown-only PR               -> .2 names a second category
#   empty-quick      empty list treated as all-Markdown             -> .3 prints quick
#   lookup-gate      the Markdown test runs before the failure check -> .4 prints something else

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

CD_SCRIPT="$TEST_REPO_ROOT/classify-review-depth.sh"
[ -x "$CD_SCRIPT" ] || { fail "S818 — classify-review-depth.sh is missing or not executable"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
# shellcheck source=../fixtures/classify-depth-761-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/classify-depth-761-helpers.sh"

echo "S818.1: a Markdown path such as docs/session.md still names its category, neutral prose (AC3)"
cd_build_gh 920 'docs/session.md' 'Docs pass' 'Tidies the wording.'
cd_expect "S818.1" 'review-depth: thorough (Auth/session)' 920

echo "S818.2: a Markdown path names its category, and the prose of the same PR adds nothing"
cd_build_gh 921 'docs/session.md' 'Docs pass' 'Also mentions deploy, terraform, gdpr, webhook and the api key rotation.'
cd_expect "S818.2" 'review-depth: thorough (Auth/session)' 921

echo "S818.3: an empty file list keeps the prose (doubt resolves to the larger corpus)"
cd_build_gh 922 '' 'Change the login flow' 'Reworks session handling.'
cd_expect "S818.3" 'review-depth: thorough (Auth/session)' 922

echo "S818.4: a lookup failure stays thorough (lookup-failed), before any Markdown gate"
cd_build_gh_failing
cd_expect "S818.4" 'review-depth: thorough (lookup-failed)' 923

echo "S818.5: --force-thorough on a Markdown-only PR with category prose still prints forced, not a category"
cd_build_gh 924 'docs/overview.md' 'Docs pass' 'Mentions session handling and passwords.'
out="$(PATH="$(cat "$CD_FAKEGH_OUT"):$PATH" "$CD_SCRIPT" 924 --force-thorough 2>/dev/null)"
[ "$out" = "review-depth: thorough (forced)" ] || fail "S818.5 — output was '$out', expected 'review-depth: thorough (forced)'"

test_done
