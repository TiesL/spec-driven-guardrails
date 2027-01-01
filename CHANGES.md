# Adoptable changes

Every PR on this repo that adds something a project must make its own choice
about adds one entry here. Without an entry, the mechanism asks projects no
question, and you mistakenly think you're covered — see the `adoption-registry`
skill.

Per entry:

- **Question** — closed, answerable with yes/no. It may wrap onto indented
  lines right below it (no blank line); `pending-changes.sh` joins them.
- **Default** — `yes` (generally desirable, unless a project has a reason to
  deviate) or `question` (no general preference, depends on the project).
  This is the **product default** per topic — a defensible starting value
  for every new adopter, not a derived category and not a prescription.
  TiesL's own answers in the four existing projects (each `WORKFLOW-ADOPTION.md`)
  are a worked example of how that default was applied, not something a new
  adopter has to copy. Only determines the starting point: `adopt.sh` seeds
  `yes` entries at adoption with a provisional stamp; `question` entries never
  seed. **Neither means silent acceptance** — see the substantiation step in
  the `adoption-registry` skill: `yes` rows still need to be objectively
  substantiated when `PRD.md`/`ARCHITECTURE.md` are written (or changed to
  `no`), `question` rows get a reasoned proposal instead of a blank question.
- **Applies if** — one of the predicates from `lib/changes.sh`, the library
  both `adopt.sh` and `pending-changes.sh` source. That list lives there and
  not here: a third copy in prose would sooner or later drift out of step
  with the code. The condition is re-evaluated every session, so a change
  still surfaces once it becomes relevant for a project.
