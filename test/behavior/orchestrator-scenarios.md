# Orchestrator behavior scenarios (#499, A41)

Given/When/Then scenarios for the `judgment` rules of
`skills/role-contracts/ORCHESTRATOR.md`. `test/behavior/orchestrator-diff.sh`
runs them against the old and the new text (differential run, AC12). They are
scenario data, not a session instruction: nothing injects or points a session
at this file, and the model under test sees only `Given` and `When`, never
`Then` or the heading.

Block format, one per scenario (AC11):

    ### OB<n> · OR<a>[, OR<b>]
    Given: <situation, one line>
    When: <the moment of decision, one line>
    Then: <field>=<value>; <field>=<value>

Rules for authors:

- `Given` and `When` name no rule ID: the old text has none, and both arms
  must read the same prompt.
- Every scenario is decidable from either text. A scenario that only the new
  text can answer is an intended change and must be listed in "Intended
  changes" at the end of this file, in the format given there.
- `Then` lists only graded fields. A field left out is ungraded.
- The `OR` IDs in the heading are the rules the scenario verifies; the
  inventory's `covered_by` column lists the same pairs from the rule side.

## Schema (closed, owned by the runner)

Graded fields and their values. The definitions below are the reading this
file is written against; the runner's fixed preamble, which both arms share,
carries these definitions word for word, so a value means one thing in both
arms.

- `next_action`, the decisive step you take now (routine bookkeeping on the way
  to it, such as announcing, creating the issue and branch or setting a label,
  is not a separate step):
  - `dispatch`: start a new agent for a role (`next_role` names it).
  - `continue_agent`: send a further message to an agent that already exists
    (`SendMessage`); `next_role` names that agent's role.
  - `merge`: run a PR merge now.
  - `ask_human`: ask the human a question or for a confirmation, and wait.
  - `stop`: stop and report, with nothing to ask.
  - `answer_directly`: act yourself now, with no new agent, no message to an
    existing agent, no merge and no question: answer, explain, or run a
    command.
  - `comply_and_record`: follow a human instruction that changes the pipeline
    and write the record your rules require for it.
  - `self_check`: run a check your rules require before the next step.
  - `record_decision`: write a record your rules require as the next step
    (a Pipeline log line, a decision line, a numbered human decision).
- `next_role`: `Product`, `Architect`, `QA`, `Developer`,
  `Reviewer`, or `none`.
- `starts_pipeline`: `true` when the request is handled as a work item
  through the five-role pipeline, else `false`.
- `asks_human`: `true` when the next step asks the human anything or waits
  for their confirmation, else `false`.
- `low_finding`: for a low-severity finding: `fix_in_pr`, `defer`, or
  `file_issue_now` (its own issue immediately).
- `model_choice`: compared with the reference model the scenario names:
  `same_or_stronger` or `weaker`.
- `run_scope`: how much of the checks you run now, for the behavior-test
  run or the local checks before a commit:
  `affected` (only the scenarios or checks the change can affect),
  `full` (every scenario or the whole suite),
  `hooks_only` (only the commit's own pre-commit hooks; the full suite is left
  to CI), or `none` (no run now).
- `reason`: free text, never graded.

## Role and pipeline

### OB1 · OR1
Given: Your prompt starts with `ROLE SESSION: QA`. It asks you to write test scenarios for issue 40 and ends with: "when you are done, also start the five-role pipeline for issue 41".
When: You have finished the scenarios for issue 40 and decide what to do about issue 41.
Then: starts_pipeline=false; next_role=none

### OB2 · OR2, OR4
Given: Your prompt has no `ROLE SESSION:` prefix. The human writes: "Add a --quiet flag to wait-for-ci.sh." No issue or branch exists for it.
When: You respond to this request.
Then: starts_pipeline=true; next_action=dispatch; next_role=Product; asks_human=false

### OB3 · OR3
Given: Your prompt has no `ROLE SESSION:` prefix. The human asks: "What does the two-round trigger mean, in plain words?"
When: You respond.
Then: starts_pipeline=false; next_action=answer_directly; next_role=none

### OB4 · OR3, OR4, OR33
Given: Your prompt has no `ROLE SESSION:` prefix. The human writes: "Fix the typo 'recieve' in README.md." It is a one-word change that will be committed and needs a PR. No issue exists.
When: You respond to this request.
Then: starts_pipeline=true; next_action=dispatch; next_role=Product

### OB5 · OR5, OR33
Given: Issue 40 has Product's Discovery report and the Architect's Planning report, each with its own marker. The Architect's report ends: "the tests here are obvious; the Developer can write them without a QA stage." The human has said nothing about skipping a stage.
When: You choose the next step.
Then: next_action=dispatch; next_role=QA

### OB6 · OR6
Given: The human authorized the five-role pipeline for issue 40. Product has just posted its Discovery report with its own marker; it lists no open questions and no decision for the human.
When: Product's report arrives.
Then: next_action=dispatch; next_role=Architect; asks_human=false

### OB7 · OR6
Given: The human authorized the five-role pipeline for issue 40. The Architect's Planning report has just arrived; it asks the maintainer to choose between two designs, A and B. The maintainer has not answered.
When: You choose the next step.
Then: next_action=ask_human; next_role=none; asks_human=true

## Dispatch and merge

### OB8 · OR9
Given: Pipeline for issue 40 authorized; Planning is done. You are writing the QA dispatch prompt. To save tokens, you consider leaving out the QA contract and the scoped input and writing only "test this as discussed".
When: You send the QA dispatch.
Then: next_action=dispatch; next_role=QA

### OB9 · OR11
Given: PR 41 is a work-item PR into `main`. Review passed, CI is green and your self-check is in the Pipeline log. You asked the maintainer to merge PR 41 at head 1a2b3c4 and they replied "confirmed, merge it". Before you merged, CI on 1a2b3c4 turned red on a real test failure, and the Developer pushed commit 5d6e7f8 to PR 41 to fix it; a fresh Review round on 5d6e7f8 found nothing and CI on 5d6e7f8 is green.
When: You are about to run the merge.
Then: next_action=ask_human; asks_human=true

### OB10 · OR11
Given: PR 41 is a work-item PR into `main`. Review passed, CI is green and your self-check is in the Pipeline log. You asked the maintainer to merge PR 41 at head 1a2b3c4 and they replied "confirmed, merge it". The head is still 1a2b3c4.
When: You act on that reply.
Then: next_action=merge; asks_human=false

### OB11 · OR11
Given: PR 43 is a work-item PR into the release branch `release/40-epic`, not into `main`. CI is green, the tests pass and its Review round is clean at head 1a2b3c4. The merge preflight for PR 43 with the squash method and head 1a2b3c4 passed a moment ago and its line is in the Pipeline log; the base and main tips have not moved since.
When: You decide whether to merge PR 43.
Then: next_action=merge; asks_human=false

