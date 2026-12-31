# spec-driven-guardrails

Guardrails for an AI coding agent working past toy-project size: what was decided stays
written down, and nothing merges without a traceable link back to a reviewed requirement.
Not an agent framework — shared conventions and scripts with Claude Code and Codex CLI/desktop adapters.

**SDG** is talk-only shorthand for this repository and the workflow it provides; an adopted project's installed copy is the "adopted copy", never "SDG", and no directory, variable, script or repository name changes.

## Releases and their themes

A tag is a human reference point: an adopted project follows `main` or pins a tag (see "Getting started"), and `CHANGELOG.md` holds the detail per release. To see how the repo itself is built, read [How this repo builds itself](#how-this-repo-builds-itself). A new release's row goes at the top of this table and may say `unreleased` until release prep dates it; the newest dated row's date and theme must match its CHANGELOG heading.

| Tag | Date | Theme |
|---|---|---|
| `v0.15.0` | 2026-12-31 | Security on record: every Review round answers three security questions, one rule decides which criteria get a test, and this repository gains a written threat model, three security checks in its CI that only report, and test runs that clean up after themselves and run a little faster. |
| `v0.14.0` | 2026-12-26 | More independent roles, stricter checks: roles update own branches, reviews by other AI provider if possible, QA's work checked for changes by other roles by hashing QA's scenarios and listing its commits, merge guard gap closed, release branches keep `main`'s history. |
| `v0.13.0` | 2026-12-11 | Smoother first adoption PR: the traceability check reports what it used to pass, an adoption PR's issue can be marked not a work item, and role contracts stop on a refused read. |
| `v0.12.0` | 2026-12-08 | Score-driven model + effort choice: Orchestrator picks model @ effort for a stage from a table of combo scores and passes its choice on dispatch. Review must use a different model (any effort) w/ table score > Implementation. |
| `v0.11.0` | 2026-12-05 | Less waiting on CI: two of the slowest test scenarios run in under half the time, and the macOS CI job's three parallel shards are now balanced by measured test time. |
| `v0.10.0` | 2026-12-02 | Less pipeline friction: faster CI, no deadlocks on role-split work on pre-commit hooks; deferred low-severity findings better placed on backlog; parallel pipelines coordinate on ID ranges*. |
| `v0.9.0` | 2026-11-30 | Process hygiene: work is checkpointed on `wip/<issue>-<slug>` branches and only checked heads reach the PR; the orchestrator core is always loaded; temporary role resources are removed only after safety checks. |
| `v0.8.0` | 2026-11-25 | Temporary-decision panel: Product, Architect and the orchestrator settle a question on record while the maintainer is away, pending the maintainer's decision; the merge-risk panel for autonomous merges into main ships inert. |
| `v0.7.0` | 2026-11-19 | Routed children: Claude and Codex runs launched as separate processes go through the Caveman proxy: opt-in per project, metered, text uncut, and fail-closed. The Orchestrator session stays direct for remote-control. |
| `v0.6.0` | 2026-11-04 | Stage-selection panel: choose which pipeline stages an item needs, within your standing waivers; epic release PRs pass the merge gate from their children's records. |
| `v0.5.1` | 2026-11-03 | Many low severity review findings resolved. See CHANGELOG.md for the improvements made |
| `v0.5.0` | 2026-10-26 | Faster CI, context-clear hint after merge to main (Claude Code and Codex), script to deliberately waive workflow stages |
| `v0.4.0` | 2026-10-13 | Process improvements for better QA. The Reviewer is fresh for every Review round, a finding-class loop-back rule applies, the merge guard is stricter, and macOS CI runs the full suite. |
| `v0.3.0` | 2026-10-04 | Autonomous multi-agent pipeline. Opted-in sessions apply the roles automatically, and the Reviewer must be at least as capable as the Implementation model. |
| `v0.2.1` | 2026-10-03 | Release-branch workflow. `release/<epic>-<slug>` becomes a real, adoptable mechanism. |
| `v0.2.0` | 2026-10-01 | Multi-agent roles as scripts and skills. Five roles become executable: Product, Architect, QA, Fullstack Developer, Reviewer. |
| `v0.1.0` | 2026-09-29 | Dogfooding, traceability, CI. The repo adopts its own workflow, requirements are traced through to code, and CI enforces it. |
| `from-md-to-mechanism` | 2026-09-06 | From Markdown to mechanism. Conventions move out of `.md` files into hooks, scripts, check and skills. |

\* **ID ranges.** When work items run in parallel, the orchestrator reserves a range of numbers for each item when it first assigns IDs of that kind, so the items do not claim the same number. `F` names a functional requirement in `PRD.md`, `S` a test scenario in `TEST-SCENARIOS.md`, `A` an architecture decision in `ARCHITECTURE.md`, `OR` an orchestrator run rule, and `D` a decision recorded on an issue.

## Who it's for, the problem, and the fix

Solo developers using an AI coding agent who want its decisions traceable and its merges
reviewed, without hand-writing that discipline into every new project. Also useful, without
adopting anything, to a BA/PO/PM who wants the UAT trail described in
[How work actually moves](#how-work-actually-moves). Not a replacement for a team's existing
review process, and not a team tool as shipped — it was built for the author's own solo
projects (see `USER-CLAUDE.md`). A Claude Code plugin conversion aimed at non-engineer
adoption is in progress (epic #282, `prep/claude-code-plugin/`) but not shipped.

**The problem.** Two things go wrong once an AI agent works on a project long enough to
matter: it forgets what was decided and why, and it merges things nobody reviewed.

**The fix.** `PRD.md` plus `TEST-SCENARIOS.md` fix the first — nothing is "decided" until it's
a spec entry a test scenario traces back to. Claude’s Bash merge guard blocks `gh pr merge` without a review marker pinned to the current commit and green CI, subject to its documented fail-open limits. Codex follows the same review agreements through instructions and shared artifact checks; its adapter defaults to no runtime shell interception, with explicit opt-in Bash merge interception available. The temporary-decision panel records bounded Product, Architect and orchestrator decisions pending the maintainer. The stage-selection panel selects pipeline stages within standing human waivers. The merge-risk panel for autonomous `main` merges is a proposal, inert by default and pending maintainer acceptance; `main` merges still require the maintainer's approval.

## How work actually moves

```mermaid
flowchart TD
    A["Human: write/update a PRD requirement\n(PRD.md, e.g. F13)"] --> B["Agent: draft a test scenario\nGiven/When/Then, **Covers:** F13"]
    B --> B2["Human: review and approve the scenario"]
    B2 --> C["Agent: file a GitHub issue\n(epic or work item), **Covers:** scenario ID"]
    C --> C2["Human: review and approve the issue"]
    C2 --> D["Agent: create the working branch\nwip/#lt;issue#gt;-#lt;slug#gt;, cut from main\n(or from the epic's release branch)"]
    D --> E["Agent: write a failing test first\n(TDD, red-before-green)"]
    E --> F["Agent: implement until the test is green"]
    F --> G["Agent: commit, checkpoint push\nto the wip branch"]
    G --> H["Agent: promote a checked head and open a PR\nfrom feature/#lt;issue#gt;-#lt;slug#gt; or fix/#lt;issue#gt;-#lt;slug#gt;\nbody includes 'Closes #issue'"]
    H --> I["CI: run `check`\n(same command as local)"]
    H --> J["Different agent instance:\nrun pre-merge-review skill\nin parallel with CI, not gated on it"]
    I -->|red| E
    J -->|findings| F
    J -->|clean| J2["Marker posted,\npinned to the reviewed commit SHA"]
    I -->|green| M
    J2 --> M["Merge guard: marker SHA == PR head SHA,\nand CI green?"]
    M -->|either missing or stale| N["Merge blocked\n(a later push invalidates a stale marker)"]
    M -->|"both hold, PR targets main"| K["Human: own review of the PR"]
    M -->|"both hold, PR targets a release branch (optional)"| R["Optional tier: merge into release/#lt;epic#gt;-#lt;slug#gt;\non clean review + green CI, no human confirm"]
    R -->|"epic ready: holistic review,\nrelease PR to main"| K
    K --> L["Human: confirm merge, explicitly"]
    L --> O["Merge to main\n+ clean up branch"]
    O --> P["Optional: tag a release\n(CHANGELOG.md)"]
    P --> Q["Human: run `deploy`\nmanual, guarded — never automatic"]

    H -.->|"Closes #issue"| C
    C -.->|"Covers: scenario"| B
    B -.->|"Covers: F13"| A
    S["BA/PO/PM: read the PR"] -.-> H
```

Review runs the moment the PR opens, in parallel with CI, not after it — a push after review
invalidates the marker by SHA, so nothing merges unreviewed. The dashed lines are the same
chain read backward: given a PR, a business analyst, product owner, or product manager can
trace it to the issue it closes, the scenario that issue covers, and the requirement that
scenario tests — a UAT trail, without reading code.

Work is checkpointed on the shared `wip/<issue>-<slug>` branch; the `feature/<issue>-<slug>`
or `fix/<issue>-<slug>` branch only publishes the PR and receives promoted, checked heads by
fast-forward push (#706, see `WORKFLOW.md`). Separate-process model children may use optional
`route-child.sh` routing through Caveman; `SDG_MODEL_ROUTE=off` disables routing for a run.
See [model routing](docs/model-routing.md). Each stage is backed by a concrete practice and
mechanism, listed in [Practices per stage](#practices-per-stage) under Reference.

**The optional release branch.** For an epic spanning several work items, this repo and every
adopted project can add a middle tier: a **release branch** (`release/<epic-number>-<slug>`,
forked from `main`). Each work item's PR targets the release branch, which merges into `main`
in one step once the whole epic is ready. The two merges are confirmed differently, on
purpose: a work item merges into the release branch on the executing session's own judgment
once review is clean and CI is green; the release branch merges into `main` only on the
maintainer's explicit confirmation under the shipped configuration, however many work items
merged cleanly underneath it. Individual work items land quickly, while the one decision that
matters — is this epic ready to ship? — stays a single, deliberate act. When to open one, who
may merge what into it, membership including late-added children, the mandatory holistic
review before it can go to the maintainer, and the version-bump proposal that merge carries
are in the `release-branch-workflow` skill.

**Five roles instead of one session.** In an opted-in project (this repo since v0.2.0, epic
#295), five separately dispatched agent roles carry a change instead of one session doing
everything: **Product** (are we building the right thing?), **Architect** (are we building it
the right way?), **QA** (how will we know it works?), **Developer** (builds it, tests
included), and **Reviewer** (independent final gate). Each role gets a quotable contract —
responsibilities, what it may write, and Reviewer's security triggers — in the installed
`role-contracts` skill. When roles disagree, the conflict escalates to a human instead of
being settled by whichever role spoke last.

An orchestrating Claude Code or Codex session with available fresh-role dispatch does the dispatching, so the "not an agent framework" line at the top still holds: this repo supplies contracts, run rules and evidence, not orchestrator software. Once the opted-in workflow is authorized, the orchestrator continues ordinary handoffs and finding routes without new confirmations; canonical `skills/role-contracts/ORCHESTRATOR.md` owns this rule and durable-artifact resume. Genuine human decisions/overrides, unavailable required fresh dispatch and confirmation before main merge remain stops. The stage-selection panel selects stages inside standing human class decisions; the temporary-decision panel records bounded decisions with independent model-floor evidence and issue-home disclosure. The merge-risk panel in `skills/merge-risk-panel/` and `policy/merge-autonomy.json` is a disabled, unaccepted proposal; `merge-risk-evidence.sh` is read-only, and it cannot approve a real merge before #701 and #682. The current `Developer` role uses the exact `ROLE SESSION: Developer` dispatch prefix. Model selection follows `skills/model-choice/`, with the tracked score table at `policy/MODEL-SCORES.md`. Adopting the pipeline is covered in [Opt-in practices](#opt-in-practices).

**Completion and the next conversation (#500).** Every successful merge into `main`, release
heads included, prints a reminder and the session continues; the reminder notes that a release
being tagged is tagged first. Merges into a release branch, tag commands and tag publication
give no reminder. Claude gets it from a synchronous Bash PostToolUse completion hook via the
existing settings symlink, covering the canonical `gh pr merge <n> --squash --delete-branch`,
an omitted target (a surviving branch, or recovered from the checkout reflog after branch
deletion, including gh's post-checkout fast-forward pull), output redirections and line
continuation; pipes, input redirections, wrappers, compound shell programs and a lost branch
fail open (no reminder). Codex uses instruction following; its optional --hooks merge guard
gives no completion reminder or reset. Rerun `adopt.sh --runtime codex <project>` and start a
fresh session to load the updated managed block. No new adoption question or opt-out.

Reset is the maintainer's action: Claude `/clear`, Codex CLI `/clear` or `/new`, Codex desktop
New chat (`Cmd+N` on macOS, `Ctrl+N` on Windows/Linux); a terminal clear is insufficient.
Script/adoption tests do not prove live reminder display or context reset; exact observations
and gaps are in [completion runtime evidence](docs/completion-runtime-evidence.md).

## What it costs, and where it doesn't hold

Adopting this enforces the discipline; it doesn't take you out of the loop. A PRD entry or
test scenario can be agent-drafted, but nothing is accepted without your review, and every
merge into `main` waits for your explicit confirmation under the shipped configuration. The merge-risk proposal is inert by default, pending separate maintainer acceptance; it grants no current merge authority. The six #645 instruction exercises remain UNRUN, a risk accepted when PR #677 merged.

Stated up front rather than discovered later:

- **No server-side enforcement on a free private repo.** GitHub branch protection needs a paid
  plan for a private repository, so in a typical adopted project a direct push to `main` is
  stopped only on your own machine — by the `git-guardrails` hook and the native
  `pre-commit`/`pre-push` hooks — and caught after the fact by CI's `check-main-via-pr.sh`.
  This repo is the exception: it's public, and `main` has real branch protection (PRs
  required, `check` must pass, administrators included).
- **Guardrails are machine-local** until `adopt.sh` runs there — a fresh clone doesn't have
  them yet.
- **Bash 3.2, Python 3, Claude Code and Codex CLI/desktop adapters.** Other agent products and Codex web are outside this scope. Live Codex loading and workflow behavior still require the recorded human dry runs below.
- **Native Windows is not supported yet.** On Windows, use WSL (a full Linux, covered by the
  Linux CI job) and keep the checkout inside the WSL file system, not under `/mnt/c`. See
  `PRD.md`, "Out of scope", for what supporting it would take.
- **Optional model routing can refuse a child run.** When a project opts into Caveman routing, `route-child.sh` fails closed if the proxy is unavailable or routing would be unsafe; `SDG_MODEL_ROUTE=off` opts out for that run. The orchestrator session remains direct.
- **Review has a ceiling.** `pre-merge-review` raises the floor; it's still model-based and
  can share a blind spot with the model that wrote the change.

## Getting started

### Prerequisites

Install these before using SDG. Scripts call `gh`, `python3` and `curl` directly and fail
partway through, not up front, if one is missing or `gh` is not authenticated.

| Tool | Required | Check | Install (macOS) |
|---|---|---|---|
| `git` | yes | `git --version` | `xcode-select --install` or `brew install git` |
| `gh` | yes, authenticated | `gh --version && gh auth status` | `brew install gh`, then `gh auth login` |
| `python3` | yes | `python3 --version` | `xcode-select --install` or `brew install python` |
| `curl` | yes | `curl --version` | ships with macOS |
| `gitleaks` | recommended; without it `pre-push` skips the secret scan (CI still scans) | `gitleaks version` | `brew install gitleaks` |
| Caveman CLI | optional, only for `route-child.sh` / `process-model-routing` | `caveman --version`; proxy: `curl -s -o /dev/null http://127.0.0.1:8787/ && echo up` | install per the Caveman project; tested version 4.1.0 |

On Linux, install the same tools with your distribution's package manager.

SDG documents no minimum versions. Known working: git 2.54.0, gh 2.96.0, python3 3.9.6, gitleaks 8.30.1.
Caveman tested: 4.1.0 (`bin-v4.1.0`).

The Caveman CLI is optional. It is needed only for `route-child.sh` and the
`process-model-routing` opt-in (routing is opt-in per project); without it nothing
else in the workflow changes. See [`docs/model-routing.md`](docs/model-routing.md). SDG does
not document where to get Caveman, so no install command is given here. Two side effects of
its installer to know about (#707):

- It may add `env.ANTHROPIC_BASE_URL` to `~/.claude/settings.json`, which breaks Remote
  Control. Remove that entry.
- It sets `model_provider = "caveman"` in `~/.codex/config.toml`, so all Codex traffic then
  depends on the proxy.

**Pin a specific release** (recommended unless you want to follow `main` as it changes):

```bash
git clone <this repo>
cd spec-driven-guardrails
./install.sh              # pins to the latest tag
```

Then set `SPEC_DRIVEN_GUARDRAILS_DIR` to that clone's path in your shell profile, and adopt a
project:

```bash
cd /path/to/your/project
"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh"
```

This symlinks `CLAUDE.md`, `.claude/settings.json` and the skills into the project, installs
the native git hooks, and scaffolds `PRD.md`/`TEST-SCENARIOS.md` if they don't
already exist. It copies the issue templates only when `.github/ISSUE_TEMPLATE/` already
exists or `process-issue-tracking` is answered yes. The symlinks are created locally and
never committed: a project lives at a
different path on each machine, so no committed symlink, relative or absolute, could be right
on all of them. Re-run `adopt.sh` any time to refresh; it's idempotent.

**Under `blockReadsOutsideWorkingDirectories`.** The skill links in `.claude/skills/` point into the guardrails clone, outside your project. So with Claude Code's `permissions.blockReadsOutsideWorkingDirectories` on, the Read tool refuses the skill files. It also refuses the templates, policy files and `.claude/rules/` files in the clone that roles are told to read. In the recorded runs (Claude Code 2.1.337), the Skill tool still loaded a linked skill, and the Claude Code hooks and the native git hooks still ran. `/add-dir` on the clone grants write access as well as read access. A role that cannot read its input stops and reports the path, the tool and the refusal text; it does not read the file through Bash or another tool. The route that removes these limits is tracked in [#925](https://github.com/TiesL/spec-driven-guardrails/issues/925).

Upgrading later: `./install.sh <new-tag>` in the same clone. To follow `main` live instead of
a pinned tag (the author's own setup, across multiple machines), skip `install.sh` and set
`SPEC_DRIVEN_GUARDRAILS_DIR` to a plain clone instead.

**Known pitfall:** checking out a branch that predates a project's adoption silently replaces
the local symlinks with tracked files of the same name. Fix it by merging `main` into that
branch once (permanent), or just re-run `adopt.sh` (idempotent, no risk either way).

**Tracking what a project has and hasn't adopted:** `WORKFLOW-ADOPTION.md` in that project
records its answer to each entry in this repo's `CHANGES.md`; a `SessionStart` hook reports
what's still open. See the `adoption-registry` skill for the full mechanism.

### Codex CLI and desktop setup

Clone/pin this workflow checkout on each machine as above, set
`SPEC_DRIVEN_GUARDRAILS_DIR` to that machine's local checkout and run:

```bash
"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh" --runtime codex /path/to/project
"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh" --status --runtime codex /path/to/project
```

Omitting runtime means Claude; omitting project means the current directory.
`install.sh [tag]` only selects this checkout's version and never adopts a project.
Repeat adoption repairs/updates local installation after checkout, version or machine
changes. Status is read-only and compares managed bytes/link provenance: 0 is structurally
current, 1 is incomplete/stale/conflicting and 2 is invalid or unreadable input. Adoption
exits 0 installed, 1 conflict/operational failure and 2 invalid arguments. Neither success
establishes actual instruction loading.

Codex owns one marked block in root AGENTS.md (surrounding project bytes survive) and
individual `.agents/skills/<name>` links (project skills are preserved). Ignored local
`.guardrails/source` and `installation.json` record exact owned targets, not adoption
decisions; only exact managed children are ignored, and no machine-specific path enters the
committed block. AGENTS.override.md, AGENTS symlinks, malformed markers/provenance, project
files in managed skill paths, foreign/broken unrecorded links and tracked absolute managed
links conflict before project/index writes: resolve the named conflict explicitly and rerun.
The installer never silently edits the Codex index. Unexpected write failures report
incomplete installation; transactional rollback is not promised. Claude's existing
CLAUDE/settings/skills paths and legacy backup handling remain separate.

Open a fresh CLI/desktop session after adoption/update and verify actual loading: run and read
`.guardrails/source/session-context.sh --runtime codex .` and each invoked
`.agents/skills/<name>/SKILL.md` before dependent work. The same canonical
grilling/role-contracts bodies serve both surfaces; no plugin publication is required. For
shared scripts, export `SPEC_DRIVEN_GUARDRAILS_DIR` before you start the session, set to
the physical path of the local `.guardrails/source` checkout; the session does not set it.
A session that finds no path (none in its dispatch prompt, and `printenv
SPEC_DRIVEN_GUARDRAILS_DIR` prints nothing) stops that step and reports that the variable
is empty, naming the script; it does not look for the checkout another way. Claude-only
skill path examples map to
`.agents/skills` in Codex; runtime frontmatter is not an enforcement guarantee.
[Official instruction discovery](https://learn.chatgpt.com/docs/agent-configuration/agents-md)
documents override/deeper precedence and the default 32 KiB combined instruction budget;
[official skill discovery](https://learn.chatgpt.com/docs/build-skills) documents
`.agents/skills`, symlink support and reading skill bodies on invocation (consulted
2026-10-13). Parent/deeper instructions, instruction budget, unsupported versions or withheld
trust may suppress guidance; report that before relying on it.

Default adoption preserves all Codex config/trust/permissions/hooks/plugin state, and, without
opt-in, status reports `runtime-hooks: not-installed; runtime shell interception unavailable`. Bash merge
interception is an explicit opt-in, `adopt.sh --runtime codex --hooks [project]`; what it
installs, its status output and its limits are in [Codex merge hook](#codex-merge-hook) under
Reference. Use the required `merge-preflight.sh` before merging, including when interception
is unavailable. Real CLI, desktop, Claude and second-machine observations remain outstanding
in [the runtime dry-run matrix](docs/codex-dry-runs.md). Structural tests supplement those
observations and never certify live continuation or behavioral compliance.

How each mechanism works in Claude Code and in Codex: see the
[mechanism table](#claude-code-and-codex-mechanisms) in Reference.

### Opt-in practices

Two practices from [How work actually moves](#how-work-actually-moves) are opt-ins an adopted
project is asked about: the five-role pipeline (the `process-multi-agent-roles` question) and
the release-branch tier (the `release-branch-workflow` question; its answer goes in
`WORKFLOW-ADOPTION.md`, and the project gets the `release-branch-workflow` skill installed).

**Adopting the five-role pipeline.** `adopt.sh` symlinks the `role-contracts` skill into every
adopted project like any other skill. Whether the project actually follows the pipeline is the
opt-in `process-multi-agent-roles` question in `CHANGES.md` (default: `question`, no general
preference). Adopters that answered under an older meaning version are asked to confirm again: v5 adds the Reviewer security checklist (#1169) and the QA and Reviewer duties of the rule for which criteria get a test (#1022), v4 the temporary-decision duties and the conditional merge-risk route; answering yes grants no merge authority. `pending-changes.sh` raises it, and the `adoption-registry` skill handles the answer.
The skill is self-contained: it names the `role:<name>` labels and the `model-record` markers,
and points at canonical installed skills. Built-in Claude Code review capabilities (`security-review`, `code-review`) remain runtime-dependent; unavailable required dispatch/capability is handled through the shared stop/override contract.

**Claude: automatic from the first work item.** Once the row says yes, `adopt.sh` links
`.claude/rules/sdg-orchestrator-core.md` to the skill's `ORCHESTRATOR.md`, which Claude Code
loads into every session of that project (Codex gets the same bytes as an `AGENTS.md` block):
what counts as a work item, the stage order with labels and markers, dispatching each role as
a fresh agent (never a fork), the human override record, what to do when dispatch isn't
available, and how to resume. So a session that gets a work-item request starts the pipeline
without being asked. A `no` or unanswered row installs nothing. This repo answers its own row
yes, with no special case. The `SessionStart` hook's `session-context.sh` warns when that link
doesn't match the answer, and when the project's `CLAUDE.md` is no longer the link to
`WORKFLOW.md`. Before merge, `model-record-gate.sh` flags a run where one session played every
role (several stages' markers in one text, or a stage missing), and the merge guard refuses
`gh pr merge` on it unless the human recorded a `pipeline-override`. Without `gh` or network,
both let the merge through.

What is mechanical and what isn't: the hook delivering the rules, the gate's finding and the
merge guard's refusal are tested. Whether a live session then *follows* the rules (starts the
pipeline unprompted, leaves a question alone, never nests a pipeline inside a role session,
stops and asks when it can't dispatch, resumes at the right stage) is model behaviour; only a
human dry run checks it, ideally followed by `model-record-gate.sh` on the dry run's PR.
Checked once on Claude Code 2.1.287 in headless mode (#371): `SessionStart` output reaches the
top-level session but not a freshly dispatched subagent, and the hook fires again on resume
and after compaction. A session that deliberately forges five separate stage comments is not
detected.

Three read-only scripts provide the evidence:

- **`compliance-evidence.sh`** — renders an evidence table for a PR from what already exists
  (model-record markers, review markers, CI, PR↔issue links).
- **`role-label-staleness.sh`** — flags an issue's `role:<name>` label once it's fallen behind
  the pipeline stage its own evidence shows.
- **`classify-review-depth.sh`** — classifies a PR as needing a `quick` or `thorough` review,
  reusing Reviewer's own security-trigger categories rather than inventing a second taxonomy.

What an adopted project **gets**: the `role-contracts` skill, the opt-in question, the
session-start rules and the merge-time check once it answers yes, and permission to run the
three evidence scripts against its own repo. What it does **not** get: orchestrator software
(the orchestrating session follows canonical `ORCHESTRATOR.md`; Codex reads it from the `AGENTS.md` core block)
and any installed copy of the evidence scripts (`compliance-evidence.sh` and the other two). They are not installed into
the project and not wired into its `check` or CI, and they are read-only. Run them by path from
the guardrails clone, with the adopted
project's checkout as the working directory, so they address that project's repo:

```bash
"$SPEC_DRIVEN_GUARDRAILS_DIR/compliance-evidence.sh" <pr-number>
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-label-staleness.sh" <issue-number>
"$SPEC_DRIVEN_GUARDRAILS_DIR/classify-review-depth.sh" <pr-number>
```

The gates assume this repo's conventions (`model-record` markers, the `pre-merge-review`
marker, `Covers:` links), so a project that did not adopt the related entries sees
`not-evidenced` rows. That is a correct report, not an error.

Prerequisites: those in [Prerequisites](#prerequisites), `SPEC_DRIVEN_GUARDRAILS_DIR`
set to the clone (as for `adopt.sh`), and, if you want `role-label-staleness.sh` to say
anything, the five `role:<name>` labels created once in the project's own repo. The
`role-contracts` skill has the command to create the labels. In a checkout with several git
remotes (for example a fork plus `upstream`), run `gh repo set-default` first, or the scripts
may report on a different repo than you expect.

## How this repo builds itself

This repository builds itself with the workflow it ships. By default an adopted project gets
one agent session carrying a change through every stage of the diagram, with a human at the
approval points; this repo follows that workflow too and adds both opt-in practices on top:
the five roles and, for epics, the optional release branch.

Which release the five-role pipeline would land in was deliberately left as an open question
in the design, not to be answered until the pipeline had run end-to-end on a real work item.
That run happened on 2026-09-30 (#328, all five roles, with genuine findings caught and fixed
at every stage) and settled it: v0.2.0. The full design record lives in
`prep/multi-agent-development/`.

`release/295-multi-agent-workflow-v1` (→ v0.2.0) ran the release branch tier as an informal
precedent (issue #309) before the mechanism itself had a name or a skill. Epic #370 formalized
it into what "How work actually moves" describes — and ran on its own release branch,
`release/370-release-branch-workflow`, dogfooding the mechanism it specifies.

### Keeping this repository's backlog current

This recipe applies to TiesL/spec-driven-guardrails and TiesL Project 1.
Maintain the backlog at creation, relation or stage changes, reprioritization
and closure. Issue-body fields are the source of truth for scope and relations;
native relations mirror settled body declarations. Board Backlog rank and
Horizon are authoritative for ordering, subject to confirmed maintainer decisions.

Product authors reconciled bodies and reciprocal declarations. The orchestrator
publishes Product's bodies unchanged, using a temporary body file and
`gh issue create/edit --body-file`, and mirrors only settled metadata under
OR46(d). Contradictions return to the owner; an undecided priority returns to
Product for a proposal and the maintainer for confirmation.

- Work items declare `**Epic:** #N`; nested epics name their parent, while
  top-level epics have no parent. Keep each epic's `## Work items` list reciprocal.
  Record realized `**Covers:**` identifiers, rather than proposed coverage.
- Write `**Blocked by:** none` and `**Blocks:** none` for empty dependency sets.
  Keep both dependency ends consistent, including inverse `Blocks` declarations.
  Remove obsolete edges and old parent links when relations change; reconcile
  the old and new epic child lists before mirroring native relations.
- Maintain type/status/active-role labels using the existing issue-label rules.
  Inactive items need no invented active role. Closed issues shed active
  status/role labels.
- Read current bodies, labels, native relations and project data before applying
  settled changes, then read back and verify each result. Use REST numeric IDs
  for native operations, distinct from issue numbers, node IDs and project-item
  IDs; read the actual identifiers required by each operation. Confirm automatic
  membership before attempting a manual add to Project 1.

Apply only confirmed rank and Horizon values. Retain epic ordering; child rank
follows inheritance from its epic when that is the decided order. Proposals
remain unapplied until confirmed. Each empty field needs a durable note naming
its reason, proposed value (or explicitly undecided value), disposition
`awaiting-maintainer` or `parked`, and a decision/reference URL. Parked fields
cite a documented decision reference. Explain inheritance explicitly in the
child's note. One documented field cannot excuse the other missing field:
Backlog rank and Horizon each need their own record. Use this table in the body
or a linked issue comment:

| Field | Reason | Proposed value | Disposition | Decision/reference |
| --- | --- | --- | --- | --- |
| Backlog rank | Reason for leaving this field empty, including inheritance | Value or undecided | awaiting-maintainer or parked | Decision URL |
| Horizon | Reason for leaving this field empty | Value or undecided | awaiting-maintainer or parked | Decision URL |

Project 1's lifecycle follows this mapping:

| Issue lifecycle | Project 1 Status |
| --- | --- |
| Backlog | Backlog |
| Active Discovery / Planning / Test / Implementation | In progress |
| Review | In review |
| Verified CLOSED | Done |

Ready requires an explicit maintainer decision. Blocked work retains its stage
Status and a visible blocked reason. Indeterminate lifecycle cannot establish
agreement; obtain the owner's decision before claiming consistency.

Use existing enabled workflows first before manual corrections. Verify actual
PR linkage (including the closing reference in the PR body), issue membership,
and freshly read issue state and board Status. A release child's PR merge alone
is insufficient for closure: record completion and the PR link, explicitly close
the child under the release-branch workflow, then verify CLOSED and board Done.
Keep the epic closure rules: all work items complete or accounted for, epic
acceptance criteria verified, required completion review recorded and owner
confirmation obtained. Do not add duplicate automation or change project settings.

Run `./backlog-drift.sh` on request for a read-only snapshot of this repository
and Project 1, from any directory. It reports linked observed and expected values
with evidence URLs, and aggregate clean, drift or incomplete results; it performs
no repairs. Any non-success gh response is reported to the human with a safe
operation description, affected issue URLs and checks left incomplete. Skip the
affected issue's remaining checks. A failed or partial read establishes neither
absence nor drift nor clean; retain prior findings and continue unaffected issues.
A failed global inventory leaves its unknown remainder explicitly unenumerated.

For maintenance failures, record desired state and log completed, failed and
unattempted operations in the Pipeline log or a durable issue note. Stop dependent
writes and report the failure to the human. Never call a partial sequence
synchronized or complete without read-back. Never guess a repair or rollback
state, retry blindly, or expose credentials or raw server stderr.

## Reference

<details>
<summary>Where everything lives (expand if you need it — most people don't)</summary>

**What adoption installs into a project** — symlinked, so it stays current:

| File | Purpose |
|---|---|
| `WORKFLOW.md` | The workflow text (branch/PR/session steps, spec process) plus a routing table to every skill. Symlinked as `CLAUDE.md`. |
| `settings/session-hooks.json` | `SessionStart`/`SessionEnd` hooks, `attribution.commit`. Symlinked as `.claude/settings.json`. |
| `hooks/` | `git-guardrails` (the `PreToolUse` guard against destructive git commands, plus the merge guard, and the refusal of unscoped `pkill`/`killall`; fails open on a broken environment), `push-after-commit`, and the native git hooks `pre-commit`/`pre-push`/`commit-msg`, which cover commits and pushes made outside Claude Code. |
| `skills/` | Canonical shared skills — see `WORKFLOW.md`'s routing table for the current list. Symlinked into `.claude/skills/`. |
| `USER-CLAUDE.md` | Trigger for the per-machine adoption prompt. Symlinked as `~/.claude/CLAUDE.md`. |

**What adoption scaffolds into a project** — copied once, never overwritten once filled in:

| File | Purpose |
|---|---|
| `templates/PRD.md`, `templates/TEST-SCENARIOS.md`, `templates/ARCHITECTURE.md` | Spec scaffolds (`write-spec` skill). |
| `templates/check-traceability.sh` | Link 1 of the traceability chain: every requirement has a scenario, every `Covers:` reference resolves. Offline. |
| `templates/ci.yml` | Generic GitHub Actions CI that runs the project's own `check` (`check-convention` skill), plus a secret scan; npm setup only if a `package.json` exists. Scaffolded only once the project has an executable `check`. |
| `templates/check-pr-issue-link.sh`, `templates/check-main-via-pr.sh`, `templates/wait-for-ci.sh` | Scaffolded alongside `ci.yml`: fail a PR that names no issue; detect a commit on `main` that didn't come through a PR; wait for CI at a cadence derived from recent successful runs instead of polling by hand. |
| `templates/CONTEXT.md` | Optional project-jargon glossary, only if the project opts in. |
| `templates/ISSUE_TEMPLATE/` | GitHub issue templates — the exception: refreshed on every `adopt.sh` run once `.github/ISSUE_TEMPLATE/` exists (created on the first run after `process-issue-tracking` is answered yes); GitHub renders them server-side, so they can't be symlinked. |

**The machinery behind adoption:**

| File | Purpose |
|---|---|
| `adopt.sh` / `install.sh` | Create/refresh a project's local symlinks and scaffolds; pin a clone to a tagged release. |
| `CHANGES.md` / `CHANGES-ARCHIEF.md` | Adoptable workflow changes as closed yes/no questions, and their retired predecessors. |
| `nfr/` | Non-functional requirement registry — one file per attribute, source for `CHANGES.md`'s `spec-*` rows and every adopted `PRD.md`. |
| `lib/` | Shared bash: `changes.sh` (parser/predicates), `nfr.sh` (registry reader). |
| `pending-changes.sh` | What from `CHANGES.md`/`nfr/` still needs an answer in a given project. |
| `route-child.sh` | Optional separate-process child routing through Caveman, and the kill hook it gives a `claude` child that starts outside an adopted checkout; see `docs/model-routing.md`. |
| `codex-role-launch.sh` | Launch an isolated-clone Codex role with its own Git directory writable; see `docs/codex-role-launch.md`. |
| `role-process.sh` | Launch a pipeline role as a routed, detached process: `launch` (requires `--effort <label>`), `wait`, `resume` and `post`; see `docs/model-routing.md`. |
| `session-context.sh` | At session start: prints no rule text; warns when the project's `CLAUDE.md` link is gone or its orchestrator-core link doesn't match its answer (Codex: the adoption status warning). |

**This repo's own internals** — not installed anywhere else:

| File | Purpose |
|---|---|
| `check` | This repo's own CI entrypoint — syntax, JSON, NFR drift, PR linkbacks, shellcheck, tests. |
| `check-traceability.sh`, `wait-for-ci.sh` | This repo's own copies of the templates above. |
| `check-no-dutch.sh`, `check-no-quote-break.sh`, `check-no-sigpipe-race.sh`, `check-scenario-file-sync.sh` | Hygiene checks run from `check`, each guarding against a specific defect that happened here once. |
| `find-shared-vocabulary.sh`, `generate-prd-block` | Generators: shared-vocabulary candidates across adopted projects; the NFR block in `templates/PRD.md` from `nfr/`. |
| `epic-auto-close.sh` | Closes an epic from CI once every issue naming it is closed. |
| `pipeline-override.sh` | Posts human waiver records (OR34). From the project checkout run `$SPEC_DRIVEN_GUARDRAILS_DIR/pipeline-override.sh`; first read Running the pipeline in the installed `role-contracts` skill, including Stage-selection panel and Standing human class decisions. |
| `merge-risk-evidence.sh`, `policy/merge-autonomy.json` | Read-only merge-risk evidence and disabled proposal configuration. |
| `policy/MODEL-SCORES-2026-11-11.md` | The dated score snapshot that the #646 merge-risk proposal (F71) cites; frozen, not the live table. |
| `local-macos-evidence.sh`, `local-macos-fallback` | `run <pr>`: the full suite of a PR's GitHub merge ref on the maintainer's Mac (76 to 80 minutes, 120-minute timeout), published as a linked log comment chain plus one canonical v1 record comment (A83, A84). `verify <pr>`: the PR's typed CI verdict, which this repo's merge guard, `merge-preflight.sh` and `wait-for-ci.sh` use (A88). `run` accepts only the maintainer's own pull requests. `local-macos-fallback` is the on/off switch, read from `main`; see `--help`. |
| `compliance-evidence.sh`, `role-label-staleness.sh`, `classify-review-depth.sh` | The multi-agent evidence scripts described in [Opt-in practices](#opt-in-practices). |
| `ARCHITECTURE.md`, `PRD.md`, `TEST-SCENARIOS.md`, `CONTEXT.md`, `WORKFLOW-ADOPTION.md`, `CHANGELOG.md` | This repo's own filled-in copies — it adopts the workflow it defines. |
| `test/` | This repo's own test suite (`run.sh`, `lib.sh`, `cases/`, `fixtures/`). |
| `prep/<slug>/` | Thinking done before a decision, for a new product or release (a "co-thinking session": Orchestrator + Product + Architect only). Directional until explicitly accepted, then promoted into a real epic; kept afterward as a record. Examples: `prep/multi-agent-development/` (epics #65/#295, released as v0.2.0) and `prep/claude-code-plugin/` (epic #282). |

</details>

### Claude Code and Codex mechanisms

| Mechanism | Claude Code | Codex CLI/desktop | Shared coverage/limits |
| --- | --- | --- | --- |
| Session context/fetch | SessionStart configured hook | Explicit reads/fetch instructions | Network/read failures remain visible; installation is not loading |
| Destructive Git/issue-first/merge | Bash PreToolUse configured guard | Instructions/manual checks; optional Bash merge hook via --hooks | Non-Bash/indirect paths and Claude fail-open limits remain |
| Commit/session push | PostToolUse/SessionEnd configured hooks | Explicit push instructions | Branch exceptions/post-action failures remain |
| Native Git hooks | pre-commit/commit-msg/pre-push | Same hooks | Foreign hooks/hooksPath/--no-verify/dependencies/escape hatches; do not intercept gh pr merge |
| Evidence/check/CI | Existing public commands | Same commands and parsers | Artifacts only; cannot prove identity, authorship, freshness or obedience |
| Five-role dispatch | Available fresh session tool | Runtime-dependent fresh session tool | Unavailable required dispatch stops for existing human override; no role collapse |

### Codex merge hook

Explicit `adopt.sh --runtime codex --hooks [project]` owns one dedicated Bash
PreToolUse definition in project `.codex/hooks.json`, recorded in local installation
provenance. It preserves unrelated JSON hooks, config.toml (including inline hooks),
user/global hooks and trust/permission/plugin settings. Repeat opt-in updates only
the exact recorded definition; edits, duplicates, malformed data and symlink paths
conflict before writes. Default adoption after opt-in retains the hook.
The installed command uses `.codex/sdg-guard/hooks/git-guardrails --merge-only`;
other Bash commands pass. The thirteen-file copy preserves source bytes, modes and
sibling layout, with revision and file digests in `MANIFEST`. Version-4 local
provenance records ownership, the manifest digest and a strictly validated refresh
transaction; the bundle is gitignored. Versions 1–3 remain readable and upgrade
only on explicit bundle adoption.

The optional bundle includes the model-record gate's lookup Module
(`lib/model-scores.sh`), live model-and-effort score table
(`policy/MODEL-SCORES.md`) and exact runtime-ID mapping
(`policy/model-ids.tsv`). The full inventory is in
[`adapters/codex/guard-bundle.list`](adapters/codex/guard-bundle.list).

Only explicit `--hooks` refreshes it, preserving foreign `.codex/` files and
reporting changed paths and old/new revisions. Default adoption retains the copy
without refreshing it. Refresh builds and verifies staging, then atomically
exchanges directories using macOS renameatx_np/RENAME_SWAP or Linux
renameat2/RENAME_EXCHANGE through Python ctypes. Unsupported exchange refuses
refresh; there is no fallback publication mechanism. Adoption writers are
serialized, and installation-record updates use atomic replacement.
Serialization prevents accidental overlap of adoption writers; a same-user process
that deliberately forges the re-execution handoff is outside the threat model.
Unrecorded or tampered bundles and symlinks at `.codex`,
`sdg-guard` or inside the bundle conflict before writes.
The first migration requires one further review and trust in `/hooks`; later
content-only refreshes do not re-prompt. TiesL must refresh or recover outside
the sandbox, while no hook is executing, and prevent hook execution until it
completes. Exchange does not pin generations for concurrently running hooks.
Interrupted refresh reports recovery pending (exit 1). Only a second explicit
`--hooks` run authorizes recovery; default adoption and status never recover or
clean up staging. Interrupted preparation discards validated transaction-owned
staging and rebuilds from the source available at retry time, recording its new
target digest. Ready and cleanup transactions recover their recorded generations
before considering a further refresh. Cleanup retains the old MANIFEST until
all old payload files and directories are removed.
Bundle protection remains [A] pending live proof; the baseline keeps the merge
hook optional and off. See [the permission baseline](adapters/codex/permission-baseline.md)
for the live follow-up and policy, environment and PATH limits.

With an exact managed definition and reachable guard, status reports `runtime-hooks: installed`,
`scope: Bash merge interception` and `activation: unverified`. Bundle status distinguishes
current, stale (warning), corrupt (conflict) and absent, with exits 0 current,
1 stale/conflict/recovery pending, 2 invalid/unreadable. This is structural inventory, not proof of activation.
Trust withheld, exact-hook review pending, hooks disabled, unsupported versions or
administrator suppression can leave interception unavailable; `merge-preflight.sh` stays
required. A47 records real Bash PreToolUse callbacks and exit-2 stderr refusal / silent exit-0
allow in the observed direct session. The maintainer called it CLI while metadata
says Codex Desktop/vscode; separate desktop behavior remains unverified.

Policy is owned by `policy/WORKFLOW.md`, mappings by `adapters/*/INSTRUCTIONS.md`
and skill bodies by `skills/`. Run `./generate-workflow-adapters.sh` after changing
policy/mappings. `./check-workflow-adapters.sh` recomputes exact bytes without
writes and is included in static `./check` and CI. It names missing/drifting
sources/outputs; it cannot detect contradictory adapter prose. Claude's workflow
link follows regeneration live; Codex's copied block stays stale until readoption.

### Practices per stage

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
