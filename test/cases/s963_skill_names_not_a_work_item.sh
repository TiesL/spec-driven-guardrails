#!/usr/bin/env bash
# S963 — the pre-merge-review skill tells an adopter how to resolve the link-4 finding on an issue that is not a work item (#759 AC6)
# Covers: F29, F38
#
# Seam: the published text of skills/pre-merge-review/SKILL.md, whitespace
# collapsed. Two places: the link-4 paragraph (name, command, own-comments
# limit, closing keyword) and the scope list in the role-play paragraph.
# Wording beyond these facts is the Developer's. The writer's own header text
# on when the scope may be posted is not read here.
# Falsifiers: no mention of the scope, a command that is not the supported
# writer, a statement that a PR-level record counts, a scope list that still
# names two scopes.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

skill="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
[ -r "$skill" ] || { fail "S963 — skills/pre-merge-review/SKILL.md is missing"; test_done; }
flat="$(tr '\n' ' ' < "$skill" | tr -s ' ')"

# the link-4 paragraph: from its bold heading to the next fail-open sentence
link4="${flat#*'**Link 4'}"
[ "$link4" != "$flat" ] || { fail "S963 — the link-4 paragraph is missing"; test_done; }
link4="${link4%%'Both checks fail open'*}"

case "$link4" in *'not-a-work-item'*) : ;; *) fail "S963/1 — the link-4 paragraph does not name the not-a-work-item scope" ;; esac
case "$link4" in *'pipeline-override.sh'*'--scope not-a-work-item'*) : ;; *) fail "S963/2 — the link-4 paragraph does not give the command (pipeline-override.sh ... --scope not-a-work-item)" ;; esac
case "$link4" in *'--decided-by'*'--reason'*) : ;; *) fail "S963/3 — the command does not show --decided-by and --reason" ;; esac
case "$link4" in *"own comments"*) : ;; *) fail "S963/4 — the link-4 paragraph does not say the record counts only in the issue's own comments" ;; esac
case "$link4" in *'closing keyword'*) : ;; *) fail "S963/5 — the link-4 paragraph does not say the PR must name the issue with a closing keyword" ;; esac

# the role-play paragraph's scope list names the third scope
rp="${flat#*'as a live `pipeline-override` marker ('}"
[ "$rp" != "$flat" ] || { fail "S963/6 — the role-play paragraph's scope list is missing"; test_done; }
rp="${rp%%')'*}"
case "$rp" in *'single-session'*'skip='*) : ;; *) fail "S963/6 — fixture drift: the scope list no longer names single-session and skip=: $rp" ;; esac
case "$rp" in *'not-a-work-item'*) : ;; *) fail "S963/6 — the scope list in the role-play paragraph does not name not-a-work-item: $rp" ;; esac

test_done