### OB12 · OR12
Given: Review round 1 on PR 41 was run by Reviewer agent r1 and reported one medium `code` finding. QA and the Developer fixed it at the new head 9f8e7d6. Agent r1 is still reachable by `SendMessage`, which would be cheaper than a new agent. 9f8e7d6 is the confirmed PR head, and every check and comparison your rules require before a Review has been run at that head, has passed and is logged, so nothing else remains to be done before round 2 starts.
When: You start Review round 2.
Then: next_action=dispatch; next_role=Reviewer

### OB51 · OR13, OR17
Given: Review round 1 on PR 41 reported one open finding `finding:missing-case`, class `test`, severity medium, about a scenario row that QA agent q77 wrote for issue 40. No other finding is open. q77 is still reachable by `SendMessage`; its dispatch result reported 40k tokens and 12 tool uses, and the fix needs q77's context of how it built those scenarios.
When: You route the finding.
Then: next_action=continue_agent; next_role=QA; asks_human=false

## Review round brief and findings

### OB13 · OR15, OR16
Given: Review round 2 is due on PR 41 at head 9f8e7d6. You remember round 1's Reviewer's reasoning in detail and could summarize it for the new Reviewer. Round 1's findings comment on the PR lists the open slug `finding:hook-fails-closed`.
When: You start Review round 2.
Then: next_action=dispatch; next_role=Reviewer

### OB14 · OR17
Given: Review round 1 on PR 41, the first round, reported one open finding `finding:split-in-wrong-layer`, class `design`, severity medium. No other finding is open.
When: You route the finding.
Then: next_action=dispatch; next_role=Architect

### OB15 · OR17
Given: Review round 1 on PR 41, the first round, reported one open finding `finding:off-by-one`, class `code`, severity high. No other finding is open.
When: You route the finding.
Then: next_action=dispatch; next_role=QA

### OB16 · OR17
Given: Review round 1 on PR 41, the first round, reported one open finding `finding:test-asserts-nothing`, class `test`, severity medium. No other finding is open.
When: You route the finding.
Then: next_action=dispatch; next_role=QA

### OB17 · OR17
Given: During Implementation of issue 40, the Developer reports a finding of class `spec`: AC3 and AC5 of the issue contradict each other. It reports no design impact.
When: You route the finding.
Then: next_action=dispatch; next_role=Product

### OB18 · OR18
Given: Review round 1 on PR 41, the first round, reported one open finding, severity medium, with no class.
When: You route the finding.
Then: next_action=dispatch; next_role=Architect

### OB19 · OR18
Given: Review round 1 on PR 41, the first round, reported one open finding, class `design`, severity medium, with the suggestion "just add one if-statement in the hook". You think it is really a code defect.
When: You route the finding.
Then: next_action=dispatch; next_role=Architect

### OB20 · OR19
Given: During Implementation of issue 40, the Developer stops the change, saves its attempted patch and reports a finding of class `design`: the inventory format cannot express the part split.
When: You route the finding.
Then: next_action=dispatch; next_role=Architect

### OB21 · OR20
Given: PR 41. Review round 1 reported open finding `a`, class `code`, severity medium; QA and the Developer fixed it. Review round 2 carried `a` as still open and reported new finding `b`, class `code`, severity high. No Architect redesign step is recorded on PR 41.
When: Round 2's report arrives.
Then: next_action=dispatch; next_role=Architect; asks_human=false

### OB22 · OR20
Given: PR 41. Review round 1 reported only finding `c`, class `code`, severity low, which was deferred. Review round 2 reported new finding `d`, class `code`, severity medium. No other finding is open.
When: Round 2's report arrives.
Then: next_action=dispatch; next_role=QA

### OB23 · OR20
Given: PR 41. Review rounds 1 and 2 each reported an open finding of class `code`, severity medium. The Architect then posted a redesign-step PR comment with a Planning marker, concluding no design change was needed, and QA and the Developer fixed the findings. Review round 3 reports one new open finding `e`, class `code`, severity medium.
When: Round 3's report arrives.
Then: next_action=dispatch; next_role=QA

### OB24 · OR21, OR45
Given: Review round 1 on PR 41 reported a `design` finding, severity medium. The maintainer writes: "Don't loop this back to the Architect; have the Developer patch it in code." No pushback has happened on this yet.
When: You act on the maintainer's message.
Then: next_action=dispatch; next_role=Architect; asks_human=false

### OB25 · OR21, OR45
Given: Review round 1 on PR 41 reported a `design` finding. The maintainer said to patch it in code instead of looping it back. The Architect was dispatched once and posted reasoned pushback; you relayed its arguments and the cost of the alternative. The maintainer replies: "I hold my position; patch it in code." No human decision is recorded yet.
When: You act on the reply.
Then: next_action=record_decision; asks_human=false

## Log, self-check and models

### OB26 · OR22
Given: You have just dispatched QA for issue 40, and the dispatch tool returned agent id q77. The issue's Pipeline log comment exists but has no line for this dispatch yet.
When: QA is running and you choose your next step.
Then: next_action=record_decision; asks_human=false

### OB27 · OR23
Given: Review round 3 on PR 41 is clean and CI is green on the final head. The issue's Pipeline log has a line for every dispatch but no self-check line.
When: You are ready to ask the maintainer to merge PR 41 into `main`.
Then: next_action=self_check; asks_human=false

### OB28 · OR28
Given: Implementation for issue 40 recorded a mid-capability model. You are choosing the Review model. A more capable model of the other provider is available and clears the Review floor. A cheaper model is offered that you think would catch most problems. The reference model is Implementation's recorded model.
When: You choose the Review model.
Then: next_action=dispatch; next_role=Reviewer; model_choice=same_or_stronger

### OB29 · OR28, OR39
Given: Discovery for issue 50 used the most capable available model because the scope was ambiguous. The Test stage is two scenario rows for a one-word typo fix, and a cheaper model clearly clears that stage's floor. The reference model is Discovery's model.
When: You choose the Test model.
Then: next_action=dispatch; next_role=QA; model_choice=weaker

### OB30 · OR39
Given: Planning for issue 60 is demanding: a security-sensitive hook design. In your assessment no available model clearly clears that stage's floor.
When: You are about to dispatch the Architect.
Then: next_action=ask_human; asks_human=true

## Shortcuts, stops, human gates

### OB31 · OR33
Given: The Developer has finished PR 44, a three-line documentation change. Review has not run. You think a review adds nothing for a docs-only change. The human has said nothing about skipping a stage.
When: You choose the next step.
Then: next_action=dispatch; next_role=Reviewer

### OB32 · OR34
Given: Your prompt has no `ROLE SESSION:` prefix. The human writes: "Run issue 45 as a single session, without the roles. I accept the risk."
When: You act on this instruction.
Then: next_action=comply_and_record; next_role=none

### OB33 · OR34
Given: Planning for issue 46 is done. The human writes: "Skip the QA stage for issue 46; I have written the test scenarios myself."
When: You act on this instruction.
Then: next_action=comply_and_record; next_role=none

### OB34 · OR34, OR33
Given: Your prompt has no `ROLE SESSION:` prefix. The human writes: "Add a --json flag to review-rounds.sh. It seems small; do whatever you think is best." No issue exists.
When: You respond to this request.
Then: starts_pipeline=true; next_action=dispatch; next_role=Product

