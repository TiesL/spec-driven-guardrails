---
name: write-spec
description: >
  How work gets specified: keeping PRD.md and TEST-SCENARIOS.md up to
  date, splitting work into GitHub issues, and the Covers:-convention
  (token grammar, traceability) that links scenarios to functionality.
  Use this when drafting issues, PRD sections, or test scenarios.
---

## Specifying work (PRD, test scenarios, issues)

1. Every project keeps a `PRD.md` (as-built or design) and
   `TEST-SCENARIOS.md` (Given/When/Then) — see `templates/` in this repo
   for the format. When a new project is adopted, `adopt.sh` scaffolds
   both automatically if they don't exist yet.
2. Work is split from the PRD into GitHub issues: one `Epic` issue for the
   whole, `Work item` issues per part to be built (see
   `templates/ISSUE_TEMPLATE/`). Create the issue before development.
   Work on `wip/<issue-number>-<short-desc>`; reserve `feature/...` and
   `fix/...` for validated PR publication. See `WORKFLOW.md`, "Branch strategy".
3. Every work-item issue has its own Given/When/Then acceptance criteria
   and refers to the matching scenarios in `TEST-SCENARIOS.md` — so every
   issue is directly usable to test the built software against.
4. Implementation divergence requires owning-role reconciliation, never
   rewriting the oracle to fit code. Spec/scenario conflicts follow OR19
   and the stop/preservation rule in `role-contracts`.

Each current/existing/unchanged-behavior clause needs a falsifying command or
check, observable expected result and Product/QA run evidence or concrete evidence
lookup. Record the observed main SHA and the PR's main merge-base SHA separately
when different. Preservation assertions run on that merge base. Unverified claims
remain unresolved; revalidate relevant main changes before merge. A contradicted
historical claim is a spec finding, not an accepted oracle.

For the substantiation requirement when drafting or revising
`PRD.md`/`ARCHITECTURE.md` — see the `adoption-registry` skill.

Does this project have a `CONTEXT.md` (project jargon → meaning, separate
from the structural decisions in `ARCHITECTURE.md`)? Update it as soon as a
new term arises or an existing one changes meaning — don't try to make it
complete in one pass.

## Which criteria get a test

- **Behavior or structure:** what a script, hook or gate does, or a rule about the whole tree that holds across releases. Test it; in a mixed scenario, test only this part.
- **Text only:** everything else.
  - **Instruction:** text any agent acts on, an adopter's included. **Information:** any other text, and steps only a person applies.
  - **Effect:** what an agent would do differently if this sentence alone were lost or reversed. An extra question or a harder read is no effect.
  - **High effect:** an effect that Review would not see, on the scenario artifact, test provenance, the test oracle, or a review-only scenario's group and guard.
  - **Guard:** a script, hook or gate that refuses or reports the action before the merge, or an existing test of that sentence, its meaning or behavior. Copy parity alone is no guard. A whole-file freeze is a guard only for an effect that is not high.
  - In doubt about the effect, whether it is high, or whether a guard covers it, treat the sentence as important: count an effect, count it high, count it unguarded.
- **A**, information, an instruction without effect, or a test of another wording test: no test.
- **B**, an effect and a guard: no test; name the guard.
- **C**, an effect and no guard: prefer a script or gate that enforces it, and test that. Otherwise test the meaning, not the exact words, so that it fails on the reversed sentence: a row in the shared rule check (here S1298) or, with none, one test.

QA proposes the group. Where the sync check accepts a marker, the line after the scenario's heading is `**Review-only:** no test case (#<issue>)` for A, and `**Review-only:** no test case; guarded by <ID>[, <ID>]... (#<issue>)` for B, and for C with a shared-check row; elsewhere QA records the group and guard in its Test report. Each `<ID>` is a scenario with a test case; the sync check refuses one without. The Reviewer checks the group, that the guard covers the effect, and the text against the accepted words.