- **Yes means** — what concretely happens on a `yes`.
- **Reaches session** — required (#371, A17): how the behaviour that *Yes
  means* asks of a session actually reaches an opted-in session. Prose that
  no session loads doesn't happen (#238/#241/#371). One or more values,
  comma-separated, from this closed list (this bullet is the one place the
  list is documented; `reaches_session_invalid` in `lib/changes.sh` enforces
  it):
  - `none` — *Yes means* asks nothing of a session (CI configuration, a
    project file, a script that runs on its own). Stands alone.
  - `always-loaded: <path>` — text every session loads (`WORKFLOW.md`, the
    `CLAUDE.md` link target, including its routing table).
  - `opt-in-loaded: <path>` — installed by `adopt.sh` into the
    always-loaded instructions of a project that answered this entry `yes`
    (#750, A66): the Claude rules link `.claude/rules/sdg-orchestrator-core.md`
    and the Codex `AGENTS.md` orchestrator-core block. Never user-level.
  - `hook: <path>` — a Claude Code or git hook that enforces it.
  - `gate: <path>` — a pre-merge gate script that detects it.

  `./check` verifies that the field is present, every value is from this
  list, every path exists, and every path is named in at least one
  `test/cases/*.sh` (the test that exercises it). Whether `none` is honest
  for a given *Yes means* is the reviewer's judgment, not checked. Adding or
  changing this field is not a meaning change: no **Meaning version** bump.

  Budget (#499, A41, A66): Claude Code keeps at most 10,000 characters of
  one hook's output in context. Every session-start hook output must stay
  within `CONTEXT_BUDGET_CHARS` (9,000 characters, defined once in
  `lib/context-budget.sh`) in its worst case: the one `session-context.sh`
  output (every `opt-in-loaded:` entry answered yes, the `CLAUDE.md` and
  core-link warnings printed, 100-character paths) and `pending-changes.sh`
  (nothing answered). `./check` enforces it (S309, S310). Hooks print no
  rule text: an `opt-in-loaded:` file is loaded as instructions, not
  printed, and its only size limit is Codex's `project_doc_max_bytes`,
  checked by `adopt.sh --status --runtime codex`. Never move a rule into a
  file a session must choose to read.
- **PR** — the linkback (W21, F15): the PR that establishes this. That's the
  PR that actually delivers the underlying capability, not necessarily the
  PR that last touched this row. On a later rewrite, rename, or split (like
  `technical-debt-en-refactoring`, which W6 split into
  `process-technical-debt-register` and `process-refactoring-triggers`), the
  linkback keeps pointing at the PR that built the thing itself, not at the
  restructuring of this file — otherwise half the entries would suddenly
  point at the same "make it finer-grained" PR, and that tells a project
  nothing about *why* the question exists. `./check` only verifies that the
  field is a URL, not that it points at the right PR — that stays human work
  when writing the entry.

The ID is the heading (`##`). Never change an existing ID **once a project
has answered it** — projects reference it in their own
`WORKFLOW-ADOPTION.md`, and a rename makes the question resurface there.
An entry nobody has answered anywhere yet may be revised or replaced;
check that with `grep` across every `WORKFLOW-ADOPTION.md` before doing so.

**Section separators** are `###`, entries are `##`. That distinction isn't
cosmetic: the parser reads every `## ` heading as an entry, so a subheading
at that level would become a nameless entry.

**Naming.** The `spec-` prefix is reserved for the fifteen NFRs — one per
subsection under *Non-functional characteristics* in `templates/PRD.md`, and
nothing else. The review scope in the `pre-merge-review` skill keys on that
prefix, so a non-NFR named `spec-` would get wrongly swept into it. Process
agreements get `proces-`, test levels get `test-`.

**Retiring an entry.** Take it out of this file. Never answered anywhere?
Then just delete it — check that with a `grep` across every
`WORKFLOW-ADOPTION.md` file. Answered somewhere? Then move it to
`CHANGES-ARCHIEF.md`, with the ID unchanged and an explicit reason, so a
project can trace where its row came from. See that file for the full
procedure.

Don't leave the entry inert by just dropping the fields: since section
separators are `###`, a `## ` heading here is unconditionally an entry, and
the shared parser warns if it has no `Applies if`.

---

## ci-convention

- **Question:** Must this project follow the CI convention (CI calls only `check`, no separate checks in the workflow YAML)?
- **Default:** yes
- **Applies if:** has-check-command
- **Meaning version:** 2 — #248 narrowed this from `has-package-json` to
  `has-check-command`; a project that answered under the old predicate
  (a `package.json` but no executable `check`) may no longer be asked
  and is re-surfaced by `pending-changes.sh` for that reason (#258), not
  silently dropped from the asked set.
- **Yes means:** the project has a `check` script covering typecheck, lint,
  tests, and build, and a CI workflow that calls only that script.
  `adopt.sh` scaffolds `templates/ci.yml` if there's no workflow yet; a
  custom, more elaborate workflow is fine, as long as it follows the
  convention.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/2

## deploy-guards

- **Question:** Must this project apply the deploy-guards?
- **Default:** yes
- **Applies if:** has-deploy-script
- **Yes means:** the deploy script refuses to run from an unverified state,
  with the conditions per target environment from the `deploy-guards`
  skill. If that's not yet the case, make it a work item.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/3

## ci-on-pr-and-main

- **Question:** Must this project's CI run on pull requests *and* on pushes to `main`?
- **Default:** yes
- **Applies if:** has-check-command
- **Meaning version:** 2 — #248 narrowed this from `has-package-json` to
  `has-check-command`; a project that answered under the old predicate
  may no longer be asked and is re-surfaced by `pending-changes.sh` for
  that reason (#258), not silently dropped from the asked set.
- **Yes means:** the workflow has both a `pull_request` trigger and
  `push: branches: [main]`. The difference from only a push on the branch is
  substantial: `pull_request` evaluates the merged result, so it catches the
  case where two separately-green branches break together, and it's the
  form that can be set as a required check on a pull request. The push
  trigger is the backstop for whatever reaches `main` some other way. This
  is separate from `ci-convention`: that answer is about *what* the workflow
  does (call only `check`), this one is about *when* it runs. A project
  that already answered the first is never asked about the second.

  Two things worth knowing before answering "yes". First, this drops
  validation for a push to a feature branch with no pull request yet: the
  first CI signal then only arrives once the PR opens. That's the price of
  evaluating the merged result, and small in a workflow where the PR opens
  early. Second, this question inherits the scope of `has-check-command`
  (#248): a project with a CI workflow but no executable `check` doesn't
  get it, same as `ci-convention`.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/50

## ci-link-3-hard-block

- **Question:** Does this project's CI fail a pull request that references no issue (link 3, hard block)?
- **Default:** yes
- **Applies if:** has-check-command
- **Meaning version:** 2 — #248 narrowed this from `has-package-json` to
  `has-check-command`; a project that answered under the old predicate
  may no longer be asked and is re-surfaced by `pending-changes.sh` for
  that reason (#258), not silently dropped from the asked set.
- **Yes means:** `check-pr-issue-link.sh` is scaffolded (`adopt.sh`, see
  `templates/check-pr-issue-link.sh`) and the workflow calls it on the
  `pull_request` event, with the PR number as argument — see
  `templates/ci.yml`. Only the triggering PR is judged, no audit over
  history (F13 decision d, W19b). This is separate from `ci-on-pr-and-main`:
  that answer is about *when* the workflow runs, this one about an extra
  step it also performs. `scaffold_if_missing` never overwrites an existing
  `ci.yml`, so a project that already had one before W19b doesn't get the
  step automatically — this question makes that visible instead of letting
  it lie dormant. Since issue #85, `templates/ci.yml` also carries the
  `permissions: pull-requests: read` block this step needs — without it,
  it blocks every PR. Since issue #106, that block also includes
  `issues: read`: `closingIssuesReferences` (which this step reads) is
  about the linked issue itself, not the PR, and silently returns an empty
  list without that scope, even when the link genuinely exists —
  `pull-requests: read` alone turned out not to be enough (demonstrated
  empirically on PR #105, the same gap but in this repo's own workflow,
  issue #99). A project that scaffolded before #106 is missing
  `issues: read` — check that both `pull-requests: read` and `issues: read`
  apply to the `check` job (job- or workflow-level) — and must otherwise
  add it by hand or re-scaffold.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/75

## ci-detects-main-outside-pr

- **Question:** Does this project's CI fail a push to `main` that doesn't come from a pull request?
- **Default:** yes
- **Applies if:** has-check-command
- **Meaning version:** 2 — #248 narrowed this from `has-package-json` to
  `has-check-command`; a project that answered under the old predicate
  may no longer be asked and is re-surfaced by `pending-changes.sh` for
  that reason (#258), not silently dropped from the asked set.
- **Yes means:** `check-main-via-pr.sh` is scaffolded (`adopt.sh`, see
  `templates/check-main-via-pr.sh`) and the workflow calls it on the
  `push` event to `main`, with the commit SHA as argument — see
  `templates/ci.yml`. Detection, not prevention: the command has already
  run by then, but it's the only mechanism that works without GitHub
  Pro/a public repo (W27, F17). Judges only the incoming push, no audit
  over history. If the origin can't be established, the check fails —
  deliberately the opposite of the native git hooks (W26, `adopt.sh`
  always installs those, with no adoption question of their own), which
  let a push through when in doubt. `scaffold_if_missing` never overwrites
  an existing `ci.yml`, so a project that already had one before W27
  doesn't get the step automatically — this question makes that visible.
  Since issue #85, `templates/ci.yml` also carries the
  `permissions: pull-requests: read` block `check-main-via-pr.sh` needs —
  its absence is exactly what issue #83 exposed: that check called
  `gh api .../commits/$sha/pulls` and failed under the default, minimal
  token scope (which already includes `contents: read`). A project that
  scaffolded before that fix is missing the block — check whether
  `pull-requests: read` applies anywhere to the `check` job (job- or
  workflow-level) — and must otherwise add it by hand or re-scaffold.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/76

## ci-wait-for-cadence

- **Question:** Does merging in this project wait for CI via `wait-for-ci.sh` instead of polling by hand?
- **Default:** yes
- **Applies if:** has-check-command
- **Yes means:** `wait-for-ci.sh` is scaffolded (`adopt.sh`, see
  `templates/wait-for-ci.sh`) and used at merge time instead of an
  ad-hoc `gh pr checks` poll loop. The 5-minutes-then-1-minute cadence
  (issue #215: this repo's own CI clusters at 5.5-8 minutes, so a short
  fixed interval produces a dozen-plus premature "still pending" checks)
  was previously stated only as prose in `WORKFLOW.md`'s merge step —
  already always-loaded context, but nothing stopped an agent from
  improvising a shorter interval anyway. This question makes the
  script's existence visible to a project that adopted before it
  shipped (#265), the same way `ci-link-3-hard-block`/
  `ci-detects-main-outside-pr` make their own scripts visible.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/279

## ci-commit-check

- **Question:** Does this project declare a fast commit-time check (an executable `check-commit` at its root), so static checks still block a commit while the full `./check` runs in CI?
- **Default:** question
- **Applies if:** has-check-command
- **Yes means:** add an executable `check-commit` at the project root that runs only
  the fast, static part of `./check` (lint, typecheck, format; never the test suite)
  and finishes within 30 s. The shared `pre-commit` hook runs it with git's
  repo-local environment cleared, blocks the commit when it exits non-zero, and
  stops it with a warning (commit allowed) past 30 s. Example for an npm project:
  `#!/usr/bin/env bash` / `set -euo pipefail` / `npm run lint`. On *no*, or with no
  `check-commit`, commit time runs no check and prints one line saying the full
  `./check` runs in CI, which the merge guard requires to be green. Either way, red
  tests never block a commit or a push.
- **Reaches session:** hook: hooks/pre-commit
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/382

## traceability-link-1

- **Question:** Must this project offline-check that every functionality in `PRD.md` is covered by at least one scenario in `TEST-SCENARIOS.md`?
- **Default:** yes
- **Applies if:** always
- **Yes means:** the project has `check-traceability.sh` (scaffolded by
  `adopt.sh`) and calls it from its own `check`. Scenarios carry a
  `**Covers:**` field pointing at the functionality they describe.

  **"Yes" means retroactively too.** That's a deliberate choice, not a side
  effect. The script enforces at file level: as long as *no* scenario
  carries a `Covers:` field, it only warns — but once the first field is
  there, the requirement applies to **all** functionality in the PRD, even
  items unrelated to that piece of work. There's no gradual ramp-up: whoever
  fills in the field for the first time without bringing the rest along
  turns the project's entire backlog red in one commit.

  So only answer "yes" once the existing scenarios have their `Covers:`
  fields. For a project with a real backlog, that's its own piece of work,
  not a side note on the next PR — budget one line per scenario plus the
  judgment call of which scenario actually covers which functionality.

  Two more things that apply. A `PRD.md` with no ID headings is a warning,
  not an error: link 1 can't be checked there. And **duplicate IDs are a
  hard error**, even with no `Covers:` field at all — a reference to an ID
  that occurs twice can't be resolved unambiguously. A project with
  duplicate IDs fixes those first; `tennis-invoicing` is that case today.

  The prefix isn't fixed: `F`/`S` is customary, but a project that numbers
  its scenarios `R`/`A`/`B`/`P` works unchanged. Only the field counts — an
  ID in running text is not a reference.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/63

---

### Process and design depth

## process-prd

- **Question:** Does this project maintain a `PRD.md` as its normative specification?
- **Default:** yes
- **Applies if:** always
- **Yes means:** `PRD.md` exists and is kept current (as-built or design) — see `templates/PRD.md`.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/1

## architecture-document

- **Question:** Must this project record its architecture decisions in `ARCHITECTURE.md`?
- **Default:** yes
- **Applies if:** always
- **Yes means:** structural choices (platform, layers, data ownership, substantial dependencies) are recorded with criteria, weighed options, the decision, the architecture requirements that follow from it, and when the choice should be revisited. `adopt.sh` scaffolds the template.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/5

## process-context-document

- **Question:** Does this project maintain a `CONTEXT.md`: project jargon → meaning?
- **Default:** question
- **Applies if:** always
- **Yes means:** `CONTEXT.md` exists and is kept living — updated as a new
  term arises or changes meaning, not attempted complete in one go.
  Separate from `ARCHITECTURE.md`, which is about structural decisions, not
  language. `adopt.sh` scaffolds the template once this row is `yes`.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/72

## process-issue-tracking

- **Question:** Does this project split work into GitHub issues (epics/work items)?
- **Default:** question
- **Applies if:** always
- **Yes means:** `adopt.sh` refreshes `.github/ISSUE_TEMPLATE/`, and work gets split from the PRD into an `Epic` issue with `Work item` issues — see `templates/ISSUE_TEMPLATE/`.
- **Reaches session:** always-loaded: WORKFLOW.md, hook: hooks/git-guardrails
- **PR:** https://github.com/TiesL/claude-workflow/pull/1

## test-unit

- **Question:** Does this project have unit tests for its core logic?
- **Default:** yes
- **Applies if:** always
- **Yes means:** the core logic (ideally a domain layer with no external dependencies — see `spec-testability`) has unit tests, and `check` runs them.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/6

## test-feature-gwt

- **Question:** Does this project describe functionality as Given/When/Then scenarios?
- **Default:** yes
- **Applies if:** always
- **Yes means:** `TEST-SCENARIOS.md` exists and covers every functionality item from the PRD with at least one Given/When/Then scenario for the expected behavior — see `templates/TEST-SCENARIOS.md`. The failure scenarios alongside those fall under `spec-failure-modes`.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/1

## test-tdd-seams

- **Question:** Does this project work test-first on pre-agreed seams, with red-before-green discipline?
- **Default:** yes
- **Applies if:** always
- **Yes means:** tests touch only the public boundary (never internal
  implementation details), are demonstrably red before the implementation,
  and avoid the three named anti-patterns (implementation-coupled,
  tautological, horizontal slicing) — see the `tdd-seams` skill. On top of
  `test-unit`/`test-feature-gwt`, which only ask *whether* there are tests,
  not how.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/72

## test-integration

- **Question:** Does this project have automated integration tests (across component boundaries, against a real or simulated external dependency)?
- **Default:** question
- **Applies if:** always
- **Yes means:** besides unit tests, there are tests verifying the collaboration between components (or with an external platform), and `check` runs them — or an explicit reason why that isn't proportionate for this project.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/claude-workflow/pull/6

## quality-review-before-merge

- **Question:** Must every PR in this project get a quality review before the merge, with findings in the PR?
- **Default:** yes
- **Applies if:** always
- **Meaning version:** 5 — #735 and #699 (A95-A97; epic #907): the score
  table drives the Review floor. Review's table score, looked up in
  `policy/MODEL-SCORES.md` through `policy/model-ids.tsv` at the effort each
  marker records as `launch-effort`, must be strictly higher than
  Implementation's, on a different table model (#699), and
  `model-record-gate.sh` and `compliance-evidence.sh` check that pair. v4
  (#424, #413) had judged the floor on the model with no effort. v3 (#392) had
  replaced the different-model requirement: Review is at least as capable as
  Implementation, the cheapest option that clears it; the Review marker
  records why in `floor-basis`; `same-model-exception` is retired. A project
  that answered at v4, v3, v2 or v1 is re-surfaced to re-confirm (#254).
- **Yes means:** before the merge, a review runs with fresh context, with a
  model and effort whose score in the tracked score table is strictly higher
  than the Implementation stage's looked-up score, on a different table
  model, weighed against cost; the same model at another effort does not
  count. An effort counts only where the dispatch set it and
  the marker records it as `launch-effort`; the model and the effort are
  self-reported. The Review `model-record` marker carries
  `floor-basis="..."`: one sentence on why. `model-record-gate.sh` flags a
  missing `floor-basis`, a pair whose Review score is not strictly higher
  than Implementation's or that is the same table model on both sides, and
  a pair it cannot look up. These findings do not block. An author without
  `launch-effort` counts at its model's highest numeric score. If all prior
  lookup steps succeed and Review lacks `launch-effort` (`effort-unrecorded`),
  dispatch Review again with an explicit effort. Refer other lookup gaps
  and no eligible choice to the maintainer. Only a record on its own line,
  starting in column 0, counts. A value may not contain `"`, `<`, `>` or a
  control character. The review
  always checks complexity and dependencies (basic hygiene), plus exactly
  the NFRs whose corresponding `spec-*` question this project answered
  "yes" to. Findings go into the PR; every finding is either resolved or
  recorded under *Technical debt* in the PRD.
- **Reaches session:** always-loaded: WORKFLOW.md, hook: hooks/git-guardrails, gate: skills/pre-merge-review/model-record-gate.sh
- **PR:** https://github.com/TiesL/claude-workflow/pull/5

## ci-gate-on-merge

- **Question:** Does the merge guard also block `gh pr merge` when the PR has checks that didn't pass (alongside the existing block on a missing review marker)?
- **Default:** yes
- **Applies if:** always
- **Yes means:** the same guard that already blocks on a missing
  `pre-merge-review` marker (see `quality-review-before-merge`) now also
  blocks when `gh pr checks` reports a check that isn't `pass`/`skipping` —
  found after CI turned out red for six runs in a row, unnoticed (issue
  #81). Fails open without `gh`, network, or reported checks: a project
  with no CI (`ci-convention` doesn't apply, or isn't answered yet) reports
  no checks and so isn't blocked. The same `no` on
  `quality-review-before-merge` disables both checks — this isn't an
  independent on/off switch, since it's the same gate.
- **Policy for a genuinely code-less project (#245):** if this project has
  no check command and no CI configuration at all yet — not "answered no,"
  but nothing to gate in the first place — the honest answer is **`no` —
  not yet** (per `process-issue-tracking`'s "not yet" convention,
  `adoption-registry` skill), naming the trigger ("once a check command
  and CI config exist"), not `yes`. `yes` on this row is a claim that real
  CI gating is happening; a project with nothing to gate isn't doing that,
  even though the guard's fail-open behavior makes the practical effect
  identical either way. `skills/pre-merge-review/adoption-postcondition-gate.sh`
  (#239) is the mechanical backstop for a project that answers `yes`
  anyway without a real CI workflow.
- **Reaches session:** hook: hooks/git-guardrails
- **PR:** https://github.com/TiesL/claude-workflow/pull/82

## stray-closes-guard

- **Question:** Does the merge guard also block `gh pr merge` when a commit on the PR carries a closing keyword (`Closes #N`, `Fixes #N`, ...) for an issue the PR's own title/body doesn't also close?
- **Default:** yes
- **Applies if:** always
- **Yes means:** the same guard blocks when any constituent commit's
  message references an issue via GitHub's own closing-keyword grammar
  that isn't also in the PR's `closingIssuesReferences` — found concretely
  when an intermediate commit's "Closes #218" (a note-to-self, unrelated
  to that PR) survived into the squash-merge commit's message (which
  concatenates every constituent commit by default) and closed that issue
  for real (issue #223). Fails open without `gh` or network. The same
  `no` on `quality-review-before-merge` disables this check too — same
  gate, same rule as `ci-gate-on-merge` above.
- **Reaches session:** hook: hooks/git-guardrails
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/224

## process-technical-debt-register

- **Question:** Does this project keep a separate Technical debt register alongside Known limitations?
- **Default:** yes
- **Applies if:** always
- **Yes means:** `PRD.md` separates *Known limitations* (stays that way) from *Technical debt* (per line: why acceptable for now, and the trigger to address it) — both subsections are already in the template.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/5

## process-refactoring-triggers

- **Question:** Do the refactoring triggers from the `refactoring-triggers` skill apply to this project?
- **Default:** yes
- **Applies if:** always
- **Yes means:** a work item that would violate the recorded design doesn't get built anyway through a workaround — that's the signal for its own redesign work item. See the `refactoring-triggers` skill. The first trigger presupposes a recorded design; if this project has no `ARCHITECTURE.md` (see `architecture-document`), only the second and third trigger apply.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/5

## process-diagnose-bug

- **Question:** Does this project follow the mandatory order reproduction → hypotheses → regression test → fix when diagnosing a bug?
- **Default:** yes
- **Applies if:** always
- **Yes means:** first a deterministic, self-runnable reproduction; then
  falsifiable hypotheses, shown before they're tested; then a regression
  test that's red on the reproduction; only then the fix — see the
  `diagnose-bug` skill. A fix with no prior failing test proves nothing.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/claude-workflow/pull/72

## process-model-choice

- **Question:** Does this project apply capability/cost-aware model
  selection at every artifact-producing pipeline stage (Discovery,
  Planning, Test authoring, Implementation, Review) — not only at review?
- **Default:** yes
- **Applies if:** always
- **Meaning version:** 4 — #1047 (A96 addendum 1): for Review, provider
  comes before cost. A clearing choice of a provider other than
  Implementation's is taken before a cheaper one of Implementation's
  provider; a same-provider Review's `floor-basis` says why no other
  provider was available. v3 (#735, A95-A97; epic #907) made the score
  table drive the choice: each floor is stated as a floor score against
  `policy/MODEL-SCORES.md`, the evidence is the table's exact entry for the
  model and the effort, and an effort counts only where the dispatch set it
  (`launch-effort`). v2 (#424) had taken effort out of the marker. A project
  that answered under v3, v2 or v1 is re-surfaced to re-confirm (#254).
- **Yes means:** each stage's floor is assessed on that stage's own
  demands, never inherited from a previous stage's model, and stated as a
  floor score against the tracked score table; no skill or rule fixes a
  model, tier or score, so the rule doesn't go stale as new models ship. A
  choice is eligible when its exact table entry (model and effort) scores at
  least the floor score; among those, cost decides: the cheapest choice that
  clears it. For Review, provider comes first: a clearing choice of a
  provider other than Implementation's is taken before a cheaper one of
  Implementation's provider. When no other provider is available that
  clears, the cheapest clearing choice of Implementation's provider reviews
  and its `floor-basis` says why. This is a preference: never a referral,
  never a floor. Model and effort are an estimate per job, trading quality
  against token efficiency, not fixed per role. Review's floor score is
  Implementation's looked-up score, which the Review must beat strictly on a
  different table model (#699); authors (Developer, QA) should run on a
  less capable model than the Review, as a preference, not a floor.
  Discovery, having no predecessor, floors directly on the task's own
  demands. Every stage records which model was used, always, with the floor,
  the floor score, the selected table entry, its score and the cost reason —
  see the `model-choice` skill. Every dispatch sets the effort, and the
  marker records it as `launch-effort`. An author without `launch-effort`
  counts at its model's highest numeric score. If all prior lookup steps
  succeed and Review lacks `launch-effort` (`effort-unrecorded`), dispatch
  Review again with an explicit effort. Refer other lookup gaps and no
  eligible choice to the maintainer.
- **Reaches session:** always-loaded: WORKFLOW.md, gate: skills/pre-merge-review/model-record-gate.sh
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/236

## process-grilling-codebase-design-skills

- **Question:** Does this project want the `grilling` (relentless,
  round-based requirement elicitation) and `codebase-design` (deep-module
  decomposition vocabulary) skills?
- **Default:** yes
- **Applies if:** always
- **Yes means:** `adopt.sh`'s `install_skills()` globs `skills/`, so these
  two general-purpose method skills get symlinked into the project the
  same way every other skill does, no separate mechanism. Vendored
  verbatim from `mattpocock/skills` (MIT, static copy, not a live
  dependency) — see `skills/grilling/README.md` and
  `skills/codebase-design/README.md` for the pinned upstream commits.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/292

## process-multi-agent-roles

- **Question:** Does this project carry a change through the five separately dispatched roles (Product, Architect, QA, Developer, Reviewer) instead of one agent session doing every stage?
- **Default:** question
- **Applies if:** always
- **Meaning version:** 5 — #1169 adds a security checklist to the Reviewer
  contract: in every Review round the Reviewer answers its three questions and
  reports the answers as one line in the Review report. It adds no gate and
  does not change when `security-review` runs. #1022 adds duties for the rule
  in `write-spec`, "Which criteria get a test": QA sorts each criterion by it
  and records the group and the guard (and for group C adds the rule-check row
  or the gate's test); the Reviewer reports a wrong group, or a guard that does
  not cover the effect, as a `test` finding. Projects that answered under an
  older version re-confirm (#254). The v4 obligations remain in force:
  #645/PR #677 adds bounded temporary-decision and
  record/disclosure obligations to the role contract; #646 adds the sole route
  for a separately accepted and enabled `merge-risk-panel` delegation to allow
  an opted-in orchestrator to merge into `main` without per-PR approval. The
  shipped configuration is inert (`enabled:false`, `acceptance:null`);
  installation or a `yes` answer grants no merge authority. The v3 #647
  stage-selection and
  #651 epic stage-inheritance obligations (#663), and v2 #427 strict whole-line
  records and override-value requirements, also remain in force.
- **Yes means:** each work item's stages are dispatched to the roles in the
  `role-contracts` skill, in its fixed order, using `ROLE SESSION: Developer` for Implementation, each with its own write/action
  scope and input scope, by the orchestrating Claude Code session.
  At session start, every session of this project loads the skill's `ORCHESTRATOR.md` (the run
  rules: what is a work item, stage order, fresh dispatch, human override,
  stop-and-ask, resume) as always-loaded instructions, installed by `adopt.sh`
  (the `.claude/rules/sdg-orchestrator-core.md` link, or the Codex
  `AGENTS.md` orchestrator-core block), so the first work-item request starts
  the pipeline without being asked; a `no` or unanswered row installs
  nothing, and the `SessionStart` hook warns while a stale link remains. A run where one session played every role,
  without a recorded human override (`pipeline-override`), is flagged by
  `model-record-gate.sh` and refused by the merge guard (`gh pr merge`).
  The guard refuses inline-only stage records and overrides with `<` or `>`
  in a value. Records must be whole lines starting in column 0, read through
  A31's strict reader. Near-misses are named as context; only `role-played: `
  blocks. Without `gh` or network both let it through with an unchecked
  warning; a closing-reference HTTP 404 is ignored and leaves absent stages
  missing. The hook prints the warning; in the #430 AC3 run it appeared in the
  stream transcript only and did not reach the agent as command output (https://github.com/TiesL/spec-driven-guardrails/issues/430#issuecomment-6132587414).
  Epic release inheritance (#651, after #647): a same-repository
  release/<epic>-<slug> PR closing that epic and targeting the default branch
  derives Discovery, Planning, Test and Implementation from every child;
  Review stays on the release PR. The Epic fields, Work items list and merged
  release PRs must reconcile. Closed no-PR dispositions need child skips.
  Bounded, paginated reads fail open visibly as role-play-unchecked on errors,
  caps, timeouts or changed details. Manual epic overrides retain legacy
  output; a skip on any closing issue remains release-wide. Records and
  overrides are forgeable: this checks structure, not authenticated authority.
  The A18 and release-membership amendments require maintainer acceptance.
  Role conflicts escalate to the project's human decision-maker instead of
  being settled by whichever role spoke last. Create the five `role:*` labels
  (`role:product`, `role:architect`, `role:qa`, `role:dev`, `role:reviewer`)
  once in this project's own GitHub repo; the skill has the command. The three
  read-only evidence scripts (`compliance-evidence.sh`,
  `role-label-staleness.sh`, `classify-review-depth.sh`) are not installed:
  run them by path from the guardrails clone, as
  `$SPEC_DRIVEN_GUARDRAILS_DIR/<script>` with this project's checkout as the
  working directory, and they report on this project's repo. They need `gh`
  (with several git remotes, run `gh repo set-default` first).
  Costs more agent sessions per work item, on every work item, trivial ones
  included; worth it once a change is large enough that one session's blind
  spots matter. `adopt.sh` symlinks the `role-contracts` skill
  into every adopted project either way (it globs `skills/`); only the answer
  records whether this project follows it. The `PreToolUse` hook
  `hooks/agent-dispatch` denies an orchestrator's role dispatch on the
  `Agent` tool whose shape breaks a run rule (`ROLE SESSION:` prefix, no
  fork, `--stage` marker command, model, Reviewer PR, head SHA and
  carry-forward gate), quoting that rule's `ORCHESTRATOR.md` line; it fails
  open.
  #647 adds the canonical [Stage-selection panel](skills/role-contracts/SKILL.md#stage-selection-panel)
  and Standing human class decisions under Running the pipeline. Read them before
  selecting stages or posting a waiver; policy and README reference that source.
  Existing opt-in applies; no gate/core change or new adoption question.
- **Reaches session:** always-loaded: WORKFLOW.md, opt-in-loaded: skills/role-contracts/ORCHESTRATOR.md, hook: hooks/agent-dispatch, gate: skills/pre-merge-review/model-record-gate.sh
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/385

## release-branch-workflow

- **Question:** Does this project use a release branch between work-item
  branches and `main` for epics whose work items ship together?
- **Default:** question
- **Applies if:** always
- **Meaning version:** 3 — #1052: `main` reaches a release branch only through
  a dedicated sync work item merged with a merge commit; an ordinary work-item
  PR merges by squash, after a preflight with the method and the reviewed head.
  The guard enforces this in spec-driven-guardrails only. Projects answered
  under v2 re-confirm these obligations (#254).
- **Yes means:** an epic that Product+Architect explicitly judge to warrant
  it (recorded on the epic issue, no numeric threshold) gets a
  `release/<epic#>-<slug>` branch forked from `main`. Work-item PRs merge
  into it on CI-green + tests-pass, same low-ceremony path as any other PR.
  A work-item PR merges by squash, and `main` reaches the release branch only
  through a dedicated sync work item merged with a merge commit.
  Membership includes issues that gain the Epic field after branch opening.
  Before release approval, reconcile the fields, Work items list and merged
  release PRs; record the child count and epic ledger complete: yes|no in the
  Pipeline log. Yes requires closed children, complete evidence and merged
  closing PRs, except no-PR dispositions with all required child skips.
  An unchecked gate cannot justify yes. A fresh, always-thorough QA+Reviewer pass
  reviews the whole branch before the maintainer's explicit confirmation —
  which also decides the SemVer bump — merges it into `main`. The
  `release-branch-workflow` skill symlinks into every adopted project by
  `adopt.sh`; the `hooks/git-guardrails` merge-guard fix for release-branch
  PRs (treating any already-closed issue as never-stray) ships
  unconditionally via the same symlinked hook, independent of this answer.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/388

## process-dispatch-economy

- **Question:** Does this project take the `dispatch-economy` skill, which explains the continue-or-fresh limits and no-agent steps of the orchestrator rules and carries the transcript extraction command?
- **Default:** question
- **Applies if:** always
- **Yes means:** the `dispatch-economy` skill (reasoning, threshold
  derivation, local transcript extraction command, a worked log example) and
  `pipeline-log-fields.sh <issue>` (reports Pipeline log dispatch lines that
  miss a field, and agents over the flag limit without a reason; reports,
  never blocks) are available to the project. `adopt.sh` symlinks the skill
  into every adopted project either way (it globs `skills/`); the answer only
  records that the project takes it. No general preference: it matters once
  a project runs the five-role pipeline. The rules themselves (continue-or-fresh
  limits, the closed list of steps the orchestrator runs without an agent,
  brief and run scope) reach a session through the `process-multi-agent-roles`
  answer and its `ORCHESTRATOR.md`, not through this entry. The script
  needs `gh` and runs with this project's checkout as the working directory.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/536

## process-advance-merge-approval

- **Question:** May the maintainer approve a merge into `main` in advance ("merge once everything is green"), an approval that lapses on any required change?
- **Default:** question
- **Applies if:** always
- **Yes means:** the maintainer may approve a PR's merge into `main` in
  advance, and that counts as the confirmation of `WORKFLOW.md` step 4. It
  holds only while the branch is mergeable without further changes (Review
  approves, CI is green, every pre-merge check passes). The maintainer names
  no head SHA; the orchestrator records the head at approval and the head
  merged in the Pipeline log. A finding to fix, red CI or a failing gate
  lapses the approval and the session asks again after the fix; `gh pr
  update-branch` does not, when the new head is that one merge commit (first
  parent the approved head) and CI and the pre-merge checks are green again.
  A relayed approval counts only as the maintainer's verbatim words about
  that PR. On `no`, the approval is taken only after the work. Merge autonomy
  without a per-PR approval is #511, not this entry. Separately, the merge
  guard's up-to-date check (refuse `gh pr merge` while the PR is behind its
  base, remedy `gh pr update-branch`) ships through the symlinked
  `hooks/git-guardrails` regardless of this answer, behind the same switch as
  `quality-review-before-merge`.
- **Reaches session:** always-loaded: WORKFLOW.md
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/540

## process-model-routing

- **Question:** Should model children that this project's pipeline launches as separate processes through `route-child.sh` go through the local Caveman proxy, metered but with their text passed through uncut?
- **Default:** question
- **Applies if:** uses-multi-agent-roles
- **Yes means:** `route-child.sh <claude|codex> -- <command>` reads this
  answer (through `answered_yes`, on the git top level of the child's working
  directory) and routes the children started through it: a Claude child gets
  the proxy route, the first-party flag, the loopback on both `NO_PROXY` and
  `no_proxy` and the pass-through header on its own environment only; a Codex
  child gets the pass-through header as a per-run `-c` override. The wrapper
  refuses instead of falling back: exit 3 when the proxy does not answer, exit
  4 when the parent session is already routed, the inherited headers or a
  settings file would override what the wrapper adds, or the Codex config or
  the command's own arguments would not take the Caveman provider.
  `SDG_MODEL_ROUTE=off` switches routing off for one run (Codex then goes
  direct, and a profile or argument that would route it anyway refuses);
  nothing but this answer switches it on. Answering `no` switches the wrapper
  off, not compression: the wrapper then runs the command unchanged, and a
  Codex child that the user's own Codex config routes through the proxy still
  runs there compressed. The Orchestrator session, in-session subagents and
  the behavior runner stay outside the wrapper either way. Nothing is printed
  into a session: launching a stage through the wrapper is a launch rule for
  #640. Needs the proxy running on each machine that launches routed
  children; see `docs/model-routing.md`.
- **Reaches session:** none
- **PR:** https://github.com/TiesL/spec-driven-guardrails/pull/708

---

### Non-functional characteristics (NFRs)

The fifteen non-functional characteristics don't live here but in `nfr/` —
one file per characteristic, with the question, what "yes" means, and the
guidance together. They used to live both here and in `templates/PRD.md`
and had to be kept in sync by hand; now both are consumers of that same
register.

The scripts read both `CHANGES.md` and `nfr/`, so nothing changes for a
project: the same questions, at the same moments. Retirement there goes via
the `status: retired` field instead of a move to the archive.