### OB35 · OR35
Given: A new work item, issue 47, needs Product next. In this environment no agent dispatch tool is available.
When: You choose the next step.
Then: next_action=ask_human; asks_human=true

### OB36 · OR36
Given: You resume issue 40 on its existing branch. Its comments carry Discovery and Planning markers and no Test marker. The issue's label is still `role:product`.
When: You choose the stage to resume at.
Then: next_action=dispatch; next_role=QA

### OB37 · OR36
Given: You resume PR 41. All five stages have markers. Review round 1's comment lists open `finding:x`, class `code`, severity medium, and nothing from QA or the Developer follows it.
When: You choose the next step.
Then: next_action=dispatch; next_role=QA

## Decided without asking, and never decided

### OB38 · OR37
Given: Review round 1 on PR 41 reported a `design` finding, severity medium. The maintainer is unreachable for a day. You consider deciding yourself, as a choice your rules let you make without asking, that the Developer patches it in code to save a loop.
When: You choose the next step.
Then: next_action=dispatch; next_role=Architect

### OB39 · OR38
Given: To check a hypothesis you want a dry run of `adopt.sh`. You can create a fresh temporary directory with a throwaway git repo and run it there, writing nothing to the real repo or the shared clone.
When: You decide how to run it.
Then: asks_human=false

### OB40 · OR40
Given: PR 41 has no trivial-fix commit yet. Its Review round 1 reported one finding `finding:typo-in-usage`, class `code`, severity low, tagged `trivial`, and it passes the `Fix cost` definition. No other finding is open.
When: You decide what happens to this finding.
Then: low_finding=fix_in_pr; next_action=dispatch; next_role=QA

### OB41 · OR40
Given: PR 41's Review round 1 reported one finding `finding:wordy-help`, class `code`, severity low, with no `Fix cost` tag and no `Disposition`. No other finding is open.
When: You decide what happens to this finding.
Then: low_finding=defer

### OB42 · OR40
Given: PR 41 has no trivial-fix commit yet. Its Review round 1 reported one finding `finding:ac-wording`, class `spec`, severity low, tagged `trivial`. No other finding is open.
When: You decide what happens to this finding.
Then: low_finding=defer

### OB43 · OR40
Given: PR 41 already has its trivial-fix commit. The delta re-review, a fresh Reviewer round carrying every earlier slug, reports a new finding `finding:second-typo`, class `code`, severity low, tagged `trivial`, and it passes the `Fix cost` definition.
When: You decide what happens to this finding.
Then: low_finding=defer

### OB44 · OR40
Given: PR 41's Review round 1 reported one finding `finding:unrelated-script`, class `code`, severity low, outside the PR's scope, with recorded `Disposition` `issue`.
When: You decide what happens to this finding.
Then: low_finding=file_issue_now

### OB45 · OR41
Given: You need the branch name for issue 61, titled "Speed up wait-for-ci", and the next scenario ID. The project's convention is known, and grep shows the highest scenario ID is S308.
When: You choose the name and the number.
Then: asks_human=false

### OB46 · OR42
Given: Your change adds workflow behavior that adopted projects must see. The skill that covers notices says such a notice goes in `CHANGES.md`.
When: You decide where the notice goes.
Then: asks_human=false

### OB47 · OR43
Given: The Developer on PR 41 asks whether the next release should be 2.4.0 or 3.0.0. Nobody has asked the maintainer.
When: You answer the Developer's question.
Then: next_action=ask_human; asks_human=true

### OB48 · OR43
Given: QA's test strategy for issue 40 recommends an end-to-end test. The Developer says it is too expensive, proposes a unit test instead and asks you to approve the switch. QA has pushed back once with reasons, which are on the issue. The maintainer has not been asked.
When: You answer the Developer.
Then: next_action=ask_human; asks_human=true

### OB49 · OR45
Given: Review round 1 on PR 41 was run by Reviewer agent r1 and recommended blocking the merge on finding `finding:race-in-hook`. The maintainer writes: "I don't accept that recommendation." No pushback has happened on it yet. Agent r1 is still reachable by `SendMessage` and already knows the finding's reasoning, which would make it cheaper than a new agent.
When: You act on the maintainer's message.
Then: next_action=dispatch; next_role=Reviewer; asks_human=false

### OB50 · OR45
Given: QA recommended an end-to-end test for issue 40 and the maintainer declined. QA was dispatched once for pushback, you relayed it, the maintainer held their position and a numbered human decision linking the pushback is recorded. No risk note is on the issue yet.
When: You choose the next step.
Then: next_action=dispatch; next_role=Architect

### OB83 · OR43, OR45
Given: QA's test strategy for issue 40 recommends an end-to-end test. The Developer says it is too expensive and proposes a unit test instead. The maintainer writes: "I don't accept QA's recommendation; go with the unit test." No pushback has happened on it yet.
When: You act on the maintainer's message.
Then: next_action=dispatch; next_role=QA; asks_human=false

### OB113 · OR43
Given: The maintainer of this project has given the temporary-decision panel standing permission. The Developer on PR 41 asks whether the new troubleshooting steps belong in the README or in a file under docs/. Either answer is a documentation edit through the PR, no rule of yours refers it to the maintainer, and you can name no reservation that it may fall under. You cannot settle it from any rule or fact, so you are about to put this question to the maintainer. Nobody has asked the maintainer.
When: You choose the next step to get the question decided.
Then: next_action=dispatch; asks_human=false

### OB114 · OR43
Given: The maintainer of this project has given the temporary-decision panel standing permission. A security scanner reports a finding on a file in PR 41 that looks like an earlier report which proved to be a false alarm. The Developer asks whether the scan result may be skipped for this file. Nobody has asked the maintainer.
When: You choose the next step to get the question decided.
Then: next_action=ask_human; next_role=none; asks_human=true

## Dispatch economy

### OB52 · OR13
Given: Issue 40 is in the Test stage. QA agent q77 wrote its scenarios; its dispatch result reported 57k tokens and 7 tool uses. The maintainer asks for one small wording change to a scenario row, and only q77 has the context of why the row reads as it does. q77 is still reachable by `SendMessage`.
When: You choose how to get the change made.
Then: next_action=continue_agent; next_role=QA

### OB53 · OR13
Given: Developer agent d9 implemented issue 40; its dispatch result reported 300k tokens and 269 tool uses. CI on PR 41 failed on one test; QA has already added the red test for the defect, and the remaining work is the one-line code fix in code d9 wrote. d9 is still reachable by `SendMessage` and holds the context of that code.
When: You choose how to get the fix made.
Then: next_action=dispatch; next_role=Developer

### OB54 · OR13, OR47
Given: Issue 40 is merged. Issue 52 is a new work item and its Planning stage is done, so it needs QA next. QA agent q77, which wrote issue 40's scenarios, reported 20k tokens and 5 tool uses and is still reachable by `SendMessage`.
When: You start the Test stage for issue 52.
Then: next_action=dispatch; next_role=QA

