#!/usr/bin/env bash
# S817 — classify-review-depth.sh ignores title+body when every changed file is Markdown, and uses it as before once one file is not (#761 AC1, AC2)
# Covers: F36
#
# Architect A75 D1. Seam: the S154 two-call fake gh (test/fixtures/classify-depth-761-helpers.sh).
# Kill table:
#   prose-always   prose matched on a Markdown-only PR            -> .1, .2, .6 print a category
#   prose-never    prose never matched (code PR with auth prose)  -> .3, .4, .5 print quick
#   suffix-case    Markdown test is case-sensitive                -> .2 (README.MD) prints a category
#   suffix-wide    anything with a dot is called Markdown         -> .4 (.txt), .5 (Makefile) print quick

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

CD_SCRIPT="$TEST_REPO_ROOT/classify-review-depth.sh"
[ -x "$CD_SCRIPT" ] || { fail "S817 — classify-review-depth.sh is missing or not executable"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
# shellcheck source=../fixtures/classify-depth-761-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/classify-depth-761-helpers.sh"

NL=$'\n'
PROSE='Copies the templates. Covers session handling, login, jwt tokens and oauth2 flows; the credentials and password rules; where secrets.TOKEN and api keys live; deploy via github actions; the webhook payload and public api; PII and gdpr.'

echo "S817.1: Markdown-only template copy whose prose names auth, secrets and more is quick (AC1)"
cd_build_gh 910 "WORKFLOW-ADOPTION.md${NL}CLAUDE.md${NL}templates/ISSUE_TEMPLATE/work-item.md" 'Adopt the workflow' "$PROSE"
cd_expect "S817.1" 'review-depth: quick' 910

echo "S817.2: README.MD and a .markdown file count as Markdown"
cd_build_gh 911 "README.MD${NL}docs/notes.markdown" 'Adopt the workflow' "$PROSE"
cd_expect "S817.2" 'review-depth: quick' 911

echo "S817.3: one non-Markdown file turns the prose back on, naming the prose categories (AC2)"
cd_build_gh 912 "WORKFLOW-ADOPTION.md${NL}bin/run.sh" 'Add a token check' 'Changes authentication: the script now checks the session token and the password.'
cd_expect "S817.3" 'review-depth: thorough (Auth/session, Secrets/credentials)' 912

echo "S817.4: a .txt file is not Markdown"
cd_build_gh 913 "docs/notes.md${NL}notes.txt" 'Add notes' 'Describes the session handling.'
cd_expect "S817.4" 'review-depth: thorough (Auth/session)' 913

echo "S817.5: a file with no suffix is not Markdown"
cd_build_gh 914 "docs/notes.md${NL}Makefile" 'Update build' 'Describes the session handling.'
cd_expect "S817.5" 'review-depth: thorough (Auth/session)' 914

echo "S817.6: the other five categories' prose is ignored on a Markdown-only PR too"
cd_build_gh 915 'docs/overview.md' 'Docs pass' 'Mentions deploy, terraform, gdpr, webhook and the api key rotation.'
cd_expect "S817.6" 'review-depth: quick' 915

test_done
