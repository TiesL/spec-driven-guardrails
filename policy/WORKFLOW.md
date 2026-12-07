# Method — Git/GitHub Workflow

This project is developed from multiple computers. Follow this workflow in every session, regardless of which machine you're working on. This text is symlinked as `CLAUDE.md` in adopted projects — see `README.md` in this repo for the adoption procedure.

## Branch strategy: GitHub Flow

- `main` is always stable/working. **Never commit or push directly to `main`** — in a free private repo this is enforced locally, since GitHub branch protection requires a paid plan there. The public `spec-driven-guardrails` repo has branch protection on `main` (PRs required, `check` must pass, administrators included).
- All work happens on `wip/<issue>-<slug>`, from the current integration branch (`main`, or the epic's release branch). All roles use one shared `wip/<issue>-<slug>` branch and checkpoint to its same-named remote; a single-session change follows the same rule.
- The PR publication branch is `feature/<issue>-<slug>` for new functionality/epics or `fix/<issue>-<slug>` for bug fixes (including trivial documentation corrections). It receives only explicitly promoted heads that satisfy D6 (promotion evidence, defined under "During the work" below).
- For an epic spanning several work items, an optional **release branch** (`release/<epic-number>-<slug>`) can sit between work-item branches and `main` — see the `release-branch-workflow` skill for when to use one, who may merge what into it, and how its own merge into `main` is confirmed differently than a work item's merge into it.
- **No request leads straight to development.** What's being built is specified in an issue first — see the `write-spec` skill for the epic/work-item templates. The branch name can't even be written without that issue's number. **This includes editing a tracked file at all, even a draft you plan to show before committing** — `git-guardrails`/the native `pre-commit` hook enforce the branch-naming and commit-on-main parts of this mechanically, but neither one sees an `Edit`/`Write` tool call (only `Bash`), so nothing mechanical stops the file itself from being changed before the issue and branch exist. "I'll draft it on `main` and ask before committing" is exactly the violation this rule rules out, not an exception to it — create the issue and branch first, then edit.

## When starting a session

1. `git fetch origin` (also happens automatically via a `SessionStart` hook, see `settings/session-hooks.json`). The multi-agent run rules (`ORCHESTRATOR.md`) load as always-loaded instructions in a project that opted into them, installed by `adopt.sh`; when they are loaded, they apply to this session. The same hook (`session-context.sh`) warns, without rule text, when that installation doesn't match the project's answer.
2. Check whether you're continuing existing work (existing WIP branch) or starting something new.
   - Existing work: `git checkout wip/<issue>-<slug> && git pull --ff-only origin wip/<issue>-<slug>`. On another computer, create the local WIP branch from `origin/wip/<issue>-<slug>` if needed. Fetch and merge any remote PR head into WIP before continuing; if only the PR branch exists, create WIP from that remote ref without checking out the PR branch.
   - New work: create the issue first — `gh issue create` with the epic or work-item template (`$SPEC_DRIVEN_GUARDRAILS_DIR/templates/ISSUE_TEMPLATE/`, see `write-spec`) — then branch from its number: `git checkout main && git pull --ff-only origin main && git checkout -b wip/<issue>-<slug>` (use the epic's release branch instead of `main` when applicable).
3. Review recent history for context: `git log --oneline -10` — especially useful if you're continuing on the other computer and want to see what's happened since last time.

## During the work

- Commit logical steps on the shared WIP branch and push checkpoints to `origin/wip/<issue>-<slug>` — never to `main`. The post-commit and `SessionEnd` hooks keep pushing the checked-out WIP branch. Partial or failing segments only checkpoint; they do not update the PR branch.
- Never attach a PR to WIP, including a draft: draft PR pushes also start CI. Never check out the PR branch for work, including `gh pr checkout`, `git checkout` or `git switch` on another computer. Work on WIP and merge the remote PR head into it instead. This checkout bypass is the remaining risk; no green-push guard or advisory nudge is added here. After one epic, count PR heads that failed checks D6 would have caught. If they persist, use a separate work item for an adoption-gated, network-free advisory through the visible `systemMessage` channel on commits on `feature/*` or `fix/*`, never a refusal or open-PR lookup.
- **D6 — promotion evidence.** Validate the exact committed head with a clean working tree. The project's static check must exit 0. That is `./check --no-tests` (everything `./check` decides except its test suite) where the project's own `./check` defines that mode, and `./check` whole otherwise. A project with no `./check` yet has no automated check to run, and the other D6 conditions still hold. Every affected check the change needs must also exit 0 (in the multi-agent pipeline, those the Developer brief names under OR48(2)). Any behavior evidence the change requires (in the multi-agent pipeline, a behavior run required by OR48(1)) must be current for that commit. Commit generated artifacts before final validation. A later commit needs its own evidence; a doc-only checkpoint still needs D6 before promotion. Record the full SHA, exact commands and results in the Pipeline log (in the multi-agent pipeline) or, in a project without it, a PR comment. In the multi-agent pipeline, OR48(2) limits full `./check` to at most once before the PR opens, except where this paragraph has a project run it whole at each promotion.
- The Developer promotes a completed D6-green segment; the orchestrator also promotes existing already-green commits immediately before each Review round. Use an explicit fast-forward SHA push: `git push origin <sha>:refs/heads/feature/<issue>-<slug>` (or `fix/...`); never force-push. Open the PR at the first promotion, before Review. Confirm the remote PR head equals the promoted SHA; QA comparison, Review brief and Pipeline log all use that PR head. WIP-only comparisons, failed promotion or a moved head block Review until identity and evidence are current.
- If a base merge (including `gh pr update-branch`) moves the PR branch, fetch and merge the remote PR head into WIP, preserve both histories and revalidate under D6 before promotion; never force-push. Authored reconciliation or repairs require the owning role rather than the orchestrator's no-agent promotion step.
- Commit messages carry no "Co-Authored-By" trailer — enforced via `attribution.commit: ""` in `settings/session-hooks.json`, not dependent on whether the executing session remembers to do so.
- **Abbreviated workflow** and class waivers: read Running the pipeline in the installed `role-contracts` skill, including Temporary-decision panel, Stage-selection panel and Standing human class decisions, before selecting stages or using `pipeline-override.sh`.

## Wrapping up

**Confirmation is required only before merge (step 4 below), and it may be given in advance.** Committing, pushing, opening a PR, and running the review all proceed without asking — do not invent an extra approval checkpoint at any of those points, even right after being corrected on a different mistake. If something about the change is genuinely unclear, ask that specific question directly instead of adding a generic "approve to proceed?" gate.

**This confirmation requirement is for a merge into `main`.** A work-item PR targeting a release branch instead follows the `release-branch-workflow` skill's own lower-ceremony path — merge on CI-green + tests-pass, no separate confirmation per work item. Steps 1-5 below describe the `main`-bound case; a release branch's own eventual merge into `main` still needs the maintainer's explicit confirmation, same as any other merge into `main`.

**CI green with the local macOS fallback (A83, A88; spec-driven-guardrails itself only, while its `local-macos-fallback` switch is on).** A PR may merge when every non-macOS check is green and each macOS job is either green or covered by a current local macOS evidence record under A83. Coverage requires a zero-step runner-capacity cancellation or at least 20 minutes queued with zero steps, a complete passing local identity check and full suite on the exact current PR merge tree, and a passing merge preflight. A started failing macOS job cannot be covered. Recheck the jobs, PR head, base and evidence at merge time. This does not change the required human confirmation for a merge into `main`. The merge guard and the CI waiter take this verdict from `"$SPEC_DRIVEN_GUARDRAILS_DIR/local-macos-evidence.sh" verify <pr-number>`; when it reports a missing record, the orchestrating session runs `"$SPEC_DRIVEN_GUARDRAILS_DIR/local-macos-evidence.sh" run <pr-number>`, only for the maintainer's own pull requests. For any other pull request the hosted macOS job is obligatory. Evidence limit: a record gives auditability and catches accidental edits and stale reuse. It does not prove an honest run, does not prove that another Mac or macOS version would pass, and does not protect against a dishonest maintainer; it is no claim of cryptographic authenticity. This supersedes the one-time #799 and #850 interim decisions on macOS runner capacity. Every other repository keeps the plain rule: CI is green.

1. Once the change is complete and tested (and, where applicable, manually verified): open a PR with `gh pr create`. If the PR refers to an issue (`Closes #N`), put that link in the **PR description itself**, not only in a commit message: GitHub populates `closingIssuesReferences` — the field that issue-linking checks actually test against — exclusively from the PR title/body. A commit with `Closes #N` does close the issue on a merge to `main`, but such a check won't see the link while the PR is still open.
2. **Run the quality review immediately, in parallel with CI, not gated on CI being green** — don't ask whether to, don't wait to be asked, don't wait for CI first; see the `pre-merge-review` skill. The review's marker is pinned to the commit it reviewed, so a commit that lands afterward (a fixup, or a fix for a red CI) simply needs a fresh review, whenever it runs — nothing slips through unreviewed.
3. Before asking for merge confirmation, know that CI has actually finished — the merge guard blocks the merge otherwise, and asking prematurely just costs a round trip. Don't poll `gh pr checks` on a short fixed interval: a fixed short interval produces a dozen-plus "still pending" checks before CI ever finishes (issue #215), and a fixed long one drifts out of date as CI changes. Run `"$SPEC_DRIVEN_GUARDRAILS_DIR/wait-for-ci.sh" <pr-number>` instead of polling by hand (issue #265) — it derives its timing from the median duration of this workflow's last 10 successful runs (first check at about 85% of it, then every 5% of it, at least every 30 seconds; 5 minutes then 1 minute when there are fewer than 3 such runs or the history can't be read), and exits non-zero if anything failed. That cadence is a documented agreement precisely so an agent can't quietly improvise a shorter one; encoding it in a script closes that gap the same way a prose-only rule can't.
4. **Wait for TiesL's explicit approval of the merge**, given after the work or in advance. An advance approval ("merge once everything is green") is a valid confirmation, and it holds only while the branch is mergeable without further changes: Review approves, CI is green, and every pre-merge check passes. A PR that reports no CI checks, as in a project with no CI yet, has nothing to wait for, so "CI is green" holds for it. The merge guard prints a warning and allows the merge; no automated check stands in for CI. The approval then rests on Review approving and on the pre-merge checks that apply to the project passing, such as the review marker and the issue link. TiesL names no head SHA; the orchestrator records in the Pipeline log the head at which the approval was given and the head it merged. A control that requires a change (a finding to fix, red CI, a failing gate) lapses the approval: ask again after the fix. `gh pr update-branch` only merges the base into the branch, so the approval survives it once CI and the pre-merge checks are green again on the new head, and only when that new head is the one merge commit it made: `git rev-list --parents -n1 <new-head>` prints the new head, the approved head as first parent, and a second parent for which `git merge-base --is-ancestor <second-parent> origin/<base>` succeeds. Any other new commit is a change. An approval relayed through the manager (epic #513) counts only as TiesL's verbatim words about that PR; a summary, a general go-ahead, or an approval of another PR does not. A project that answers `process-advance-merge-approval` no takes the approval only after the work. Never merge without an approval. Merge autonomy without a per-PR approval is #511, not this rule. Only the accepted #646 delegation (the `merge-risk-panel` skill) provides it.
5. Then merge with `gh pr merge <n> --squash --delete-branch` (name the PR number) — this keeps the history on `main` clean and deletes the PR branch. It does not delete WIP.
6. After confirmed PR merge and durable reporting, explicitly delete the remote WIP ref with `git push origin --delete wip/<issue>-<slug>`. First verify the remote tip against the recorded checkpoint/promoted head and check there is no later work or active user, including work on another computer. Retain and reconcile a moved or active ref; squash-merge ancestry alone is not a safe deletion test. Finish on the integration branch (`main` or the epic's release branch), so `SessionEnd` does not recreate WIP. Preserve any unmerged work before local cleanup; never force-delete it. Before deleting the WIP ref, run the temporary-resource check of the `role-contracts` skill (Temporary role resources).

### Completion reminder

After a confirmed successful merge into `main`, from any head including a
`release/*` branch, give the runtime's fresh-context reminder; it notes that a
release being tagged is tagged first. Work continues in the same session: when
to reset context is the maintainer's call. A merge into `release/*` gives no
reminder. Tagging is a maintainer-requested follow-up; tag commands and tag
publication never remind by themselves. Failed, queued-only or uncertain
completion gives no reminder. Finish durable reporting before the merge.
Context reset is the maintainer's action.
Production deployment can follow a fresh context with its separate approval.
Web-UI and subagent merges are outside this completion mechanism.

## Issue labels

Three independent axes, applied to every issue going forward (issue #398 — before this, the tracker carried almost no labels at all, making two concurrent sessions' work illegible from the outside):

- **Type** — `bug`, `documentation`, `enhancement` (GitHub's own defaults), or `process` for an architecture/workflow-process change that doesn't fit the other three. Orthogonal to `epic`: an epic can carry both `epic` and a type label (e.g. `process`+`epic`).
- **Status** — `status:backlog` (scoped, not started), `status:in-progress` (actively being worked, by this session or another), `status:blocked` (can't proceed — state the blocker in the issue body). Not a replacement for GitHub's own open/closed state; "done" is just closed, there's no `status:done` label.
- **Role** — `role:product`/`role:architect`/`role:qa`/`role:dev`/`role:reviewer` (canonical stage order per the installed `model-choice` skill's per-stage floors, QA before Dev — Test before Implementation), tracking which of the five multi-agent-workflow phases (the installed `role-contracts` skill) is currently active on an issue/PR. Hand-maintained by the orchestrator, same as `status:*` — neither axis is set or cleared by a script; `role-label-staleness.sh` only *flags* a role label that's fallen behind the evidence, it doesn't fix it.

Both `status:*` and `role:*` are deliberately hand-maintained, not mechanized — issue #371 (automatic activation of the pipeline, in this release) leaves pipeline-phase state hand-maintained by the orchestrator, and any mechanization would be a separate decision from this convention existing. This-repo-only for now (not yet offered via `CHANGES.md`/`adopt.sh` to adopted projects) — validate the convention here first.

## Routing table

This file holds what every session needs. For everything else: the table below resolves every moved topic in a single jump.

| Situation | Skill |
|---|---|
| Quality review before the merge | `pre-merge-review` |
| Specifying work (PRD, test scenarios, issues), `Covers:` convention | `write-spec` |
| Substantiation requirement | `adoption-registry` |
| Adoption registry (tracking per project which changes apply) | `adoption-registry` |
| `check`/`deploy` naming convention, CI | `check-convention` |
| Deploy conditions per environment | `deploy-guards` |
| Complexity, technical debt, refactoring | `refactoring-triggers` |
| Test-first work: seams, red-before-green, anti-patterns | `tdd-seams` |
| Diagnosing a bug: reproduction → hypotheses → regression test → fix | `diagnose-bug` |
| Which model to use for a pipeline stage | `model-choice` |
| Dispatching or reviewing a Product / Architect / QA / Developer / Reviewer role (opt-in, `process-multi-agent-roles`) | `role-contracts` |
| Setting up a new (related) project | `adopt-workflow` (user-level) |
| Relentless, round-based requirement elicitation from Ties | `grilling` |
| Decomposing a system into deep modules, not shallow components | `codebase-design` |
| Release branch between work items and `main`: when, who merges what, completion review | `release-branch-workflow` |

## Why

Without this agreement, conflicts arise and work from one computer can accidentally be overwritten by work from the other. In a free private repo, server-side protection is unavailable — so follow this workflow deliberately, even when a direct push would technically succeed.