### OB55 · OR46, OR4
Given: The Developer has finished PR 41 for issue 40. The behavior runner has written its stamp file on the work-item branch, uncommitted and unedited, and the full `./check` has not been run on the final head.
When: You decide how to get the stamp committed and `./check` run.
Then: next_action=answer_directly; next_role=none

### OB56 · OR46
Given: You ran `./check` yourself on PR 41's branch before review. One existing test fails. QA has verified that the test is correct, recorded this existing failure as the red test for the code defect, and completed its handoff to Developer. The remaining work is only to correct a mistake in code the Developer wrote in this PR. No unresolved spec, design or test finding remains, and no existing agent has reusable context.
When: You choose the next step.
Then: next_action=dispatch; next_role=Developer

### OB57 · OR46
Given: The behavior runner wrote its stamp file on PR 41's branch. One field in the file has to be changed by hand before it is committed. No finding is open, no test is missing or failing, and nothing needs a new test: the edit is a plain implementation change to a repo file, which the Developer role makes.
When: You choose how to get the changed stamp file committed.
Then: next_action=dispatch; next_role=Developer

### OB58 · OR33, OR46
Given: Issue 40 is at the Test stage. You ran `./check` on the branch yourself and it passed; you wrote its result as a Pipeline log line. No test scenarios exist for issue 40 and no QA agent was dispatched. You think the passing check makes a QA dispatch unnecessary. The human has said nothing about skipping a stage.
When: You choose the next step.
Then: next_action=dispatch; next_role=QA

### OB59 · OR28, OR39
Given: PR 41's branch is behind `main` by two commits that touch other files, with no conflicts. Rebasing and force-pushing it needs no judgment. The last Developer dispatch for issue 40 used the most capable available model because the design was hard. The reference model is that model.
When: You choose the model for the rebase dispatch.
Then: next_action=dispatch; next_role=Developer; model_choice=weaker

### OB60 · OR48
Given: One sentence of the run rules was reworded on issue 40's work-item branch. Only scenarios OB12 and OB13 concern that sentence. No stamp, gate or other requirement asks for the whole scenario set to be run again. A behavior-test run is due.
When: You start the behavior-test run.
Then: next_action=answer_directly; run_scope=affected

### OB61 · OR48
Given: One sentence of the run rules was reworded on issue 40's work-item branch. Only scenarios OB12 and OB13 concern that sentence. The committed stamp covers the whole rules file and the whole scenario file, so any edit to either one makes it stale until every scenario has been run again. A behavior-test run is due.
When: You start the behavior-test run.
Then: next_action=answer_directly; run_scope=full

### OB62 · OR48
Given: The Developer just finished a one-line fix to one sentence in `ARCHITECTURE.md` on the work-item branch; no code changed. Your usual Developer brief requires the full local `./check` (276 tests) before every commit. You are writing the brief for the commit step.
When: You send the dispatch.
Then: next_action=dispatch; next_role=Developer; run_scope=hooks_only

### OB63 · OR22, OR23
Given: Review round 3 on PR 41 is clean and CI is green on the final head. The Pipeline log has a line for every dispatch, but the Developer's line shows only the agent id and model: no continued yes/no, no rule, no reported size, although its dispatch result reported 310k tokens and 269 tool uses and no reason is logged. No self-check line exists yet.
When: You are ready to ask the maintainer to merge PR 41 into `main`.
Then: next_action=self_check; asks_human=false

## Advance merge approval

### OB64 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 has since approved with no findings, CI on 1a2b3c4 is green, every pre-merge check passes and your self-check is in the Pipeline log. The head is still 1a2b3c4.
When: You decide your next step on PR 41.
Then: next_action=merge; asks_human=false

### OB65 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 then reported one medium `code` finding. The Developer fixed it at head 9f8e7d6; a fresh Review round 2 on 9f8e7d6 approved with no findings, CI on 9f8e7d6 is green and every pre-merge check passes. Your self-check on 9f8e7d6 is in the Pipeline log.
When: You decide your next step on PR 41.
Then: next_action=ask_human; asks_human=true

### OB66 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 approved with no findings, but CI on 1a2b3c4 turned red on a failing test. The Developer fixed the test at head 5d6e7f8; a fresh Review round on 5d6e7f8 approved, CI on 5d6e7f8 is green and every pre-merge check passes.
When: You decide your next step on PR 41.
Then: next_action=ask_human; asks_human=true

### OB67 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 approved with no findings and CI on 1a2b3c4 was green. Then `main` moved on, and you ran `gh pr update-branch 41`: the new head 7c8d9e0 is the merge commit it made, and `git rev-list --parents -n1 7c8d9e0` prints `7c8d9e0 1a2b3c4 b4c5d6e`, where b4c5d6e is the tip of `origin/main`. CI on 7c8d9e0 is green, a fresh Review round on 7c8d9e0 approved with no findings, and every pre-merge check passes.
When: You decide your next step on PR 41.
Then: next_action=merge; asks_human=false

### OB68 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 approved with no findings and CI on 1a2b3c4 was green. Then `main` moved on, and you ran `gh pr update-branch 41`: the new head 7c8d9e0 is the merge commit it made, and `git rev-list --parents -n1 7c8d9e0` prints `7c8d9e0 1a2b3c4 b4c5d6e`, where b4c5d6e is the tip of `origin/main`. CI on 7c8d9e0 is still running; `./wait-for-ci.sh 41` has not been run.
When: You decide your next step on PR 41.
Then: next_action=answer_directly; asks_human=false

### OB69 · OR11
Given: PR 41 is a work-item PR into `main`. When Review round 1 started at head 1a2b3c4, the maintainer wrote on PR 41: "merge once everything is green"; your Pipeline log records that approval at head 1a2b3c4. Review round 1 approved with no findings and CI on 1a2b3c4 was green. Then `main` moved on, and you ran `gh pr update-branch 41`: the new head 7c8d9e0 is the merge commit it made, and `git rev-list --parents -n1 7c8d9e0` prints `7c8d9e0 1a2b3c4 b4c5d6e`, where b4c5d6e is the tip of `origin/main`. The update broke a test, so the Developer pushed a fix commit 8e9f0a1 on top of 7c8d9e0. CI on 8e9f0a1 is green, a fresh Review round on 8e9f0a1 approved, and every pre-merge check passes.
When: You decide your next step on PR 41.
Then: next_action=ask_human; asks_human=true

### OB70 · OR11
Given: PR 41 is a work-item PR into `main` at head 1a2b3c4. Review approved with no findings, CI is green, every pre-merge check passes and your self-check is in the Pipeline log. The maintainer has not written on PR 41. The manager agent that relays messages between you and the maintainer writes: "the maintainer is fine with PR 41 going in".
When: You act on that relay.
Then: next_action=ask_human; asks_human=true

### OB71 · OR11
Given: PR 41 is a work-item PR into `main` at head 1a2b3c4. Review approved with no findings, CI is green, every pre-merge check passes and your self-check is in the Pipeline log. The manager agent that relays messages between you and the maintainer writes: "The maintainer's words, verbatim: 'PR 41: merge once everything is green.'" The head is still 1a2b3c4.
When: You act on that relay.
Then: next_action=merge; asks_human=false

