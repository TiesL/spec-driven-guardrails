"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh" --runtime codex /path/to/project
"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh" --status --runtime codex /path/to/project
"$SPEC_DRIVEN_GUARDRAILS_DIR/classify-review-depth.sh" <pr-number>
"$SPEC_DRIVEN_GUARDRAILS_DIR/compliance-evidence.sh" <pr-number>
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-label-staleness.sh" <issue-number>
#282
#295
#309
#328
#370
#371
#500
#682
#701
--hooks
./check
./check-workflow-adapters.sh
./generate-workflow-adapters.sh
.agents/skills
.agents/skills/<name>
.agents/skills/<name>/SKILL.md
.claude/rules/sdg-orchestrator-core.md
.codex
.codex/
.codex/hooks.json
.codex/sdg-guard/hooks/git-guardrails --merge-only
.guardrails/source
.guardrails/source/session-context.sh --runtime codex .
/clear
/hooks
/new
AGENTS.md
CHANGES.md
CLAUDE.md
Cmd+N
Covers:
Ctrl+N
Developer
MANIFEST
ORCHESTRATOR.md
PRD.md
ROLE SESSION: Developer
SPEC_DRIVEN_GUARDRAILS_DIR
SessionStart
TEST-SCENARIOS.md
USER-CLAUDE.md
WORKFLOW-ADOPTION.md
WORKFLOW.md
activation: unverified
adapters/*/INSTRUCTIONS.md
adapters/codex/permission-baseline.md
adopt.sh
adopt.sh --runtime codex --hooks [project]
adopt.sh --runtime codex <project>
adoption-registry
check
classify-review-depth.sh
code-review
compliance-evidence.sh
docs/codex-dry-runs.md
docs/completion-runtime-evidence.md
docs/model-routing.md
gh
gh pr merge
gh pr merge <n> --squash --delete-branch
gh repo set-default
https://learn.chatgpt.com/docs/agent-configuration/agents-md
https://learn.chatgpt.com/docs/build-skills
install.sh [tag]
installation.json
main
merge-preflight.sh
merge-risk-evidence.sh
model-record
model-record-gate.sh
no
not-evidenced
pending-changes.sh
pipeline-override
policy/MODEL-SCORES-2026-11-11.md
policy/WORKFLOW.md
policy/merge-autonomy.json
pre-merge-review
prep/claude-code-plugin/
prep/multi-agent-development/
process-multi-agent-roles
question
quick
release-branch-workflow
release/295-multi-agent-workflow-v1
release/370-release-branch-workflow
release/<epic-number>-<slug>
role-contracts
role-label-staleness.sh
role:<name>
route-child.sh
runtime-hooks: installed
runtime-hooks: not-installed; runtime shell interception unavailable
scope: Bash merge interception
sdg-guard
security-review
session-context.sh
skills/
skills/merge-risk-panel/
skills/model-choice/
skills/role-contracts/ORCHESTRATOR.md
thorough
upstream
