| Stage | Practice | Mechanism |
|---|---|---|
| Discovery | Structured requirement interviews | `grilling` skill — open questions as a design tree, numbered rounds, a recommended answer per question, stops only when the frontier is empty |
| Spec | Specification-Driven Development | `PRD.md`, broken into epic/work-item issues before code; the `write-spec` skill's `Covers:` token keeps a scenario linked to the requirement it tests |
| Design | Architecture Decision Records | `ARCHITECTURE.md` — decisions, alternatives, revisit trigger |
| Design | Non-functional requirements | `nfr/` register — fifteen non-functional questions, one file per attribute, the source for every adopted `PRD.md` |
| Design | Deep-module design | `codebase-design` skill — a shared vocabulary (Module, Interface, Seam, Depth, Leverage, Locality) plus two concrete tests (the deletion test, the two-adapters rule) for whether a decomposition is actually deep |
| Build | Test-first, red-before-green | `tdd-seams` skill |
| Build | Trunk-based branching (GitHub Flow) | short-lived work on `wip/<issue>-<slug>`, cut from `main` (or the epic's release branch); `feature/<issue>-<slug>` or `fix/<issue>-<slug>` is the PR branch and receives promoted, checked heads; issue number required in the name |
| Test | Automated testing | unit tests, `TEST-SCENARIOS.md`'s Given/When/Then, frozen-baseline regressions |
| CI | Continuous Integration | `check` — identical locally and in CI, blocks a red merge; the full gate; `pre-commit` runs only the project's declared, static `check-commit` (opt-in, 30 s budget, never the tests) |
| CI | Secret scanning | `gitleaks` in `pre-push` (blocking), with a CI backstop so a bypassed hook still gets caught |
| Review | Mandatory quality review | `pre-merge-review` skill, enforced by the merge guard |
| Review | Capability/cost-aware model selection | `model-choice` skill — which model fits each pipeline stage, with a machine-readable `model-record` marker per stage |
| Merge | Requirements traceability | PRD → scenario → issue → PR: `check-traceability.sh` checks the first link offline; CI's `check-pr-issue-link.sh` refuses a PR that names no issue; `pre-merge-review` judges whether the links are the right ones |
| Maintain | Technical debt tracking | `PRD.md`'s debt table — accepted, why, and the trigger to fix it |
| Maintain | Named refactoring triggers | `refactoring-triggers` skill |
| Maintain | Disciplined bug diagnosis | reproduce → hypothesize → regression test → fix; `diagnose-bug` skill |
| Maintain | Verifiable adoption, not self-asserted | `adoption-registry` skill — a project's `WORKFLOW-ADOPTION.md` answers are checked mechanically where possible; a pending row blocks, and an unsubstantiated "yes" gets flagged |
| Deploy | *Not* continuous | `deploy` stays manual and guarded — a deliberate choice, not a gap |
| Mechanism | Claude Code | Codex CLI/desktop | Shared coverage/limits |
| --- | --- | --- | --- |
| Session context/fetch | SessionStart configured hook | Explicit reads/fetch instructions | Network/read failures remain visible; installation is not loading |
| Destructive Git/issue-first/merge | Bash PreToolUse configured guard | Instructions/manual checks; optional Bash merge hook via --hooks | Non-Bash/indirect paths and Claude fail-open limits remain |
| Commit/session push | PostToolUse/SessionEnd configured hooks | Explicit push instructions | Branch exceptions/post-action failures remain |
| Native Git hooks | pre-commit/commit-msg/pre-push | Same hooks | Foreign hooks/hooksPath/--no-verify/dependencies/escape hatches; do not intercept gh pr merge |
| Evidence/check/CI | Existing public commands | Same commands and parsers | Artifacts only; cannot prove identity, authorship, freshness or obedience |
| Five-role dispatch | Available fresh session tool | Runtime-dependent fresh session tool | Unavailable required dispatch stops for existing human override; no role collapse |