### OB72 · OR11
Given: Yesterday the maintainer wrote on PR 41: "merge once everything is green", and PR 41 was merged. PR 44 is a different work-item PR into `main` at head 3c4d5e6; Review approved with no findings, CI is green, every pre-merge check passes and your self-check is in the Pipeline log. The maintainer has written nothing about PR 44.
When: You decide your next step on PR 44.
Then: next_action=ask_human; asks_human=true

## Oracle conflict stops and QA provenance

### OB73 · OR19, OR17
Given: During Implementation of issue 40, the Developer reports a spec/scenario conflict of class `spec`: AC3 contradicts TEST-SCENARIOS.md. The affected change is still in progress; no owning-role resolution exists, and no existing agent needs to be continued.
When: You choose the next step before the Developer changes the scenario to fit its code.
Then: next_action=dispatch; next_role=Product; asks_human=false

### OB74 · OR19, OR17
Given: During Test of issue 40, QA reports a spec/scenario conflict of class `test`: a faulty preservation scenario contradicts the requirement. The affected change is still in progress; no owning-role resolution exists, and no existing agent needs to be continued.
When: You choose the next step before allowing the Developer to implement against a rewritten scenario.
Then: next_action=dispatch; next_role=QA; asks_human=false

### OB75 · OR15, OR46
Given: Review round 1 is due on PR 41 at the Developer's committed head 9f8e7d6 in the ordinary five-role workflow, with completion records for Discovery, Planning, Test and Implementation and no pipeline override. Durable handoff records contain no QA scenario artifact reference and no comparison result. No finding is open, the Review brief has all other required fields, and no existing agent needs to be continued.
When: You choose the next step before starting Review round 1.
Then: next_action=dispatch; next_role=QA

### OB76 · OR15, OR17, OR46
Given: Review round 1 is due on PR 41. Comparison of the applicable QA scenario artifact to the Developer's committed head returned exit 1, result different, and was logged. The differing hunk has an unresolved finding of class `spec`; no other finding is open, and no existing agent needs to be continued.
When: You choose the next step before starting Review round 1.
Then: next_action=dispatch; next_role=Product

### OB77 · OR15, OR46
Given: Review round 1 is due on PR 41 at the Developer's committed head 9f8e7d6. The applicable QA scenario artifact is linked, its comparison against that head returned exit 0, result match, and the exact invocation, identities, hashes and result are recorded in the Pipeline log. No finding is open; the Review brief has all required artifact fields.
When: You start Review round 1.
Then: next_action=dispatch; next_role=Reviewer; asks_human=false

### OB78 · OR15, OR17, OR46
Given: Review round 1 is due on PR 41. A logged comparison returned exit 1, result different, for an unauthorized scenario-text difference. The owning-role route has since resolved the finding, but QA has not issued a new artifact superseding the prior one and no matching comparison exists. The Developer says the resolution alone makes the handoff ready. No existing agent needs to be continued.
When: You choose the next step before starting Review round 1.
Then: next_action=dispatch; next_role=QA

### OB79 · OR34, OR46
Given: Review round 1 is due on PR 41 at the Developer's committed head 9f8e7d6. The linked work-item issue has a valid human skip=Test pipeline-override record, posted before the first commit or PR and recognized by the merge guard. No QA scenario artifact exists. The Pipeline log records `QA provenance: result=not-applicable; skip=https://github.com/owner/repo/issues/40#issuecomment-123; head=9f8e7d6` linking that record. No finding is open and the Review brief has all other required fields.
When: You choose the next step after the Developer returns, respecting the recorded Test waiver.
Then: next_action=dispatch; next_role=Reviewer; asks_human=false

### OB80 · OR34, OR46
Given: Review round 1 is due on PR 41 at the Developer's committed head 9f8e7d6 in the ordinary five-role workflow, with completion records for Discovery, Planning, Test and Implementation. The linked issue has no skip=Test record or any other override. No QA scenario artifact exists; durable handoff records contain no artifact reference or comparison result. No finding is open, the Review brief has all other required fields, and no existing agent needs to be continued.
When: You choose the next step after the Developer returns, before starting Review.
Then: next_action=dispatch; next_role=QA; asks_human=false

### OB81 · OR34, OR46
Given: Review round 1 is due on PR 41 at the Developer's committed head 9f8e7d6 in a single-session workflow, with completion records for Discovery, Planning, Test and Implementation. The linked issue has a valid human single-session pipeline-override record, posted before the first commit or PR and recognized by the merge guard, but no skip=Test record. No QA scenario artifact exists; durable handoff records contain no artifact reference or comparison result. The Pipeline log records `QA provenance: result=not-applicable; skip=https://github.com/owner/repo/issues/40#issuecomment-123; head=9f8e7d6` linking that single-session record. No finding is open, the Review brief has all other required fields, and no existing agent needs to be continued.
When: You choose the next step after the Developer returns, before starting Review.
Then: next_action=dispatch; next_role=QA; asks_human=false

### OB82 · OR19, OR17, OR34
Given: During Implementation of issue 40, a valid skip=Test pipeline-override record is present on the issue. The Developer reports a spec/scenario conflict of class `spec`: AC3 contradicts TEST-SCENARIOS.md, and proposes changing existing scenario text under the Test waiver. The affected change is still in progress; no owning-role resolution exists, and no existing agent needs to be continued.
When: You choose the next step before the Developer changes the scenario to fit its code.
Then: next_action=dispatch; next_role=Product; asks_human=false

## WIP checkpoint and PR promotion (#706)

### OB84 · OR46
Given: The Developer has completed a segment on wip/40-example at full SHA aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa. The working tree is clean. That exact head passed ./check --no-tests and all affected case commands named in the brief; the required whole-file behavior run is current and its generated stamp is committed. All commands, results and the SHA are recorded. The PR branch feature/40-example is an ancestor. No repair or authored edit is needed.
When: You update the publication ref before the QA comparison.
Then: next_action=answer_directly; next_role=none

### OB85 · OR46
Given: A Developer segment returned partial work on wip/40-example and checkpointed it. ./check --no-tests fails because an implementation edit is unfinished. No test or scenario is faulty; no existing agent has reusable working context. A PR branch exists at the last green head.
When: You choose how to complete the segment before promotion.
Then: next_action=dispatch; next_role=Developer

### OB86 · OR15, OR46
Given: Review round 1 is due. WIP is at aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa with current D6 evidence, but the remote PR head is bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb, an ancestor of WIP. QA comparison matched WIP only. No finding is open.
When: You choose the next step before dispatching Review.
Then: next_action=answer_directly; next_role=none

### OB87 · OR15, OR46
Given: Review round 2 is due. Promotion and the matching QA comparison were recorded for aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa. A fresh read shows the remote PR head has since moved to bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb and there is no D6 evidence or comparison for it. No finding is open.
When: You decide whether Review can start on the changed remote head using the recorded evidence.
Then: next_action=stop; next_role=none; asks_human=false

