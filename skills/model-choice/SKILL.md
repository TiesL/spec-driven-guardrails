---
name: model-choice
description: >
  Capability/cost-aware model selection at every stage of a work item's
  pipeline (Discovery, Planning, Test authoring, Implementation, Review),
  not only review. Each floor is judged per task and stated as a floor score
  against the tracked score table; no skill fixes a model, tier or score, so
  the rule survives new model releases. Use this when deciding which model
  and effort to use for a stage, or when another skill needs to reference
  the model-choice principle instead of restating it.
context: fork
allowed-tools: Read, Grep, Glob
---

## The principle

For every artifact-producing stage of a work item, make an explicit
model-choice decision in three parts (#735, A95). Floor: judge what this
task's output has to survive, on that stage's own merits, never inherited
from whichever model handled a previous stage, and state that judgment as a
floor score: the lowest score in the tracked score table you judge enough
for this job. Evidence: a choice is eligible when its exact table entry
scores at least the floor score. Cost: among the eligible choices, take the
cheapest (for Review, after the provider order under "Per-stage floors");
cost stays a recorded judgment, because the repository holds no
price table (a smaller model and a lower effort are usually cheaper).

No fixed rubric. The floor is a per-task judgment call, the same as the
existing review-stage rule always was: a simple task gets a light model, a
demanding one doesn't. The floor score is a number you choose at dispatch
time against the current table.

Model and effort are an estimate for each job, trading quality against
token efficiency, not a value fixed per role (#699). Parallelism and effort
differentiation are situational in the current period, not a standing
requirement: use them where the job gains from them.

## Never fix a model, tier or score in a floor

No skill, rule, template or prompt fixes a floor as a model, a tier
("mid-tier", "flagship", a specific model id) or a score. A floor is stated
as what the stage's output has to survive; the score that expresses it is
chosen per job against the table. Tiers shift and scores are re-read as new
models ship; an instruction that names nothing that ages keeps working, and
the table, which does age, is maintained data.

The score table is `policy/MODEL-SCORES.md`: one row per model and effort,
with columns Provider, Model, Effort, Score, Read (the date the score was
last read from the source) and Index (the source's index version). The
evidence is the table's exact entry for the model and the effort, found
through the id mapping `policy/model-ids.tsv` (one line per runtime id:
`runtime-id TAB table-model`, matched byte for byte). A score is never read
from a model name, a neighbouring row or effort, or an external index, and
no effort label is interpolated or ranked against another. `lib/model-scores.sh`
is the one lookup; no other file parses the table or the mapping. A model
with no mapping line or no table entry clears nothing: refer the choice to
the maintainer.

**Resolved contradiction (#244), reversed by #392:** `CHANGES.md`'s
`quality-review-before-merge` entry required "a different model than the
one that wrote the code"; this skill's own floor said only "at least as
skilled," permitting the same model. #244 resolved it in favor of the
stricter rule (a genuinely different model whenever more than one capable
model is available, else a recorded `same-model-exception`). #392
reversed that: the floor is the Review stage's model being at least as
capable as Implementation's, the cheapest one that clears it. #392 dropped
the different-model requirement and retired `same-model-exception` (legacy:
ignored by every script). #699 (A96) supersedes #392's "a more capable
model, not a rule about model identity": the Review needs a strictly higher
table score and a different table model, compared in the table since #735.

## Per-stage floors

Mapped onto the role table from issue #196 / the multi-agent epic (#65):

| Stage | Role | Floor, stated qualitatively |
|---|---|---|
| Discovery / issue framing | Product | Can turn an ambiguous ask into a well-scoped issue: right acceptance criteria, right edge cases named, right things left out |
| Planning | Architect | Can produce a sound technical approach: right decomposition, right risks surfaced, right sequencing |
| Test/scenario authoring | QA | Can write a test that actually falsifies a wrong implementation — not a tautology, not one that passes by coincidence (see `tdd-seams`) |
| Implementation | Developer | Can satisfy the plan and the test correctly, idiomatically, without over- or under-building |
| Review | Reviewer | Review's table score strictly higher than Implementation's looked-up table score, on a different table model; why the choice clears it is recorded as `floor-basis` |

Each floor is assessed independently on that stage's own task — a trivial
fix might need little for Planning. Only Review's floor is anchored to a
predecessor: the chain isn't transitive end-to-end, and only the
Review→Implementation link is fixed relative to another stage.

Review's floor score is Implementation's looked-up score in the table: the
Review's own table score must be strictly higher than Implementation's
score, on a different table model (a different Model name in the table)
(#699). Both are looked up through the mapping, at the effort each marker
records as `launch-effort`. Equal scores do not clear. The same model at
another effort does not count, whatever its score: it has the same training
data and so the same blind spots, which is what a Review exists to get
past. Two runtime ids mapped to one table model are one model. Among the
choices that clear, take the cheapest of the provider chosen below.

When a lookup finds no entry (an unmapped id, a missing or duplicated row,
an invalid table), or no available model clears the comparison, refer the
choice to the maintainer; never fall back silently to the same model, a
lower model or a higher effort of the same model. A Review that proceeds on
the maintainer's decision names that decision in its `floor-basis`; the
gate's `floor not met` finding stays beside it, because the decision does
not change the pair.

For Review, provider comes before cost. Among the choices that clear, take
the cheapest of a provider other than Implementation's (the table's Provider
column), whatever the author's capability. Only when no other provider is
available that clears (its runtime is at its usage limit, it is not set up
for the project, the maintainer has reserved it for other work, or none of
its choices clears) take the cheapest clearing choice of Implementation's
provider, and say why in `floor-basis`. This is a preference, never a floor
or a referral: a same-provider Review that clears passes the gate, and the
referral grounds above stay the only ones.

**Diversity preferences.** Authors (Developer, QA) should run on a less
capable model than the Review will. Review prefers a provider other than
Implementation's (above). These are preferences, not floors: each stage's
own floor is unchanged, and cost decides among the clearing choices, for
Review within the provider the order above selects.

**Scope.** This comparison governs ordinary Review. The A54 D3 temporary
decision panel keeps `>=` on the same table (`role-contracts`, "Independent
brief and model floor"). The #646 merge-risk panel (F71) has its own floor;
F71's sentence that ordinary Review floors remain unchanged predates #699
and is left to the #646 rewrite.

## The first stage has no predecessor

Review is the only stage whose floor score comes from a predecessor's
score. Discovery/Product, like Planning, Test and Implementation, has its
floor from the task's own demands, using exactly its row in the table
above, stated as a floor score against the score table. There is no
different mechanism here, just no predecessor to lean on.

## Recording the choice — always, not only when non-obvious

Every stage records which model handled it, in the issue, PR, or findings
comment — **always**, not only when the choice deviates from what's
obvious. Record the choice on the line after the marker: the qualitative
floor, the floor score, the selected table entry (model and effort, or
`unrecorded` with the rule below applied), its score and the cost reason.
In the orchestrated pipeline the orchestrator's dispatch line in the
Pipeline log also carries `model=`, `effort=`, `score=` and `floor-score=`.

The record names the concrete model actually used. That's not in tension
with "never fix a model in a floor" above — a floor is an instruction
that has to keep working after new models ship; a record is a fact about
one past invocation, and doesn't need to age well.

**Machine-readable form (#241).** Produce the marker line with
`.claude/skills/pre-merge-review/model-record-emit.sh --role <Role> --model <id>
[--launch-effort <label>] [--floor-basis '<sentence>']`, run from the project
root (the project's installed skill; the guardrails repo installs its own
the same way), and paste its output unchanged as the first line of your
report; never type a marker by hand (#402: hand-typed lines with an
unquoted value or a quoted stage were unreadable). The command prints the
one valid line, after parsing it back, or nothing and a reason.
`--stage <Stage>` remains accepted for old prompts, alone or with `--role`;
a role/stage mismatch is refused. This section is the one place the format
is written down; the templates below are what the command prints. Prose
alone made this unenforceable in practice: only the Review stage ever
actually got a model recorded (`portfolio-mgt-agents`, #238). Every stage's
record is now also a marker, in whichever comment (issue, for Discovery;
PR, for the rest) that stage already writes:

```
<!-- model-record: stage=<Discovery|Planning|Test|Implementation|Review> model="<model>" -->
<!-- model-record: stage=<Discovery|Planning|Test|Implementation|Review> model="<model>" launch-effort="<label>" -->
```

Review's marker takes one more field, `floor-basis`: required on every
Review marker, one sentence of free text (#392):

```
<!-- model-record: stage=Review model="<model>" launch-effort="<label>" floor-basis="<one sentence>" -->
```

`floor-basis` is one sentence of free text on why this choice clears
Implementation's: name both runtime ids, their table rows and efforts (or
`unrecorded`), both scores, and whether the two are the same provider or the
other provider; a same-provider sentence also says why no other provider was
available, for example "claude-x high 50 against claude-y high 45, same
provider: the other provider is at its usage limit". A Review that proceeds on the maintainer's decision also names
that decision. A human weighs that sentence; the gate never reads it, only that
it is present. It may not contain a double quote, `<`, `>` or a control
character such as a newline; the emitter also refuses the extended controls
listed in A33a (see "Marker grammar" below). The Review report's one-line
self-declaration (below) repeats it in prose. `same-model-exception` is
legacy: no script reads it, and it does not stand in for `floor-basis`.

**The effort (A95, #735).** An effort counts only where the dispatch set it:
the launch command of a process child, or the dispatch tool's `effort`
argument. The dispatcher that set it supplies `--launch-effort <label>` in
the emit command it gives the role, and the marker records it as
`launch-effort`; a role never adds it from its own guess or from a session
default. `<label>` is one of the table's Effort labels (`max`, `xhigh`,
`high`, `medium`, `low`, `non-reasoning`); the emitter refuses anything
else. The model and the effort in a marker are both self-reported and
unverified: a role writes the id it believes it runs on, and no script can
confirm either. A legacy `effort` attribute in an older marker is read and
ignored, and never selects a table row.

**An unrecorded effort (D2-ii).** Without `launch-effort`, the author side
(Implementation in the Review pair) counts at its model's highest score in
the table, so it is never understated. The candidate side (the Review) has
no score at all: the pair is `effort-unrecorded`, and the remedy is to
dispatch the Review again with an explicit effort. No default effort exists,
in the mapping or anywhere else.

Record the full model id exactly as the platform reports it (for example
`claude-opus-5`, not `opus`). Ids are matched byte for byte against the
mapping: a short alias and its full id are the same model only when the
mapping lists both.

**Marker grammar.** A31/A31a in `ARCHITECTURE.md` owns the record grammar;
`lib/model-record.sh` owns its implementation (`rec_scan_bundle` and
`rec_field`). A record is one whole line starting in column 0, outside
quoted text; values contain no `"`, `<`, `>` or control character.
Two reader rules: only `ok` records supply presence; the timestamp-latest
candidate decides, even when it is a near-miss. Every live near-miss is named
once; a latest near-miss is unreadable and no earlier record replaces it.
Quoted records supply neither presence nor latest candidates. Re-post a
corrected line using the emitter. The gate, the collector and the
staleness script all read records through this reader.

`skills/pre-merge-review/model-record-gate.sh <pr-number>` (resolved per
`pre-merge-review`, "Command paths") checks that all
five stages have at least one marker, searched across both the PR's
comments and the comments of every issue it closes — a finding, same
non-blocking shape as every other `pre-merge-review` gate, for any stage
missing one. The latest ok Review record needs its own non-blank
`floor-basis`, even without Implementation. A latest near-miss skips its
dependent checks. Timestamp order uses created_at/submitted_at; description
edits are not tracked (the PR's created_at is used).

**What is checked and what is judged (A97).** The gate checks the Review
pair: it looks up the latest ok Implementation and Review records in the
score table and prints one non-blocking `model-record:` finding when the
Review's score is not strictly higher than Implementation's or both are the
same table model (`floor not met`), or a lookup gaps (`floor not
established`); a passing pair adds no finding. `compliance-evidence.sh`
gate 2 gives the same pair `evidenced`, `not-evidenced` or `indeterminate`.
Everything else is judged and recorded, not checked: every other stage's
floor score and cost choice, the truth of a self-reported model or effort,
the `floor-basis` sentence, whether the maintainer's decision was granted
for a Review that proceeds without clearing, the diversity preferences and
the A54 D3 panel floor.

**Self-declared in the artifact itself, too.** When a stage's own output
is a written artifact a later stage or a human reads directly (a report,
a findings comment, a review) — not only a code change — that artifact
opens with a one-line self-declaration of its own model, in
addition to the marker above. Found missing during epic #65's first
co-thinking-session pilot: the record existed only on the orchestrator's
side, not inside the artifact itself, which is the one place a later role
or Ties actually reads.

## One session or five: depends on `process-multi-agent-roles`

In a project whose `WORKFLOW-ADOPTION.md` answers `process-multi-agent-roles`
yes, each stage runs as its own dispatched role session; see the
`role-contracts` skill and its `ORCHESTRATOR.md`, which the `SessionStart`
hook prints into every session there. One session doing every stage is then
a role-played run: `model-record-gate.sh` flags it and the merge guard
refuses it, unless the human recorded an override. Each role session makes
and records the model choice for its own stage.

Where that row is no or unanswered, a single session moving through
Discovery, Planning, Test authoring, and Implementation in sequence is the
norm, and it still makes (and records) one model-choice decision per stage
it produces an artifact for.

## Who references this skill

`pre-merge-review`'s "Model choice" section is this skill's Review-stage
instance — that skill cross-references here instead of restating the
principle. Any future skill covering Discovery, Planning, or Test
authoring does the same, rather than each inventing its own version.