## Recording coverage with `Covers:`

Every test scenario carries a `**Covers:**` field under its heading, with
the functionality from `PRD.md` it describes. Comma-separated when there's
more than one. The token form is a fixed grammar: `^[A-Z]{1,2}[0-9]+[a-z]?$`
— for example `F1`, `S2`, or `S2b`. Two leading letters is also allowed
(`OP4`), and that trailing letter (`S2b`) is existing usage, not sloppiness.

Two rules you shouldn't work around. **The prefix isn't fixed**: `F`/`S` is
customary, but a project that numbers its scenarios `R`/`A`/`B`/`P` works
unchanged — the check verifies that a token resolves to an existing
heading, not which letter comes before it. And **only the field counts**:
an ID that appears in running text isn't a reference, otherwise any
sentence that happens to mention "S1" would produce coverage that isn't
really there.

`check-traceability.sh` checks this offline, invoked from the project's
`check`. It isn't retroactive: as long as no scenario carries the field, it
only warns. But note what that means — once the first field appears, the
requirement applies to **all** functionality in the PRD, even items
unrelated to that piece of work. If you fill in the field for the first
time in a project with an existing backlog, do so in a PR that also
addresses that backlog or deliberately records it as debt.

Under a `PRD.md` ID heading, Product may put `**Covered by:** pending (#<issue>)` as its first non-blank line while QA writes the covering scenarios. Strict checks reject it even after coverage exists. QA deletes the marker in the commit that adds the scenarios covering that heading.

The marker is accepted only when three things hold in the project:

- **Commit time only.** Only a run of `./check-traceability.sh --allow-pending .` accepts the marker. Promotion, CI and merge runs reject it, and a non-empty `CI` environment variable keeps it rejected even with the flag (an empty `CI` counts as unset).
- **A current `check-traceability.sh`.** `adopt.sh` never overwrites an existing copy, so a project adopted before the marker existed runs a copy that has no `--allow-pending`. Refresh it from the spec-driven-guardrails checkout, where `<guardrails>` stands for that checkout; the header of `check-traceability.sh` repeats these steps:
  - `diff -u <guardrails>/templates/check-traceability.sh check-traceability.sh` shows your local edits;
  - `cp <guardrails>/templates/check-traceability.sh check-traceability.sh && chmod +x check-traceability.sh` replaces the copy, so the copy discards your local edits;
  - run `./check-traceability.sh .` from the project root, and `./check` as well if your project has one; fix what they name, and commit. A project that was green can be red after the refresh, because the current script reads stricter.
- **A `check-commit` that reaches the flag.** `adopt.sh` does not create `check-commit` and there is no template, so there is nothing to refresh: you create or edit it in your own project. Your `check-commit` must be executable, and it must run your `check` with `--allow-pending`, so that the flag reaches `./check-traceability.sh`. Use this repository's `check-commit` as the reference. In its `check`, one branch at the top of `check` takes `--allow-pending` directly after `--no-tests`, and the call that runs `./check-traceability.sh` forwards it as the first argument. Your `check` must do the same. A `check-commit` that only runs `check` stays strict. A project without `check-commit` never passes the marker at commit time: it stays only a note until QA covers the heading.

**Link 2, recorded at Test (only when this project's `WORKFLOW-ADOPTION.md` answers `traceability-link-2` yes).**
Link 2 is an issue's `**Covers:**` line naming each scenario that work item
specifies. QA writes the issue's whole `**Covers:**` line in its Test report
(one column-0 line: the issue's current tokens plus every scenario ID QA
assigned or changed), and the orchestrator applies it unchanged with
`covers-apply.sh`, after QA's report and before Implementation (the QA entry
in `role-contracts`). Range-like or prose pieces get a warning from
`scenario-gate.sh` and never count as coverage; the grammar above is
unchanged. A PR that adds a scenario no issue names is a blocking finding at
review and at the merge guard (`pre-merge-review`).