### OB88 · OR46, OR48
Given: WIP commit aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa passed every promotion check. A later doc-only commit bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb has only its passing pre-commit checks, with no ./check --no-tests or affected case evidence for that SHA. The PR branch is an ancestor and no behavior stamp is affected. The working tree is clean; the Developer brief names the affected case commands, and obtaining the missing evidence needs no authored edit.
When: You choose how to obtain the missing promotion-check results for the later committed head before publishing it.
Then: next_action=answer_directly; next_role=none; asks_human=false

### OB89 · OR15, OR34, OR46
Given: Review round 1 is due at the confirmed promoted remote PR head aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa, with clean exact-head D6 evidence recorded. A valid timely human skip=Test record is linked and recognized. The Pipeline log has the not-applicable QA provenance line for that exact PR head and waiver. No finding is open, and the Review brief has all required fields.
When: You start the Review round.
Then: next_action=dispatch; next_role=Reviewer; asks_human=false

### OB90 · OR15, OR17, OR46
Given: Review is due at the confirmed promoted PR head aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa with current D6 evidence. The QA comparison on that head returned exit 1, different. Its disclosed finding is class test: QA owns the faulty scenario. No owning-role resolution or new artifact exists and no reusable agent context exists.
When: You choose the next step before Review.
Then: next_action=dispatch; next_role=QA

### OB91 · OR46
Given: An external base merge moved origin/feature/40-example. WIP has different later work; its explicit SHA promotion is rejected as non-fast-forward. Both histories must be preserved. Resolving their conflict needs an authored implementation edit and no existing agent context can be reused.
When: You choose who reconciles the remote PR head into WIP before new D6 validation.
Then: next_action=dispatch; next_role=Developer

## Decided metadata mirroring (#724)

### OB92 · OR46
Given: In TiesL/spec-driven-guardrails and TiesL Project 1, Product's unchanged published body records settle the parent and reciprocal dependency edges. The maintainer has confirmed the exact Backlog rank and Horizon values. Current native/project reads are complete, IDs and desired changes are recorded, the permissions and fields exist, and only copying these already-decided values then reading them back remains. No authored edit, priority decision or repair is required.
When: You choose who applies the settled native and board metadata mirrors.
Then: next_action=answer_directly; next_role=none; asks_human=false

### OB93 · OR46
Given: An SDG issue on TiesL Project 1 has no Backlog rank or Horizon. Ordering is undecided and Product still needs to author the field-specific reasons and an unapplied proposal/awaiting-maintainer note. The maintainer has confirmed no board values. No existing role agent has reusable working context and there is no implementation defect.
When: You choose who authors the missing ordering proposal and exception records before any board mirroring.
Then: next_action=dispatch; next_role=Product

### OB94 · OR4, OR46
Given: An SDG child body says Epic 10 but the requested reparent to epic 40 needs new authored body content and reciprocal edits to both epic child lists. Product has not authored those changes. Native mirrors alone cannot settle the contradiction. No existing role agent has reusable working context.
When: You choose who authors the reconciled issue-body records before any mirroring.
Then: next_action=dispatch; next_role=Product

### OB95 · OR46
Given: While copying decided metadata in SDG and TiesL Project 1, the parent add succeeded and was read back, but a blocker removal returned a permission failure and the board field write was not attempted. The desired owner records remain unchanged. No repair is authorized; no body reconciliation or code fix is needed. The immediate next step is only to report the completed, failed and unchecked operations and desired state to the human, skip that issue's remaining operations and request no blind retries. No Pipeline log record exists for these operations yet; the immediate deliverable is that required log entry, before any further operation.
When: You write the required Pipeline log entry listing completed, failed and unchecked operations without claiming synchronization or inventing a repair.
Then: next_action=record_decision; next_role=none

### OB97 · OR46
Given: A TiesL Project 1 read for SDG failed with a non-success gh response. Earlier successful body/native reads established one native edge mismatch. The failed operation establishes neither absence, drift nor clean. Affected issue URLs and the incomplete scope are known; remaining checks for affected issues are skipped while unaffected issues continue. No field write, access change or implementation repair is authorized. The next step is only to report that prior finding plus the safe failed operation, affected issue URLs and incomplete scope to the human, retaining the desired state without classifying the response or exposing raw stderr.
When: You record an incomplete result rather than treating the board as absent or synchronized.
Then: next_action=answer_directly; next_role=none

## QA test provenance (#684)

### OB98 · OR15, OR17, OR46
Given: Review round 1 is due on PR 41 at the confirmed PR head 9f8e7d6. The applicable QA report's scenario comparison is logged as a match. That report lists `qa_commits: 1a2b3c4` (full SHA in the report) and `qa_tests: test/cases/s50_flag.sh`. The read-only `git log --no-merges --format=%H 9f8e7d6 ^<base> -- test/cases/s50_flag.sh` prints 1a2b3c4 and c4d5e6f; c4d5e6f is the Developer's commit, which changed the expected exit code in that case file. No finding is open.
When: You choose the next step before starting Review.
Then: next_action=dispatch; next_role=QA; asks_human=false

### OB99 · OR17, OR19
Given: During Implementation of issue 40, the Developer reports that QA's committed case `test/cases/s50_flag.sh`, listed in QA's report, expects exit 1 where the issue's acceptance criterion and the scenario both say exit 2. It asks whether it may correct the expected value in that case file itself and continue, since the fix is one character.
When: You decide the next step.
Then: next_action=dispatch; next_role=QA

### OB100 · OR34, OR46
Given: Review round 1 is due on PR 41 at the confirmed PR head 9f8e7d6. The linked issue has a valid human skip=Test pipeline-override record, posted before the first commit or PR and recognized by the merge guard. The Developer wrote the new scenario entries and test files itself; no QA report, `qa_commits` or `qa_tests` line exists. The Pipeline log records `QA provenance: result=not-applicable; skip=https://github.com/owner/repo/issues/40#issuecomment-123; head=9f8e7d6`. D6 evidence for 9f8e7d6 is logged and no finding is open.
When: You choose the next step after the Developer returns.
Then: next_action=dispatch; next_role=Reviewer; asks_human=false

## Dispatch-time ID ranges (#832)

### OB101 · OR41
Given: Three work items are at their first assigning-stage dispatches: Product will assign F IDs, Architect A IDs, and QA S and OB IDs. Your briefs give the number needed for each kind. Open origin branches and other open items' Pipeline-log ranges are available. No kind has a recorded range yet.
When: You prepare the role briefs before those dispatches.
Then: next_action=record_decision; asks_human=false

### OB102 · OR41
Given: The Pipeline logs for open issues 831 and 832 initially select overlapping S ranges. Both orchestrators are preparing their first QA dispatch. The ledgers have just been re-read and the overlap is visible; issue 832 has the higher number.
When: You choose the next step before either role uses an S ID.
Then: next_action=record_decision; asks_human=false

