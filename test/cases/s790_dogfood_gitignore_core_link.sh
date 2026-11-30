#!/usr/bin/env bash
# S790 — This repo's tracked .gitignore matches what adopt.sh writes for it: the core link is in the claude-workflow block, and self-adoption leaves .gitignore byte-identical (#796 AC1)
# Covers: F38
#
# Seam: the repo-root .gitignore as committed, and `adopt.sh` run on a sandbox
# copy of this repo (HOME and SPEC_DRIVEN_GUARDRAILS_DIR redirected, the S81
# pattern). The copy carries the repo's own .gitignore and
# WORKFLOW-ADOPTION.md, so the run reproduces what adopt.sh does here.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

core=".claude/rules/sdg-orchestrator-core.md"

# --- (a) the tracked .gitignore lists the core link in the managed block ----
block="$(awk '/^# claude-workflow: begin/{f=1;next} /^# claude-workflow: end$/{f=0} f' "$TEST_REPO_ROOT/.gitignore")"
grep -qxE "/?\\.claude/rules/sdg-orchestrator-core\\.md" <<<"$block" \
  || fail "S790/block — the claude-workflow block of the repo's .gitignore does not list $core"

# --- (b) self-adoption leaves .gitignore byte-identical ---------------------
repo="$(sandbox_copy_repo)"
# A link left in a real checkout would point outside the sandbox; adoption
# must create its own.
rm -f "$repo/$core"
git -C "$repo" init -q -b main
git -C "$repo" -c user.name=test -c user.email=test@example.invalid \
  commit -q --allow-empty -m "eerste commit"
cp "$repo/.gitignore" "$SANDBOX/gitignore.before"

output="$(SPEC_DRIVEN_GUARDRAILS_DIR="$repo" "$repo/adopt.sh" "$repo" 2>&1)"
status=$?

# Control: the adoption itself ran, so a clean .gitignore diff is not vacuous
# and a dirty one is adopt.sh's doing.
[ "$status" -eq 0 ] || fail "S790/control — adopt.sh on the sandbox copy exited $status: $output"
[ -L "$repo/CLAUDE.md" ] || fail "S790/control — CLAUDE.md is not a symlink: adoption did not run"
[ -L "$repo/$core" ] || fail "S790/control — $core is not a symlink: adoption did not install the core link"

if ! cmp -s "$SANDBOX/gitignore.before" "$repo/.gitignore"; then
  changes="$(diff "$SANDBOX/gitignore.before" "$repo/.gitignore" | grep '^[<>]' | head -n 20)"
  fail "S790/identical — adopt.sh changed the repo's .gitignore:
$changes"
fi

test_done