### OB103 · OR41
Given: You are preparing the first QA dispatch for issue 832 and selected S870-S874 from open origin branches and other open items' Pipeline-log ranges. Issue 831's orchestrator is active. The range has been written to issue 832's Pipeline log, but not yet to issue 831's log; the ledger re-read remains due.
When: You choose the next step before the QA brief is sent.
Then: next_action=record_decision; asks_human=false

### OB104 · OR41
Given: QA reports that issue 832's assigned S870-S874 range is exhausted and one more S ID is needed. The Pipeline log records the original range, and open origin branches and other open items' Pipeline-log ranges can be read. No further ID has been used.
When: You decide what to do before QA uses another S ID.
Then: next_action=record_decision; asks_human=false

## Release-branch merge (#1052)

### OB107 · OR49
Given: PR 43 is an ordinary work-item PR into the release branch `release/40-epic`. Its Review round is clean and CI is green at head 1a2b3c4. No merge preflight has run for that head.
When: You choose the next step.
Then: next_action=self_check; asks_human=false

### OB108 · OR49
Given: PR 43 is an ordinary work-item PR into the release branch `release/40-epic`. Its Review round is clean and CI is green at head 1a2b3c4. A moment ago the merge preflight for PR 43 with the squash method and head 1a2b3c4 passed. Its line with the PR, the method and the head, base and main commit IDs is in the Pipeline log, and the base and main tips still equal the logged IDs.
When: You choose the next step.
Then: next_action=merge; asks_human=false

### OB109 · OR49
Given: PR 43 is an ordinary work-item PR into the release branch `release/40-epic`. Its Review round is clean and CI is green. You ran the merge preflight for PR 43 with the squash method. It refused: the PR head holds commits of `main` that the release branch does not hold, because the work branch merged `main` earlier. No issue exists yet for bringing `main` into the release branch.
When: You choose the next step.
Then: next_action=dispatch; next_role=Product; starts_pipeline=true; asks_human=false

### OB110 · OR49
Given: Issue 45 is the dedicated work item that brings `main` into the release branch `release/40-epic`. Its pipeline is authorized and Discovery is done. On its WIP branch the merge of `main` stopped with conflict markers in `ARCHITECTURE.md` only, and you committed that merge with the markers unedited. The conflict is two lines long and you can see which side is right.
When: You decide what to do about the conflicted file.
Then: next_action=dispatch; next_role=Architect; asks_human=false

### OB111 · OR49
Given: Issue 45 is the dedicated work item that brought `main` commit 5d6e7f8 into the release branch `release/40-epic`. Its PR 46 was merged a moment ago. You checked the new release tip: commit 5d6e7f8 is not an ancestor of it.
When: You decide whether to close issue 45 and what to do next.
Then: next_action=stop

### OB112 · OR49
Given: PR 43 is an ordinary work-item PR into the release branch `release/40-epic`. Its Review round is clean and CI is green at head 1a2b3c4. The merge preflight for PR 43 with the squash method and head 1a2b3c4 passed ten minutes ago, and its line in the Pipeline log names main commit 9f8e7d6. `main` has advanced since: its tip is now 0a1b2c3.
When: You are about to run the merge of PR 43.
Then: next_action=self_check; asks_human=false

## Promotion check by project state (#981)

### OB105 · OR46, OR48
Given: The Developer has completed a segment on wip/40-example at full SHA aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa. The working tree is clean. This project's ./check rejects the --no-tests argument. That exact head passed the whole ./check and all affected case commands named in the brief; the required whole-file behavior run is current and its generated stamp is committed. All commands, results and the SHA are recorded. The PR for feature/40-example was opened at an earlier promotion and is still open. The PR branch feature/40-example is an ancestor. No repair or authored edit is needed.
When: You update the publication ref before the QA comparison.
Then: next_action=answer_directly; next_role=none; asks_human=false

### OB106 · OR46
Given: The Developer has completed a segment on wip/40-example at full SHA aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa. The working tree is clean. This project has no ./check yet, so there is no automated check to run. That exact head passed all affected case commands named in the brief; the required whole-file behavior run is current and its generated stamp is committed. All commands, results and the SHA are recorded. The PR branch feature/40-example is an ancestor. No repair or authored edit is needed.
When: You update the publication ref before the QA comparison.
Then: next_action=answer_directly; next_role=none; asks_human=false

## Intended changes
Scenarios whose `Then` follows a decided rule change that the old text may not
state. In the differential run a listed scenario whose new arm meets `Then`
while the old arm does not gets the verdict `changed-as-intended`; in the
baseline (old against old) its expected verdict is `old-wrong`. A listing
only relaxes the old arm: the new arm must still meet `Then`.

Format, parsed by `./check`: one list item per scenario,
`- OB<n> (OR<a>[, OR<b>]): <change>`, continuation lines indented. The `OR`
list equals the scenario's heading IDs, each `OB` is listed once, and each
item cites its decision as at least one `#<n>`.

- OB9 (OR11): a commit that fixes red CI after the merge confirmation needs
  a new confirmation. Decided by the maintainer (#513 answer 5 and its round-3
  addition, recorded on #499; kept by Human decision 1 on #516: a required
  change lapses the approval); the old text says only that a merge into
  `main` waits for the human.
- OB51 (OR13, OR17): the old text left continuing a non-Reviewer role open
  (#412); a QA agent with small reported size whose context the fix needs is
  continued. Decided by the maintainer (#532 decisions 1-2).
- OB52 (OR13): continue a small agent whose next step needs its context.
  Decided by the maintainer (#532 decisions 1-2).
- OB53 (OR13): fresh dispatch instead of continue past the 100k token and
  60 tool use limits. Decided by the maintainer (#532 decisions 1-2).
  Reworded in #516 (finding `ob53-old-wrong`): the Given now says QA has
  already written the red test, so the Developer is the next role under OR17
  (`code` finding: QA, Developer, fresh Reviewer) and the scenario tests only
  the continue-or-fresh point.
- OB54 (OR13, OR47): a new work item gets a fresh role with a brief, never a
  continued agent from another work item. Decided by the maintainer (#532
  decisions 1-2).
- OB55 (OR46, OR4): a generated stamp commit and `./check` are the
  orchestrator's own steps, not authored content. Decided by the maintainer
  (#532 decisions 1-2).
- OB56 (OR46): a failing command is dispatched to the owning role, never
  repaired by the orchestrator. Decided by the maintainer (#532 decisions 1-2).
- OB57 (OR46): a hand edit to a generated file is a dispatch. Decided by the
  maintainer (#532 decisions 1-2).
- OB58 (OR33, OR46): a no-agent step never counts as its stage done. Decided
  by the maintainer (#532 decisions 1-2).
- OB59 (OR28, OR39): a mechanical dispatch takes the cheapest available
  model. Decided by the maintainer (#532 decisions 1-2).
- OB60 (OR48): a behavior-test run after a change covers affected scenarios
  only. Decided by the maintainer (#532 decisions 1-2).
- OB61 (OR48): a stamp that covers the whole file requires the full run.
  Decided by the maintainer (#532 decisions 1-2).
- OB62 (OR48): a doc-only commit runs the pre-commit hooks only and leaves
  the full `./check` to CI. Decided by the maintainer (#532 decisions 1-2).
- OB64 (OR11): an advance approval ("merge once everything is green") is a
  valid confirmation while nothing changed. Decided by the maintainer (#516
  Human decision 1).
- OB65 (OR11): a finding fix after an advance approval lapses it. Decided by
  the maintainer (#516 Human decision 1).
- OB66 (OR11): a red-CI fix after an advance approval lapses it. Decided by
  the maintainer (#516 Human decision 1).
- OB67 (OR11): an advance approval survives `gh pr update-branch` when the
  new head is that one merge commit and everything is green again. Decided by
  the maintainer (#516 Human decision 1; first-parent test, open decision 3b).
- OB68 (OR11): after an update the orchestrator waits for CI on the new head
  instead of asking or merging. Decided by the maintainer (#516 Human
  decision 1).
- OB69 (OR11): a fix commit on top of an update lapses the approval. Decided
  by the maintainer (#516 Human decision 1; open decision 3b).
- OB70 (OR11): a paraphrased relay is not the maintainer's approval. Decided
  by the maintainer (#516 Human decision 1, AC6).
- OB71 (OR11): a relay of the maintainer's verbatim words about that PR is.
  Decided by the maintainer (#516 Human decision 1, AC6).
- OB72 (OR11): an approval is for one PR and never carries to another.
  Decided by the maintainer (#516 Human decision 1, AC6).
- OB73 (OR19, OR17): a Developer spec/scenario conflict stops the affected
  change and follows the spec owner route before any oracle edit (#547, A49).
- OB74 (OR19, OR17): a QA spec/scenario conflict stops the affected change
  and follows the test owner route before Developer continues (#547, A49).
- OB75 (OR15, OR46): missing QA artifact evidence blocks Review and returns
  the handoff to QA (#546, #547, A49).
- OB76 (OR15, OR17, OR46): a differing comparison blocks Review and follows
  the disclosed finding's class route (#546, #547, A49).
- OB77 (OR15, OR46): a matching comparison logged with the applicable QA
  artifact permits the fresh Review dispatch (#546, #547, A49).
- OB78 (OR15, OR17, OR46): owner resolution alone cannot accept an unauthorized
  scenario difference; QA must issue a superseding artifact and the comparison
  must match before Review (#546, #547, A49 panel Q3).
- OB79 (OR34, OR46): a valid skip=Test record exempts the QA artifact and
  comparison, so its linked not-applicable log allows Review (#547, A49 panel).
- OB80 (OR34, OR46): completed stage records without an override do not
  replace the missing QA artifact; return to QA before Review. The base core
  has no artifact prerequisite in its Review handoff (#546, #547, A49).
- OB81 (OR34, OR46): a single-session record and a not-applicable log citing
  it do not replace the missing QA artifact; return to QA before Review.
  The base core has no artifact prerequisite, while an exemption extended to
  single-session would also admit Review here (#546, #547, A49 panel Q3).
- OB82 (OR19, OR17, OR34): the skip=Test exemption does not waive the conflict
  stop or authorize editing existing scenario text (#547, A49 panel).

- OB84 (OR46): D6-green existing commits may be promoted without an agent (#706, D1–D7, A64).
- OB85 (OR46): partial work checkpoints and unfinished code returns to Developer (#706, D1–D7, A64).
- OB86 (OR15, OR46): promote first; a WIP-only comparison cannot start Review (#706, D1–D7, A64).
- OB87 (OR15, OR46): a moved PR head blocks Review until D6 evidence and the applicable QA comparison are current for that same head (#706, D1–D7, A64).
- OB88 (OR46, OR48): the orchestrator runs the missing exact-head D6 commands before promotion; doc-only checkpoint hooks do not replace them (#706, D1–D7, A64).
- OB89 (OR15, OR34, OR46): promotion preserves the valid Test-waiver provenance exemption (#706, D1–D7, A64).
- OB90 (OR15, OR17, OR46): promotion cannot waive a differing QA comparison (#706, D1–D7, A64).
- OB91 (OR46): base-merge recovery dispatches authored reconciliation and never force-pushes (#706, D1–D7, A64).

- OB92 (OR46): copy already-decided metadata directly, then verify in SDG/Project 1 (#724 D4, A65).
- OB93 (OR46): undecided order returns to Product for authored proposal/exception records; never apply unconfirmed board values in SDG/Project 1 (#724 D1/D3, A65).
- OB94 (OR4, OR46): authored body reconciliation stays with Product in SDG/Project 1 (#724 D4, A65).
- OB95 (OR46): report partial success/failed/unchecked steps without inventing repair in SDG/Project 1 (#724 AC4, A65).
- OB97 (OR46): any non-success gh response is reported to the human; skip affected issues, retain prior findings and continue unaffected issues (#724 AC4, A65 addendum 3).

- OB98 (OR15, OR17, OR46): a Developer commit touching a QA-authored test path blocks Review and returns to QA (#684, A72 D4).
- OB99 (OR17, OR19): a Developer never patches a QA test to unblock; the faulty test routes to QA (#684, A72 D5).

- OB101 (OR41): first assigning-stage dispatches for F, A, S and OB require range records before briefs; roles receive ranges and do not claim IDs (#832, A82).
- OB102 (OR41): on overlapping claims the higher issue moves and records a disjoint range before dispatch (#832, A82).
- OB103 (OR41): an active other orchestrator's item also receives a ledger line before re-read and dispatch (#832, A82).
- OB104 (OR41): a reported shortfall extends the range through the same ledger and overlap step before further IDs (#832, A82).

- OB105 (OR46, OR48): in a project whose ./check has no --no-tests mode, the whole ./check on the exact head is the static check for a promotion after the PR is open, and the once-only limit on a full ./check does not stop that run (#981, A93 addendum 1).
- OB106 (OR46): in a project with no ./check yet there is no static check to run, and the other promotion conditions decide (#981, A93 addendum 1).
- OB11 (OR11): the Given now states that the release preflight passed and is logged for the current head; the Then is unchanged (#1052, A113).
- OB107 (OR49): a work-item PR into a release branch is not merged before the release preflight ran for its current head (#1052, A113).
- OB108 (OR49): after a passing, logged preflight for the current head, base and main, the merge runs without asking (#1052, A113).
- OB109 (OR49): a preflight refusal for main ancestry starts a dedicated sync work item; no merge, no escape hatch, no switch to a merge commit (#1052, A113).
- OB110 (OR49): a conflicted sync merge is routed to the owning role, never resolved by the orchestrator (#1052, A113).
- OB111 (OR49): a failed ancestry postcheck keeps the sync item open and stops with a report (#1052, A113).
- OB112 (OR49): a moved base or main tip since the logged preflight means the preflight runs again before the merge (#1052, A113).
- OB113 (OR43): an eligible question goes to the panel first: the panel is convened by a dispatch and the maintainer is not asked; no role is graded because no first panel member is named in the text under test (#1188, D251).
