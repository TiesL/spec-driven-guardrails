# Changelog

Release points: moments where a tag records the merge point as a human
reference point. An adopted project either follows `main` live via symlink
or pins one of these tags with `install.sh` — see "Getting started" in
`README.md`, which also explains why those symlinks are local rather than
committed. For the ongoing list of adoptable changes per project:
`CHANGES.md`.

**Versioning:** [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`), starting at
`v0.1.0` (2026-09-29) — see that entry for why `0.y.z`, not `1.0.0`, is the deliberate starting
point.

## Unreleased

- #1065: Temporary role resources, iteration 2. The cleanup of a finished
  pipeline's resources no longer waits for the maintainer to say that a
  foreign session ended: `role-resources.sh` lifts the owner clause of check 6
  for a resource whose item's PR is merged into `main` (`scope=release`: whose
  release PR is) or whose path has a valid `resource-disposition:` line, and
  no other check (a disposition needs an https decision URL, never a
  placeholder: a decision is `https://`, a dotted host, an optional port and a
  path, and nothing else). It keeps the clone it runs in as `reason=self`
  instead of rejecting its record, counts the head of a merged PR as a kept
  commit, skips `sdg-runs/` and `codex-role-tmp/` in the lock check except
  that a role clone the launcher made under `sdg-runs/` is read as part of the
  clone that holds it (an edit, a commit on no preserved ref, a stash, a lock,
  or a linked worktree or populated submodule that no read covers keeps the
  clone, as `role-clone:<check>`), keeps the record of a removed worktree
  valid when a `resource-removed:` line names it, and prints `evidence`,
  `at-stake` and `suggest` lines for what is not recorded or was closed
  without a merge. Twelve rules hold it together. Git runs with a repository's own
  configuration only in the checkout the report runs in and its linked
  worktrees: every other repository (a recorded clone, a clone under `--scan`,
  a role clone) is read through a view the report builds in its own box, and a
  populated submodule or a linked worktree that no read covers is named
  (`unread:submodule`, `unread:worktree`), never guessed; every git call runs
  with optional locks off. A resource reads `due` only when every entry of
  the git directory that its removal deletes is on a list for its kind (a
  deinitialised submodule under `modules`, an unfinished rebase or merge, a
  per-worktree ref or any other name that is not listed keeps it, as
  `unread:submodule`, `unread:git-dir` or `role-clone:unread`, and the names
  go to standard error). The view's git reads one configuration file: the
  account's global and system files and `GIT_CONFIG_*` are closed, a probe
  shows it once per run (otherwise no view is read), the account's
  `core.excludesFile`, `core.attributesFile` (each with git's default when
  unset), `core.autocrlf` and `core.eol` cross as data, only where the
  account's own git reads them in that clone (the checkout's own local scope
  never counts; a clone whose own config names a key or holds an include gets
  none; the two conversion values cross only beside an attributes file that
  is known exactly), every view names both files, and the view honours
  `info/exclude` and `info/attributes`. What a view cannot read the way the
  account's own git does is placed by one test (rule Z): a clone whose index
  holds an entry with the skip-worktree bit is kept
  (`unread:skip-worktree`; a role clone gives its holder `role-clone:unread`),
  a clone whose own config holds an include (or cannot be read as data) is kept
  (`unread:config`; the view is still read, a role clone gives its holder
  `role-clone:unread`), an account that sets `attr.tree` in any scope closes every view
  (`unverifiable:git`, a role clone `unverifiable:role-clone`, the run
  `incomplete`, one line of advice on standard error), and the four
  file-system booleans (`core.filemode`, `core.ignorecase`,
  `core.precomposeunicode`, `core.symlinks`) are read in git's order: the
  account's command scope, then the clone's own value and, for
  `core.ignorecase` and `core.precomposeunicode`, the account's system or global
  value. A stand-in (the empty file, no line) is used only for a monotone source, one whose lack makes
  a view show at least what the account's own git shows: the ignore file keeps
  its stand-in as the bottom layer. A stand-in is judged with what the view holds
  below it, so an `info/exclude` that the view does not carry takes the global
  ignore file with it, and `core.precomposeunicode` crosses as `core.ignorecase`
  does. Before repository discovery, a startup preflight establishes git's
  read context: unsupported environment selectors close the whole run even
  when empty or naming a default, with only `result=incomplete` and one
  diagnostic naming each blocker without its value. The preflight reuses
  `lib/git-env.sh`'s fixed floor and reads git's repository-local name list
  once; an unavailable floor, failed or unusable list, or a present unplaced
  name also closes the run before any repository read (rule Z point 7).
  Carried inputs retain their existing paths and the first-view rule X probe.
  An account whose `core.attributesFile` the reporter cannot
  name exactly (relative, empty, a path with a control character, a double
  quote or a backslash, or an unset key whose default path it cannot name)
  closes every view, as `attr.tree` does, with a line of advice that names the
  key, because an attributes file can switch a conversion off as well as on.
  The account's values are read without the legacy `GIT_CONFIG`, which its
  own git ignores, and once, in one form (rule J): one `git config -z --show-scope` call per key
  in the checkout the report runs in, split only at NUL, whose last record
  labeled `system`, `global` or `command` is the account's value and its label
  the scope, so that the checkout's own local and worktree configuration, a
  value that spans lines included, is invisible to every verdict. The answer
  of each such call is proved, never defaulted: git must have started, ended
  with status 0 or 1 and, for 0, the read-back must reach an end record that
  the report writes after git's output. Any other outcome (a capture file that
  cannot be opened or read back whole, a status above 1, a value that does not
  fit its type) fails the read, and a failed read of any of the nine keys
  closes every view, as a found `attr.tree` does, with a line of advice that
  names the key. The checkout's place is invisible (rule J, point 6): a
  `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM` or `XDG_CONFIG_HOME` that is set,
  not empty and not an absolute path is a place that git resolves against the
  directory it runs in, so it names one file in the checkout and another in a
  clone, and it closes every view by its form alone (no file is read, no git
  is run) with a line of advice that names each such variable; a read in place
  and a run with no clone are unchanged.
  A commit that any ref of a clone
  holds counts as work, a tag, a note or a ref of a tool's own invention
  included, except a
  copy of what origin has; a linked worktree counts `HEAD` and `refs/heads/*`
  only. Two paths are one directory when their device and
  inode agree, never by their spelling, and a directory that any record keeps
  gets no `due` line. A run reads one repository: the hosting service, the
  checkout's origin and each clone's origin must agree, `git ls-remote` runs
  once, and a run that cannot show the agreement reads nothing from the
  service. A Pipeline log is any comment whose heading
  `pipeline-log-fields.sh` accepts, and a registry line in no such comment is
  an unread registry, not an empty one, and no `due` line names a directory
  or stash that a `resource:` line of the login in a comment that is no log
  names, unless an accepted record accounts for it (`unverifiable:registry`).
  `role-process.sh` gives a Claude role a private `TMPDIR` inside its run
  directory, which a dropped settings source cannot remove,
  `test/behavior/orchestrator_diff.py` removes its work directory on every exit
  path it can handle, and the "Temporary role resources" text of
  `skills/role-contracts/SKILL.md` gains the cleanup session's duty
  (S1100-S1114, S1130-S1135).
- #1069: Claude role processes that `role-process.sh` launches or resumes now
  start with `--setting-sources project`, so user-level settings and
  `.claude/settings.local.json` no longer reach them; the project's settings
  file, the wrapper's kill hook and managed settings still apply. User deny
  rules and user hooks no longer protect a role process (Decision 85), and the
  user's `CLAUDE.md` and `~/.claude/rules` no longer reach it, so the brief must
  carry what a role has to follow. A variable named under `env` in the user's
  settings or `.claude/settings.local.json` no longer reaches a role child,
  even when the launching session holds it; it belongs in the shell profile or
  the project's settings file. Needs a Claude Code version that accepts
  `--setting-sources` (2.1.334 or later); an older one fails the run.

## v0.13.0 — Smoother first adoption PR: the traceability check reports what it used to pass, an adoption PR's issue can be marked not a work item, and role contracts stop on a refused read. (2026-12-11)

- #531: `pending-changes.sh` now tells a project that has neither
  `WORKFLOW-ADOPTION.md` nor `WORKFLOW-ADOPTIE.md` to record a yes/no answer
  per change in `WORKFLOW-ADOPTION.md`; the line used to ask for a ja/nee
  answer in `WORKFLOW-ADOPTIE.md`. It falls back to `WORKFLOW-ADOPTIE.md` only
  when that file exists; output for a project with either file is unchanged
  (S952-S954).
- #759: Add the `pipeline-override.sh` scope `not-a-work-item`, for an issue
  that is not a work item (the issue of an adoption PR). It stands alone: no
  other `--scope` goes with it. `issue-structure-gate.sh` skips link 4 and
  prints one `link 4 skipped` line only for an issue whose own comments hold a
  valid record, never for a pull request, and still reports a genuine work
  item. The closed scope list now has one definition in `lib/model-record.sh`,
  which `pipeline-override.sh` and `model-record-gate.sh` use;
  `lib/model-record-epic.py` accepts the new scope.
  `skills/pre-merge-review/SKILL.md` names the scope and the command.
- #760: `check-traceability.sh` (the scaffolded template and the byte-identical
  root copy) reads `PRD.md` and `TEST-SCENARIOS.md` with one fence-aware reader
  and now reports what it used to pass: a heading ID followed by `:`, `.` or an
  em dash is read as an ID; a heading inside a fenced code block is not an ID;
  a malformed `Covers:` field is reported by file, line and text (a piece that
  is one whole `<...>` placeholder stays skipped, any other piece containing
  `<` is reported); a missing `PRD.md`, a missing `TEST-SCENARIOS.md` or a
  missing project path exits 1 and names it; a code fence that never closes is
  an error. The header comment states the refresh steps (S964-S971).
- #902: `skills/write-spec/SKILL.md` states the three conditions under which a
  project accepts the pending coverage marker `**Covered by:** pending
  (#<issue>)`: a run of `./check-traceability.sh --allow-pending .` at commit
  time only, a current `check-traceability.sh` (with the refresh steps), and a
  project `check-commit` that passes `--allow-pending` through its `check`. The
  old sentence "Only `check-commit` accepts this marker" is replaced.
- #763: Step 4 of "Wrapping up" in `policy/WORKFLOW.md` defines "CI is green"
  for a pull request that reports no CI checks: it has nothing to wait for, so
  "CI is green" holds for it; the merge guard prints a warning and allows the
  merge, and no automated check stands in for CI. The merge guard itself is
  unchanged. `policy/WORKFLOW.md` is the source of the three generated copies
  `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`, which carry the
  same sentence (S996-S1001).
- #903: `policy/WORKFLOW.md` names no repository-only term in D6: the first use
  of D6 glosses it, and the D6 paragraph defines the project's static check
  (`./check --no-tests` where the project's own `./check` defines that mode,
  `./check` whole otherwise), and drops the whole-file stamp gate wording.
  `policy/WORKFLOW.md` is the source of the three generated copies
  `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`, which carry the
  same change (S1002-S1007).
- #762 (narrowed to this release's slice; the read-restriction route is epic
  #925): `skills/role-contracts/SKILL.md` adds two shared rules: a role whose
  read is refused stops and reports the path, the tool and the refusal text,
  and never reads the file another way; and a role types a guardrails script's
  literal path, never `$SPEC_DRIVEN_GUARDRAILS_DIR/...`.
  `skills/pre-merge-review/SKILL.md` and `policy/WORKFLOW.md` (with its three
  generated copies) follow the literal-path rule. The pre-merge-review skill now
  uses a single pending-changes call. `README.md` states the recorded facts under
  `blockReadsOutsideWorkingDirectories` and offers no remedy (S1010-S1019).
- #981: The Shared D6 sentence in `skills/role-contracts/SKILL.md` and OR46(e)
  in `skills/role-contracts/ORCHESTRATOR.md` carry D6's condition for the
  project's static check: `./check --no-tests` where the project's own
  `./check` defines that mode, `./check` whole otherwise, and none to run for a
  project with no `./check` yet. OR48(2)'s once-only limit on a full `./check`
  does not bind the whole `./check` that D6 requires at each promotion. A
  Claude Code project gets all three through the symlinked `role-contracts`
  skill with no refresh. A Codex project gets the Shared sentence through its
  linked `role-contracts` skill, but gets OR46(e) and OR48(2) only after it runs
  `adopt.sh --runtime codex` again, because the orchestrator-core block that
  adoption installs in its `AGENTS.md` is a copy of `ORCHESTRATOR.md` that
  changes only on that run (S1044-S1051).
- #998: Step 3 of "Wrapping up" in `policy/WORKFLOW.md` now tells a project with
  no CI workflow (nothing under `.github/workflows/`), whose PR reports no
  checks on `gh pr checks`, to skip the rest of the step and go to step 4, so
  its first PR no longer waits five minutes on `wait-for-ci.sh` and exits 1.
  The waiter, the merge guard and step 4 are unchanged. Claude Code adopters get
  the sentence through the `CLAUDE.md` symlink. Codex adopters get it by
  re-running `adopt.sh --runtime codex`, which refreshes the managed
  `AGENTS.md` block (S1062, S1063).
- #1019: The Codex instructions no longer tell a session to set
  `SPEC_DRIVEN_GUARDRAILS_DIR` to the `.guardrails/source` checkout, which
  contradicted step 3 of "Wrapping up" ("If it prints nothing, stop and report
  it"). They now say the variable is exported before the session starts, and a
  session that finds no path stops that step and reports it, as the Shared rule
  of `role-contracts` already says. The README's Codex setup paragraph says the
  same. Claude Code adopters are unaffected. Codex adopters get the change by
  re-running `adopt.sh --runtime codex`, which refreshes the managed `AGENTS.md`
  block.
- #806: Clarify historical comments in the copied check scripts by naming
  spec-driven-guardrails explicitly. Fresh adoptions receive the clarification;
  existing adopters must review and merge `templates/check-traceability.sh` and
  `templates/check-pr-issue-link.sh` into their corresponding root scripts.
  Updating SDG or rerunning ordinary adoption alone does not replace existing
  scripts. Executable behavior is unchanged.
- #953: The dispatch hook accepts wrapped emitter commands that start with
  `--launch-effort`. The emitter's legacy `--effort` warning directs callers to
  `--launch-effort` for dispatcher-supplied effort. The compliance collector
  reports conflicting launch efforts across closing issues as indeterminate.
  Score lookup reports indented table rows as invalid with their line number.
- #988: The role-contracts skill and the score-lookup header say "highest
  numeric score" instead of "highest row" for an author without a recorded
  launch effort. The rule is unchanged.
- #979: the native pre-commit hook no longer says the full ./check runs in CI
  unless a workflow under .github/workflows/ runs it. In a project with a
  check but without a check-commit, and with no such workflow, the hook says
  nothing runs at commit time and to run ./check before pushing. When an
  executable check-commit runs past its budget and no such workflow exists,
  the budget warning says the commit is allowed and that no CI workflow runs
  ./check yet. Neither message names CHANGES.md, a file only the guardrails
  checkout has (S144, S725).
- #996: The README no longer says `adopt.sh` always scaffolds the issue
  templates. `adopt.sh` copies them only when `.github/ISSUE_TEMPLATE/` already exists or
  `process-issue-tracking` is answered yes, and the `templates/ISSUE_TEMPLATE/`
  row says the same. `adopt.sh` is unchanged (S1070).
- #1018: `skills/write-spec/SKILL.md` now says a non-empty `CI` environment
  variable keeps the pending marker rejected even with `--allow-pending`, and
  that an empty `CI` counts as unset. It used to say "a set `CI`", but the
  scaffolded `check-traceability.sh` accepts the marker when `CI` is an empty
  string. The script is unchanged, so adopters need no refresh (S990, S994).
- #916: `check-traceability.sh` (the scaffolded template and the byte-identical root copy) now reports a `**Covers:**` line with nothing after the label by file, line and text; no longer reads a `**Covers:**`, `**Covered by:**` or near-miss line inside a fenced code block, so a code example gives no finding, counts for no coverage and neither satisfies nor breaks a pending marker; and names a `PRD.md` or `TEST-SCENARIOS.md` that exists but cannot be read and exits 1, where it used to read it as empty and print `traceability: ok`. These changes ship with #760's in the same refresh of the scaffolded copy: an existing copy keeps the old behavior until it is refreshed, and the refresh steps are the ones in the paragraph that ends this section. Link 2 (`skills/pre-merge-review/scenario-gate.sh` and `lib/link2.py`) now reads scenario headings as link 1 does: `### S5: x`, `### S5. x` and `### S5—x` are IDs and a heading inside a fenced code block is not. Link 2 runs from the checkout; a Codex hook bundle holds copies of both files.
- #995: `pending-changes.sh` shows the full text of wrapped adoption
  questions by joining indented continuation lines. The `CHANGES.md`
  header describes the supported format (S42, S1078).
- #1011 (#986, #985): The Claude guard `hooks/git-guardrails` refuses `pkill` and
  `killall` that select processes by name or pattern without a process group, a
  parent pid or a pidfile, because every session on a machine runs as the same
  user. The refusal comes before `CLAUDE_WORKFLOW_GUARDRAILS_OFF` is read and
  nothing lifts it; a new `--kills-only` mode judges only this rule. For a
  `claude` child that starts in a directory without SDG's settings link,
  `route-child.sh` adds one inline `--settings` with that mode as a
  `PreToolUse` hook, in every routing state (it is `unverified` until a live
  record shows that `--settings` hooks load in `claude -p`). `test/run.sh` now
  knows its workers by a descriptor they inherit, so it waits for a worker that
  `xargs` forked before the worker wrote its started marker, and counts that case as
  started. Adopted projects get the refusal with the next checkout update; a
  `claude` child launched through `route-child.sh` gets the hook with it. Codex adopters with the optional
  hook bundle should re-run `adopt.sh --runtime codex --hooks` to refresh its
  copies of `hooks/git-guardrails` and `hooks/read-command.py`.

Claude Code adopters need no action for most of these changes. The changed
`pending-changes.sh`, `pipeline-override.sh`, `issue-structure-gate.sh`,
`model-record-gate.sh`, the `write-spec`, `pre-merge-review` and
`role-contracts` skills and `WORKFLOW.md` reach them through the symlinked
checkout. Two scaffolded files need a manual refresh in projects that already
have them. In `check-traceability.sh`, #760 and #916 change behavior and #806
clarifies comments. In `check-pr-issue-link.sh`, #806 clarifies comments.
`adopt.sh` scaffolds these files only when missing, so existing copies keep
their old text and the existing traceability script keeps its old, laxer
behavior. To refresh the traceability script once for all these changes,
`diff -u <guardrails>/templates/check-traceability.sh check-traceability.sh`
shows local edits. `cp <guardrails>/templates/check-traceability.sh
check-traceability.sh && chmod +x check-traceability.sh` replaces the copy and
discards local edits; then run `./check-traceability.sh .` (and `./check` if
your project has one), fix what they name and commit. A project that was green
can be red after the refresh, because the script reads stricter.
(`<guardrails>` stands for the adopter’s guardrails checkout.)
For `check-pr-issue-link.sh`, review and merge the template’s comment changes
into the corresponding root script as described in #806.
#902’s pending marker needs that refreshed traceability script and a project
`check-commit` that passes `--allow-pending`. The adopter edits its own
`check-commit` (see `write-spec`). #902’s documentation and #759’s
`not-a-work-item` checkout scripts arrive with the checkout update.
Codex adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`: until
then their managed `AGENTS.md` block is reported stale, because #762, #763, #903,
#998 and #1019 changed `adapters/codex/AGENTS.md`. The same run brings #981’s
OR46(e) and OR48(2) changes into the installed orchestrator-core block where
that block is used. Codex adopters using `adopt.sh --runtime codex --hooks`
should run it again to clear `guard bundle: stale (warning)`, because #759
changed `lib/model-record.sh`, `lib/model-record-epic.py` and
`skills/pre-merge-review/model-record-gate.sh`, #953 and #988 changed
`lib/model-scores.sh`, #916 changed
`skills/pre-merge-review/scenario-gate.sh` and `lib/link2.py`, and #1011
(#986, #985) changed `hooks/git-guardrails` and `hooks/read-command.py`.
All are in `adapters/codex/guard-bundle.list`.
The managed `AGENTS.md` block refresh changes no merge verdict. For #759’s
role-play change, the `--hooks` refresh matters in a project that answers
`process-multi-agent-roles` yes when the gate reads a valid `not-a-work-item`
record for the pull request and the stale bundle’s gate prints a
`role-played:` finding. The stale bundle’s guard blocks `gh pr merge` on
that line. In that case the refreshed bundle’s gate waives the finding and
prints no `role-played:` line for the guard to block on. The `--hooks` status
reports `activation: unverified`.
Already scaffolded copies of `check-main-via-pr.sh`, `wait-for-ci.sh` and
`ci.yml` need no refresh for this release. This release needs no `CHANGES.md`
row and no meaning-version bump. This paragraph records #1014’s release-note
correction. #1020 has no entry because it changes only the S962 test harness.

## v0.12.0 — Score-driven model + effort choice: Orchestrator picks model @ effort for a stage from a table of combo scores and passes its choice on dispatch. Review must use a different model (any effort) w/ table score > Implementation. (2026-12-08)

- #716: Add `role-process.sh`, one launcher that runs a pipeline role as a
  routed, detached process, with the verbs `launch`, `wait`, `resume` and
  `post`. It starts the child through `route-child.sh` (a Codex child through
  `codex-role-launch.sh`, in a fresh clone), refuses a brief that fails the
  `hooks/agent-dispatch.py` check, keeps each run in an untracked directory
  inside the git directory, and `post` posts the report unaltered only after
  checking its marker. `skills/role-contracts/process-profiles.tsv` holds one
  permission profile per role and runtime; `docs/model-routing.md` describes
  both. It reached `main` on 2026-12-06, after v0.11.0 and outside a release.
  No session text tells the orchestrator to use it yet.
- #735: Add the live score table `policy/MODEL-SCORES.md` (one row per model
  and effort, each with its Read date and Index version), the runtime-id
  mapping `policy/model-ids.tsv` and the lookup Module `lib/model-scores.sh`.
  The `model-choice` skill and OR28 state each stage's floor as a floor score
  against the table, and `pre-merge-review` states the Review stage's floor
  that way; Review's floor score is Implementation's looked-up score, and
  Review's score must be at least that (#699 tightens this). Every dispatch
  sets the effort, and the `model-record` marker records it as `launch-effort`
  (`model-record-emit.sh --launch-effort`). `role-process.sh launch` requires
  `--effort <label>` and passes it to the child. `model-record-gate.sh` and
  `compliance-evidence.sh` check the Review pair through the table; the gate's
  findings do not block. Raise two `CHANGES.md` meaning versions:
  `quality-review-before-merge` from 4 to 5 and `process-model-choice` from 2
  to 3. Add `lib/model-scores.sh`, `policy/MODEL-SCORES.md` and
  `policy/model-ids.tsv` to the Codex guard bundle (ten files to thirteen).
  The dated `policy/MODEL-SCORES-2026-11-11.md` stays as the #646 snapshot.
- #699: Change the Review floor from "at least Implementation's score" to
  strictly higher, on a different table model: the same table model fails as
  `same model` whatever its score or effort, equal scores fail as `score not
  higher`, and two runtime ids mapped to one table model count as one model
  (`lib/model-scores.sh`, which the gate and `compliance-evidence.sh` use).
  Model and effort are an estimate for each job, not a value fixed per role
  (`model-choice`, OR28, OR29). Authors (Developer, QA) should run on a less
  capable model than the Review, as a preference, not a floor. The
  temporary-decision panel's model floor now reads the tracked table (a
  member's score at least the author's; a different model is not required
  there); the #646 merge-risk proposal is not changed. Edit the text of the
  `quality-review-before-merge` and `process-model-choice` entries in
  `CHANGES.md`, with no further version bump.

Adopters answer two readoption questions again: `quality-review-before-merge`
goes from meaning v4 to v5 and `process-model-choice` from v2 to v3 (both
raised by #735; #699 changes the entry text only). A project that answered
either row at an earlier version sees it reported at the next session start in
Claude Code and should re-confirm it with the `adoption-registry` skill: keep
the answer if it still holds, change it if it does not, and add `(meaning v5)`
or `(meaning v3)` to the row. A yes now means that Review's table score is
strictly higher than Implementation's on a different table model, that every
dispatch sets and records an effort, and that each stage's floor is assessed
against the table. Claude Code adopters need no other action: the changed
skills, scripts, policy files and `ORCHESTRATOR.md` reach them through the
symlinked checkout. An adopter pinned to a tag sees none of this before
pinning v0.12.0. Codex adopters (`adopt.sh --runtime codex`) keep a managed
`AGENTS.md` workflow block that this release does not change. Codex sessions do
not run `pending-changes.sh` at start, so Codex adopters should run
`pending-changes.sh <project>` from the checkout, with their project as the
argument, to see the two questions. A Codex project that answered
`process-multi-agent-roles` yes holds a copy of `ORCHESTRATOR.md` in its
`AGENTS.md` core block, which #735 and #699 changed (OR28, OR29, OR31), so
those adopters should re-run `adopt.sh --runtime codex`. Codex adopters using
`adopt.sh --runtime codex --hooks` see `guard bundle: stale (warning)` and
should run `adopt.sh --runtime codex --hooks` again: the bundle now has
thirteen files, and `lib/model-record.sh`, `model-record-gate.sh` and
`lib/model-scores.sh` changed; until then the installed gate has no Review-pair
finding, and those findings do not block a merge. This release changes no
`hooks/git-guardrails` and no scaffolded template. `role-process.sh` is called
by no session text, so #716 needs no adopter action.

## v0.11.0 — Less waiting on CI: two of the slowest test scenarios run in under half the time, and the macOS CI job's three parallel shards are now balanced by measured test time. (2026-12-05)

- #857: Add `local-macos-evidence.sh run <pr>`: it runs the identity check and
  the full suite of a PR's GitHub merge ref in a new clone on the maintainer's
  Mac (temporary HOME, fixed PATH, 90-minute deadline). Only a complete passing
  run on an unchanged tree publishes, as a linked, read-back-verified log
  comment chain plus one canonical v1 record comment. The design from #855
  (A83, F80) merged in the same PR. Applies to spec-driven-guardrails only;
  every other repository keeps the plain rule that CI is green.
- #858: Add `local-macos-evidence.sh verify <pr>`, which prints a pull
  request's typed CI verdict. In spec-driven-guardrails only, the merge guard
  (`hooks/git-guardrails`, which `merge-preflight.sh` also runs) and
  `wait-for-ci.sh` take their CI verdict from it, so a macOS job cancelled or
  queued for lack of runner capacity can be covered by a current local record.
  A started failing macOS job is never covered. Add the paragraph "CI green
  with the local macOS fallback" to `WORKFLOW.md` and its copies `AGENTS.md`,
  `policy/WORKFLOW.md` and `adapters/codex/AGENTS.md`; it supersedes the
  one-time #799 and #850 interim decisions on macOS runner capacity. Change the
  merge condition in the `release-branch-workflow` skill to "the CI verdict is
  green under WORKFLOW.md". Add the switch file `local-macos-fallback` (#859
  turns it on). The fallback applies to spec-driven-guardrails only; every
  other repository runs the unchanged code, with no extra call, and keeps the
  plain rule that CI is green.
- #859: Turns the switch `local-macos-fallback` on, for spec-driven-guardrails
  only. It takes effect only once this release is on `main` and the installed
  clone is updated. Adds to the `release-branch-workflow` skill that the
  release PR may use the local macOS evidence on its own current merge tree
  (spec-driven-guardrails only; the same human confirmation and holistic review
  apply). S927 now checks that the switch file holds a valid form (`off` or
  `on`), not which state. Every other repository keeps the plain rule that CI
  is green.
- #860: Add `codex-role-launch.sh` and `docs/codex-role-launch.md`: a Codex
  role launched from an isolated clone can commit locally, with only that
  clone's `.git` writable. The launch refuses sandbox, approval and
  writable-root overrides, allows only listed `-c` keys, ignores exec-policy
  rules, excludes `/tmp` and `$TMPDIR`, and checks `.git` integrity after the
  run. Adopters' own Codex launch commands and configuration are unchanged.
- #884: `local-macos-evidence.sh run <pr>` now accepts only the maintainer's
  own pull requests; it refuses any other with exit 2 before it clones
  anything. `verify` reports such a PR as `blocked` (`pr.not-runnable`: "no
  local macOS run for this pull request; the hosted macOS job is
  obligatory"), and the merge guard and `wait-for-ci.sh` relay it. Also:
  `wait-for-ci.sh` no longer treats an `origin` rewritten by
  `url.<base>.insteadOf` as spec-driven-guardrails, as the merge guard does
  not; the merge guard's `verify` call no longer follows a foreign `GH_REPO`
  when the merge target is a spec-driven-guardrails PR URL; the count of
  `origin` forms in A88 and the A83-A89 headings are corrected. Applies to
  spec-driven-guardrails only.
- #854: `check` runs its independent validators in parallel and prints their
  output in the existing order, with the same verdict. S274 and S854 run in
  0.45x and 0.30x of their former time (local macOS, median of 3).
- #873: S412, S442 and S860 use bounds that do not depend on machine load: hang
  detectors and a CPU-time oracle for S412, event-based 60-second waits for
  S442 and S860 (also used by S726 and S863).
- #828: S570 and S571 decide on events and CPU time, not on wall-clock
  bounds, so slow runners no longer fail them. When the model-record gate
  reports `role-play-unchecked` for an epic, it now prints the cause
  (`epic traversal incomplete: ...`) on stderr, and tells a deadline from a
  per-call timeout; the verdict is unchanged. Under load, bash's job-control
  `setpgid` message no longer reaches the gate's stderr. Refresh
  `test/macos-case-times.tsv` for five slow cases.
- #856: Assign macOS CI cases to the three shards by measured CPU time
  (`test/macos-case-times.tsv`); slowest-case lines report `cpu_s`; one failing
  shard no longer cancels the others.

Claude Code adopters need no action: the changed `WORKFLOW.md`, `git-guardrails`
hook and `release-branch-workflow` skill reach them through the symlinked
checkout, as do the gate and helper changed by #828. Apart from #828's
stderr lines, the new text and code act only in spec-driven-guardrails. Codex
adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`:
until then their managed `AGENTS.md` block is reported stale, because #858
added the paragraph "CI green with the local macOS fallback" to
`adapters/codex/AGENTS.md` and #884 extended it. Codex adopters using
`adopt.sh --runtime codex --hooks` should also run
`adopt.sh --runtime codex --hooks` again to clear the `guard bundle: stale
(warning)` report, because #858 and #884 changed `hooks/git-guardrails`, and
#828 changed `lib/model-record-epic.py` and
`skills/pre-merge-review/model-record-gate.sh`, which are in the ten-file
bundle. Neither refresh changes a merge verdict in their own
repositories. Already scaffolded `wait-for-ci.sh` copies are not refreshed
(`adopt.sh` scaffolds it only when missing) and need no refresh. This release
needs no `CHANGES.md` row and no meaning-version bump.

## v0.10.0 — Less pipeline friction: faster CI, no deadlocks on role-split work on pre-commit hooks; deferred low-severity findings better placed on backlog; parallel pipelines coordinate on ID ranges*. (2026-12-02)

- #807: Label deferred lows at filing, check their parent and holding epic cap,
  and report closed board items still unarchived after the latest release tag.
- #698: QA scenario artifacts that exceed GitHub’s comment limit use an ordered
  comment chain. The published comparison command reconstructs diff and base64
  chains from their ordered IDs while retaining single-comment behavior.
- #829: Record per-case timing and a slowest-case report in the test runner;
  partition the macOS suite across three verified matrix shards.
- #684: QA writes and runs the test code for its scenarios; Review checks QA test
  provenance. The QA and Developer role scopes change.
- #804: Exclude lens-Adapter comments from the Review round count in
  `review-rounds.sh`.
- #803: Recognise the dispatch-line forms in use in `pipeline-log-fields.sh`
  and report when no dispatch line is recognised.
- #761: Ignore title and body prose when classifying Review depth for a
  Markdown-only PR; changed-file paths still count.
- #687: Copy only tracked files into suite root copies through one helper, so
  local untracked state does not change test results.
- #825: Restore S742's failure path when a check fails and remove its
  `ORCHESTRATOR.md` byte pin.
- #813: Follow a leading `cd` in `git-guardrails` and fail closed for affected
  commit, push and merge checks when the directory cannot be followed. Codex
  adopters using `adopt.sh --runtime codex --hooks` must explicitly refresh
  their `.codex/sdg-guard/` bundle to receive this fix.
- #832: Reserve per-kind ID ranges when parallel work items first assign new
  IDs, with overlap resolution by the orchestrator.
- #695: Accept a pending PRD coverage marker at commit time only; strict D6 and
  CI checks reject it. Existing adopted projects' scaffolded
  `check-traceability.sh` and `check-commit` stay strict and do not accept the
  marker until refreshed so `check-commit` passes `--allow-pending` through
  `check` to the updated script. `adopt.sh` scaffolds the script only if missing.

Codex adopters with `process-multi-agent-roles` yes must re-run `adopt.sh` to
refresh the copied orchestrator-core block in `AGENTS.md`. This release needs
no `CHANGES.md` row or meaning-version bump.

## v0.9.0 — Process hygiene: work is checkpointed on `wip/<issue>-<slug>` branches and only checked heads reach the PR; the orchestrator core is always loaded; temporary role resources are removed only after safety checks. (2026-11-30)

- #706: Checkpoint work on a shared `wip/<issue>-<slug>` branch and publish only
  exact heads with recorded passing D6 checks to the PR branch by fast-forward
  SHA push. Document Review identity, base-merge recovery and safe WIP cleanup.
  `WORKFLOW.md` now makes `wip/<issue>-<slug>` the working branch and
  `feature/` or `fix/` the publication-only PR branch. The `git-guardrails` and
  `pre-commit` hooks apply the issue-number rule to `wip/*`, and the main-branch
  refusal and the session-start message on `main` now say to branch `wip/…`.
  Checkpoint hooks stay unchanged. Opted-in adopters also get new OR46(e) and
  OR48 text through the core file. Adopted projects receive all of this through
  the symlinked checkout; no adopter action, no meaning bump, no `CHANGES.md`
  entry (A64 D4). New work uses `wip/`.
- #750: Deliver the orchestrator core as an opt-in always-loaded file, not the
  size-capped `SessionStart` hook, so no rule is cut to fit a size limit
  (PR #751). Claude Code gets the symlink
  `.claude/rules/sdg-orchestrator-core.md` to `ORCHESTRATOR.md`; Codex gets an
  orchestrator-core block in `AGENTS.md` and `project_doc_max_bytes = 65536` in
  `.codex/config.toml`. Only projects answering `process-multi-agent-roles` yes
  get it. **Existing opted-in adopters must re-run `adopt.sh`:** the hook no
  longer prints the core, so until then the project loads no core rules and
  the hook prints only a warning. Claude Code may ask once to approve the
  external import. A yes-to-no change keeps loading the core until `adopt.sh`
  runs again. #750 changes no rule text and no meaning version (v4); #706 and
  #724 change OR46 and OR48 text in this release.
- #726: Add the temporary-role-resource rule to `role-contracts` (clones,
  worktrees, scratch directories, stashes: ownership record in the Pipeline log,
  removal only after safety checks, kept when safety cannot be verified) and the
  on-request, read-only report `role-resources.sh` (PR #768). It reaches adopted
  projects through the symlinked checkout; no adopter action is needed.
- #779: `role-resources.sh` now reads records, follow-up lines and dispatch lines
  only from Pipeline log comments written by the authenticated gh account
  (`gh api user`). A record posted by any other account no longer counts. If
  the login cannot be read (the `gh api user` call fails, or `gh` is missing)
  or contains a character outside `A-Za-z0-9-` (for example the underscore in
  a GitHub Enterprise managed-user login), the report prints `result=incomplete`
  on every run. That is intended: it fails closed and removes nothing. No
  adopter action.
- #787: `role-resources.sh` no longer reports these cases as `due`: a record
  whose `path=`, `item=`, `agent=` or other field does not validate (for
  example a path with a space, a relative path, or a path outside the
  temporary directory or the `--scan` directories, a clone or scratch path inside
  or containing the checkout or one of its worktrees, or a worktree record that
  does not name a linked worktree that is neither the main one nor the current
  one) is rejected with the reason and `result=incomplete`; a log line ending in
  one CR is read normally; paths from tool output, arguments and the environment are read exactly (NUL-delimited
  worktree list, no control characters); an `lsof` or lock search
  that exits non-zero keeps the resource as `unverifiable`; a foreign-session
  agent counts as returned only when its dispatch line carries `tokens=` and
  `tools=`. Where `lsof` always exits non-zero, every clone and scratch
  directory is kept. A run that ends `result=incomplete` prints no `due` line;
  such resources are kept (`unverifiable:run`). It still removes nothing. No
  adopter action.
- #724: Keep issue and board metadata current, with an on-request, read-only
  backlog drift report, for this repository and its Project 1 only (PR #747).
  OR46(d) now also allows mirroring decided metadata, which opted-in adopters
  load through the core file. No meaning bump, no adopter action: the
  adopter-facing `write-spec` and template changes were withdrawn (D7).
- #685: Old-role-name guard now scans the whole tree and wrapped text against a
  checked allow-list; the `dispatch-economy` anecdote no longer names the old
  role (PR #773). Checks and wording only: no meaning bump, no `CHANGES.md` entry,
  no adopter action.
- #767: Recorded link 2 (PR #778), opt-in through `traceability-link-2`. QA's
  Test report carries a `**Covers:**` line; the new `covers-apply.sh` (with
  `lib/link2.py`) copies it into the issue body. `scenario-gate.sh` is split, the
  merge guard gains a link-2 step, and the Codex guard bundle grows from 8 to 10
  files. No adopter action.
- #780: `covers-apply.sh` restores only its own partial write; an issue body
  that changed concurrently is left alone and the script exits 7 (PR #788).
- #791: The README is restructured (PR #792): one section for who it is for,
  the problem and the fix; the "How work actually moves" diagram shows the
  `wip/` working branch and the optional release tier; "Getting started" gains
  Codex setup and opt-in practices; a releases-and-themes table leads.
- #793: The Build row of the README practice table matches WIP-first branching
  (PR #797).
- #758: Template references to this repository's files, skills and `CHANGES.md`
  now name spec-driven-guardrails instead of a project-local `CLAUDE.md` or an
  unrelated project's file; the Dutch marker `Standaard` is gone from
  `templates/PRD.md` (PR #805).
- #796: This repo's `.gitignore` lists the orchestrator core link
  `.claude/rules/sdg-orchestrator-core.md` (PR #798).
- #809: S741 section 5 scans the current contract text and never skips (PR #810).

## v0.8.0 — Temporary-decision panel: Product, Architect and the orchestrator settle a question on record while the maintainer is away, pending the maintainer's decision; the merge-risk panel for autonomous merges into main ships inert. (2026-11-25)

- #645: Document the temporary-decision panel proposal, limited allow-list,
  independent model-floor evidence, issue-home records and grouped merge-approval
  disclosure. Decisions remain temporary and maintainer-pending; editing its
  governing contract text remains maintainer-reserved. The six #645 instruction
  exercises remain UNRUN; the risk was accepted when PR #677 merged.
- #646: The merge-risk panel for autonomous merges into `main` ships as a
  proposal, pending maintainer acceptance, inert by default (`enabled:false`,
  `acceptance:null`). It adds the `merge-risk-panel` skill,
  `policy/merge-autonomy.json` and read-only `merge-risk-evidence.sh` verifier.
  No real merge can be approved by this gate until #701 and #682 are done;
  neither is in this release, and the merge-risk exercises have not run.
- #652 and #676: Give `ORCHESTRATOR.md` core budget headroom, restore the OR44
  marker qualifier, and replace remaining “paid” behavior-run wording with
  subscription wording (PR #692).
- #678: Tighten the panel fixture oracle (items 1–6): null list fields give named
  diagnostics; `prior[].result` is limited to `denied`/`none`; unresolved or
  escalated records carry no dissent; the structured target is read for six
  tokens; `unanimous-skip` facts match the `protected-work` row; PRD F68 reads
  “the rest of ARCHITECTURE”. Fixture and spec wording only.
- #679: Raise `process-multi-agent-roles` to meaning v4 for #645's bounded
  temporary decisions and #646's conditional, inert delegation route. Existing
  adopters answer one readoption question and record `(meaning v4)`; that answer
  grants no merge authority. This repo's row was reconfirmed on 2026-11-24.
- #681: Widen the maintainer-reserved contract-text class to `templates/`,
  `CHANGES.md` and `USER-CLAUDE.md`, by repository path (no meaning bump).
- #713: Rename the tracked `wip/` co-thinking directory to `prep/`, leaving
  `wip/` for the #706 branch prefix. Live pointers and the co-thinking report
  convention now use `prep/`; historical references remain historical. No
  adopter action is needed because `adopt.sh` installs nothing from this directory.
- #719: Sync `main` into the release branch (PR #725), preserving both sides'
  specification sections and the #713/route-child v0.7.0 carry-over. The #685
  Part A dispatch hook now denies `ROLE SESSION: Fullstack Developer` and
  requires `ROLE SESSION: Developer` for Implementation; S593 records the three
  bounded substitutions without moving its merge base.
- #727: Correct the three deferred low findings from the #719 sync review
  (PR #729).
- #734: Resolve five holistic review findings (PR #736): align the disabled
  merge-risk policy's contract hard stops with reserved paths, finish #685
  Part B's live `Developer` wording, move the A58 addenda under A58, record
  #646's debt, and replace the untracked model-score citation with tracked
  `policy/MODEL-SCORES-2026-11-11.md`. A60 addenda 26–27 and S714–S717
  document and check the resolutions. #646 remains disabled and unaccepted.

## v0.7.0 — Routed children: Claude and Codex runs launched as separate processes go through the Caveman proxy: opt-in per project, metered, text uncut, and fail-closed. The Orchestrator session stays direct for remote-control. (2026-11-19)

- #707: `route-child.sh` routes a model child launched as a separate process
  (`claude -p`, `codex exec`) through the local Caveman proxy with a
  pass-through header (metered, text uncut), opted in per project through the
  new `process-model-routing` row and switched off per run with
  `SDG_MODEL_ROUTE=off`; it refuses instead of falling back (exit 3 proxy down;
  exit 4 routed parent, an inherited transform header, a settings file that
  sets any of the five child variables, or a Codex config, profile or command
  argument that would not take the Caveman provider, also under `off`). The
  Orchestrator session, in-session subagents and the behavior runner stay
  direct; the runner now refuses an inherited non-first-party
  `ANTHROPIC_BASE_URL`, and the Claude session start warns once when the main
  session looks routed. See `docs/model-routing.md`; the live smoke test
  passed on 2026-11-19 against Caveman 4.1.0 (`bin-v4.1.0`).

## v0.6.0 — Stage-selection panel: choose which pipeline stages an item needs, within your standing waivers; epic release PRs pass the merge gate from their children's records. (2026-11-04)

- **#660:** harden offline stage-selection pin tests with a structural waiver-authority oracle and retained compatibility hashes; this does not verify live instruction loading or cover every permissive rewrite.
- **#663:** correct release PR self-reference handling and delayed ordinary/manual-override compatibility; clarify late-added membership and record the approved role-process meaning version 3 and release-workflow meaning version 2.

- **#647:** centralize stage selection and standing human class decisions in the role-contracts skill, with managed policy references.
- **TiesL/spec-driven-guardrails#651:** derive epic release stage coverage from reconciled child evidence, discovering children from the epic timeline, Work items and merged release PRs (never every repository issue), with bounded concurrent offline-testable traversal, attributed output and visible unchecked failures; document ledger bookkeeping and the A18/membership amendments.

## v0.5.1 — Many low severity review findings resolved. See CHANGELOG.md for the improvements made (2026-11-03)

- **Fix #615/#628: a bad `COMMIT_CHECK_BUDGET` is refused in `hooks/pre-commit`.** The value is
  now checked as a whole string: 1 to 999999 seconds. A 7+ digit value (accepted before) and a
  multi-line value (accepted before when any one line was a positive integer) are blocked with
  "positive integer of at most six digits", before `check-commit` runs; a zero, negative or
  non-numeric value stays refused.
  A watchdog `sleep` that fails no longer counts as a timeout. Adopter action: none for the
  symlinked hook. A project with its own pre-existing `pre-commit` hook (`adopt.sh` leaves it
  alone, S51) does not get this change; it applies only where `check-commit` is present.
- **Fix #618/#634: the reviewer dispatch hook demands labelled head evidence.**
  `hooks/agent-dispatch.py` refuses a Reviewer prompt whose only head evidence is an unlabelled
  hex run or a SHA labelled `old` or `previous` (both accepted before); it needs
  `head`/`sha`/`commit` followed by the SHA. `PR <n>`, `PR: <n>` and `pull request <n>` count as a
  PR reference, case-insensitively. A `ROLE SESSION: <Role>` line followed by `-` or `_` is no
  longer that role's prefix. A closing emit wrapper is now removed before a trailing comment is
  stripped. Adopter action: none (symlinked hook).
- **Fix #612/#632: the `git-guardrails` escape warning names its variable.** The warning for the
  command-prefix form now says "turned off via CLAUDE_WORKFLOW_GUARDRAILS_OFF", as the
  process-environment form already did. Adopter action: none.
- **Fix #616/#633: `pipeline-override.sh` finds itself through a symlink and words the blank
  refusal exactly.** A relative symlink target is joined to the link's physical directory. The
  refusal for a blank `decided-by` or `reason` now reads "only white space, NBSP, Unicode spaces,
  listed zero-width characters or bidi marks"; the set of values refused is unchanged. Adopter
  action: none.
- **Fix #610/#627: a round capture cut off before its status warns or skips, not reads as
  empty.** `review-rounds.sh` (warns, prints no count) and
  `skills/pre-merge-review/finding-carryforward-gate.sh` (skips) now read the exit status of the
  `gh api` capture and of the round reader through a completion sentinel; a capture that ends
  without it is no longer counted as zero rounds. A failed `gh` and a genuinely empty result
  behave as before. In `lib/review-rounds.sh` a done marker on an indented (four spaces or tab)
  line no longer counts as a round. `review-rounds.sh` usage says the repository comes from the
  working directory. Adopter action: none.
- **Fix #614/#631: `adapters/codex/permission-baseline.md` states its mark rule.** Each snippet
  key needs its own mark, or a table header whose comment says it covers its nested keys; such a
  header uses `[A]`, never `[V]`. Wording only here; this repo's S380 test enforces it. Adopter
  action: none.

## v0.5.0 — Faster CI, context-clear hint after merge to main (Claude Code and Codex), script to deliberately waive workflow stages (2026-10-26)

- **#575: this repo's root `AGENTS.md` block is generated, not hand-kept.** The managed block in the
  root `AGENTS.md` is now generated from the rendered Codex payload and drift-checked by
  `check-workflow-adapters.sh` (part of `./check` and CI). It gained the Abbreviated workflow bullet it
  had been missing, and generation and Codex adoption share `lib/managed_blocks.py`. Adopter action:
  none from #575 itself, since nothing under `adapters/` changed; for the Codex rerun see the
  #500/#561 entry below. No new CHANGES/adoption question.

- **#500/#561: a reminder after merges into main.** Claude's synchronous Bash
  PostToolUse hook prints "Merged to main. Type /clear before the next work item;
  if you are tagging a release, tag it first." after every confirmed merge into
  `main` (release heads included) and does not stop the session; #561 removed the
  stop that #500 introduced before any release shipped it. Tag commands are not
  detected and merges into release branches give no reminder. Codex CLI/desktop
  give the same reminder through instructions, without runtime hook enforcement.
  Workflow step 5 is now `gh pr merge <n> --squash --delete-branch`; the rules
  that each merge runs in a separate tool call with nothing but the final result
  after it are dropped. Claude follows the settings source link; rerun
  `adopt.sh --runtime codex <project>` and start a fresh session for Codex's
  managed block. Context reset remains human: Claude `/clear`, CLI `/clear` or
  `/new`, desktop New chat. No new CHANGES/adoption question. Script coverage, the
  historical Codex observations and live runtime gaps are recorded in
  `docs/completion-runtime-evidence.md`.

- **#505: the SessionStart hook creates missing skill links.** `pending-changes.sh` now calls
  `lib/skill-links.sh` (A45), which links skills the checkout has and an adopted project lacks, create-only
  and only into a gitignored `.claude/skills/`; it never overwrites or removes a path, and prints a
  `Created skill link:` line plus a note that new links may only be visible from the next session. What it
  leaves alone is still warned about, and `adopt.sh` stays the owner of refresh and cleanup. S9 rewritten,
  S347-S354 added. Ships through the symlinked checkout; no adoption question, no `CHANGES.md` entry.
- **Fix #453: the carry-forward gate counts a slug as mentioned only on an exact whole-token match.**
  `finding-carryforward-gate.sh` no longer lets `finding:abc` clear a dropped `ab`; a slug is the maximal
  non-whitespace run after `finding:`. New S305 (`test/cases/s305_carryforward_slug_exact.sh`); F28 and A37 state the rule.
- **Fix #467: warning-visibility wording after #430 acceptance.** `ARCHITECTURE.md` (A34), `CHANGES.md`,
  `PRD.md` and `model-record-gate.sh` state that the merge-guard warning was seen in the stream transcript
  only and did not reach the agent as command output in the #430 AC3 run. Text only; no behavior changed.
- **Fix #477: S286 arm 5 no longer claims a bare `git grep` of the version token hits only two
  files.** `TEST-SCENARIOS.md` states the arm's scope as a property and gives a path-scoped command
  (excluding `TEST-SCENARIOS.md` and `test/`, which quote the token as data) with a "verified at"
  commit. Text only; no test changed.
- **Fix #472: S250 amendment text corrected.** `TEST-SCENARIOS.md` ("Issue #470 amendment"): arm
  (7) states one expectation (`R:1:$T1:comment`, `R:2:$T1:review`, no `P` row), and the kill table
  credits the caller-side-filter mutant to amendment arms 1-5, not a nonexistent S287 "arm B'". Text
  only; no test changed.
- **#488: trivial low review findings are now fixed in the PR.** The orchestrator's low-severity row
  and the new `Fix cost` field in `skills/role-contracts/SKILL.md` replace "file every low as an
  issue" (#415 decision 1): a `trivial` low is fixed in the PR (one trivial-fix commit per PR), any
  other low is deferred. Arrives with `ORCHESTRATOR.md`; no choice to make, so no `CHANGES.md`
  entry.
- **Fix #473: S287 shellcheck SC2154 warnings cleared.** `test/cases/s287_issue_review_is_no_pr_round.sh`
  initialises `rr_out` and `rr_status` after `rr_setup` (non-zero status, so an unset one fails).
  No assertion changed.
- **Fix #468: trailing whitespace removed from three test files.**
  `test/cases/s276_collector_unread_latest_authority.sh` (trailing space, line 65) and
  `test/fixtures/ce-review-helpers.sh`, `test/fixtures/role-label-fake-gh.sh` (extra blank line at
  EOF). No behavior change. Recurrence guard: #484.
- **Fix #478: Windows not supported yet, recorded.** `README.md` (limits list: use WSL) and
  `PRD.md` ("Out of scope": decision and how to support it later).
- **Fix #479: "SDG" defined as talk-only shorthand, recorded.** `README.md` (one line after the
  version paragraph: SDG means this repository and workflow; an adopted project's installed copy is
  the "adopted copy"; nothing is renamed).
- **Fix #552: the completion hook treats `$`-expansion targets as uncertain.** A `$` in the PR target or the
  `--repo`/`-R` value (`$PR`, `${PR}`, `$1`, `--repo "$REPO"`, however quoted) now gives no reminder and no
  `gh` lookup; literal targets and a `$` elsewhere in the command are unchanged. S360 and A46 state the rule.
  The vestigial `if True:` around `fallback()` in `test/completion-hook.py` is removed.
- **Fix #563: `check` skips the redundant shellcheck in the nested suite runs.** Step 5 runs
  `test/run.sh` with `CHECK_SKIP_SHELLCHECK=1`, so the nested `check --no-tests` calls inside the
  suite no longer re-shellcheck the whole tree (warn-only); the outer pass already shellchecks the
  real tree once. S375 states the rule.
- **#562: wait-for-ci.sh derives its timing from real CI durations.** It takes the median of the last 10 successful runs of the CI workflow (WAIT_FOR_CI_WORKFLOW overrides the name), waits about 85% of it before the first check and polls at about 5% (never less often than every 30s); fewer than 3 runs or an unreadable history falls back to 300s / 60s and says so; WAIT_FOR_CI_INITIAL_WAIT / WAIT_FOR_CI_POLL_INTERVAL still win; exit-code behavior is unchanged. WORKFLOW.md step 3 no longer states a CI duration. Adopted projects get the new script by re-running adopt.sh (copies, not symlinks).
- **#564: `pipeline-override.sh` posts the pipeline-override record.** It validates the human's words
  (refusing `"`, `<`, `>`, control bytes and over-long values instead of editing them), posts one record
  line per `--scope` as one comment on the issue, and reads it back through the gate's reader first.
  The named short track `abbreviated workflow` is skip Planning plus Test. OR34 now says to post the
  override before the first commit or PR; the reminder is text only, hooks and gates are unchanged.
- **#566: `wip/multi-runtime-orchestration/` is tracked.** The 16 files of the preparation for #513
  (Product report, Architect report and review, `DECISIONS.md`, and `issues/` with the epic text and
  work items W0-W10) are added byte-for-byte; nothing else changed. They were an untracked folder in
  one clone, and `README.md` says `wip/<slug>/` thinking is kept as a record. Adopters need to do
  nothing. No new CHANGES/adoption question.
- **#578 (with #570 and #577; the small items of #573): test and text hardening before #513.** Two PRs.
  PR-A (#579): `test/cases/s363_completion_evidence.sh` now fails, naming the step, when its mutator
  aborts, so R3 can no longer pass vacuously on the historical record (#570); the `check` header and
  skip message name the nested suite run as well as `check-commit`, and the `test/run.sh` comment states
  why the worker cap stays 4 instead of citing the closed #218 as outstanding (#573 stays open for the
  macOS critical path and shellcheck growth). PR-B (#580): `pipeline-override.sh` now refuses invalid
  UTF-8 (naming the field), counts a reason of only Unicode spaces or invisible characters as blank,
  resolves a symlinked script to find its lib and exits 3 when `lib/markdown.sh` is missing; its bidi
  wording now says "a bidi embedding, override or isolate control (U+202A-U+202E, U+2066-U+2069)", with the
  accepted list unchanged and all four range edges pinned (S376); S378 arms check the cause, not just a
  red result; the S377 entry says "contains"; `PRD.md` names the short-track exception to "no phase
  skipping". `--help` now lists every refusal class, and OR34 and the Abbreviated workflow paragraph
  point to `pipeline-override.sh --help` instead of a partial list (#577). The behavior stamp
  `test/behavior/orchestrator-diff.stamp` is regenerated. Ships through the symlinked checkout; adopters
  need to do nothing. No new CHANGES/adoption question.

## v0.4.0 — process improvements (epic #408) (2026-10-13)

- **Epic #408: process improvements from the meta review of epic #369.** Summary of what ships
  (details in the bullets below and in `CHANGES.md`): fresh Reviewers for every Review round and a finding-class loop-back rule
  with an override flow; an orchestrator decision table with one-time pushback and Architect risk notes;
  macOS CI running the full suite; shared Markdown handling in one library; effort removal from the
  marker pipeline; a v2 reader/emitter for review records with migrated callers and old-parser
  removal. #430 is the acceptance evidence (adopter corpus check and scratch-repository dry run)
  and #420 is the documentation closure; both come after the code items. This work ships
  as v0.4.0 (tag v0.4.0, 2026-10-13).

- **Fix #470: an issue comment is never a PR Review round.** `rr_rounds` treats source `issue` as
  Planning-only (A37c): an issue body with a Review record gives no row and spends no round number,
  so `review-rounds.sh <pr> <issue>` and the carry-forward gate count the same PR rounds. Found on
  release PR #469 (the holistic Review is an issue comment). Pinned by S250 (new arms) and S287.

- **Fix #414: every Review round is a fresh Reviewer.** The rule is written in the Reviewer
  contract, `ORCHESTRATOR.md` and `pre-merge-review`: a round is a new dispatch, never a resumed
  or continued agent, and its brief is built from the artifacts (diff, issue, previous findings).
- **Fix #410: finding-class loop-back.** A Reviewer names the defect and its class, never the fix;
  a design-class defect goes to the Architect, then QA, then the Developer; two consecutive rounds
  with a medium-or-worse finding on one PR force an Architect redesign step. A read-only
  `review-rounds.sh` shows the rounds.
- **Fix #415: bounded orchestrator decisions and the override record.** `ORCHESTRATOR.md` gains a
  decision table of choices the orchestrator settles by rule (never merges into `main`, the version,
  spec-touching or outward-facing decisions, or a waiver of a contract rule), logged on the issue.
  When the maintainer does not accept a recommendation, the recommending role pushes back once before the decision is
  recorded; an overrule gets an Architect risk note.
- **Fix #422: macOS CI.** A separate `macos-latest` workflow runs the full suite under the macOS
  platform tools (BWK awk, BSD grep, bash 3.2); the suite fails if the tool identity or a UTF-8 locale
  is not as expected.
- **Fix #423: shared Markdown handling.** `live_text` and `md_strip_fences` have one definition in
  `lib/markdown.sh`, in the C locale, with visible failure in every caller and two CommonMark fence fixes.
- **Fix #424: effort removal.** Effort is no longer recorded or checked; the emitter accepts `--effort`, ignores it and prints a warning for one release, and the flag is to be removed in the next release.
- **Fix #425: record v2 reader and emitter.** One strict whole-line reader in `lib/model-record.sh`; the emitter checks its own output through it and refuses more kinds of unsafe values.
- **Fix #426: one definition of a Review round.** `rr_rounds` is read by every script; the carry-forward gate now reads PR comments and reviews over REST and compares every round with the one before it.
- **Fix #427: the gate and merge guard on record v2.** Near-misses are named, quoted records count as nothing, and an unchecked run prints a `role-play-unchecked` line instead of passing silently.
- **Fix #428: `role-label-staleness.sh` on record v2.** One cached scan per bundle; a candidate without a model is a near-miss and gives `indeterminate`.
- **Fix #429: `compliance-evidence.sh` on record v2, and old-parser removal.** The old marker parser is deleted, and a one-definition lint keeps record handling inside `lib/`; migrated callers are all on the v2 reader.
- **Not in this release or not separate.** #409 (caveman style by default) is deferred to a later release; #455 (Codex support) is outside this release and paused until #408 merges into `main`. Absorbed work: #400 and #421 are carried by #427 and #426, #413 by #424, and #404 items 1-5 by the redesign slices (item 6 is excluded and not complete); #400, #413 and #421 are absorbed, not separate features, and their own issues are reconciled separately.
- **Compatibility and limits (#408).**
  Adopters re-confirm three questions in `CHANGES.md`:
  `quality-review-before-merge` moves from meaning version 3 to meaning version 4 (the floor is on the model alone),
  `process-model-choice` is first versioned at meaning version 2 (effort is no longer recorded),
  and `process-multi-agent-roles` is first versioned at meaning version 2 (stricter merge guard).
  Only a record on its own line in column 0 counts; named near-misses are context and a newer candidate decides over an older one; an invalid override is refused, and the remedies are the emitter, a corrected record, or a valid override.
  Accepted reader limits, named in the `lib/markdown.sh` header: nested list prefixes, list items inside a blockquote and tab expansion beyond the stated rule are not handled; `continuation-line-list-fence` (#445) can read a marker as live after a column-0 closer that GitHub renders inside the list item; `ordered-item-after-paragraph` (#446) can read a marker as live where GitHub renders it quoted. The one-definition lint is a bounded shell syntax check: variable indirection, generated code and other shell forms can evade it, and the shared reader is not CommonMark in full.
  `--effort` is accepted and ignored with a warning; the same model at lower effort meets the floor and nothing flags it, and a different model's capability cannot be verified from artifacts.
  Fail-open paths (no `gh`, no network) are not a successful check, and artifact checks do not prove live behavior.
  In the #430 adopter check, scratch #5 and #14 changed from non-blocking model warnings under v0.3.0 to blocking missing stages under the release gate; scratch #10 was non-blocking under both gates and produced no release-gate output. The scan covered the repositories readable to the maintainer; adopters in repositories the maintainer cannot read remain unverified, and the check shares the reader's blind spots. In the AC3 run, the unchecked warning appeared in the hook transcript but did not reach the agent as command output. The fake `gh` suppressed the attempted merge, leaving scratch #10 open.

## v0.3.0 — adoptable, opt-in multi-agent workflow (2026-10-04)

- **Epic #369: the multi-agent workflow is adoptable, and applies itself in opted-in projects.**
  Summary of what ships (details in the two entries below and in `CHANGES.md`): `role-contracts`
  moved from `wip/` to `skills/` (#369), so `adopt.sh` symlinks it; the opt-in `CHANGES.md` question
  `process-multi-agent-roles` (`Default: question`, never seeded); automatic activation through
  `session-context.sh` printing `ORCHESTRATOR.md` in opted-in projects, and the merge guard
  refusing a role-played run there (#371); the Review model rule (at least as capable as
  Implementation, effort compared when the model is the same) with a recorded `floor-basis`, and
  the shared marker parser `lib/model-record.sh` (#392); the required `Reaches session:` field on
  every `CHANGES.md` entry. Still open: the behavioural acceptance criteria of #371 (does a live
  session actually start the pipeline, ignore non-work-items, stop and ask when it cannot
  dispatch, resume mid-pipeline) can only be confirmed by a human dry run in a real opted-in
  project; no script here can observe them.

- **Issue-label convention (#398).** Every issue carries three independent labels: a type
  (`bug`, `documentation`, `enhancement`, or `process`), a status (`status:backlog`,
  `status:in-progress`, `status:blocked`) and a role (`role:product` through `role:reviewer`, the
  multi-agent phase currently active). Status and role are maintained by hand by the orchestrator;
  `role-label-staleness.sh` only flags a role label that lags the evidence. Documented in
  `WORKFLOW.md`, which adopted projects load through the `CLAUDE.md` symlink; there is no
  `CHANGES.md` question and no `adopt.sh` offer for it.

- **Fix #402: markers are produced by one command, never typed.** `marker_emit` in
  `lib/model-record.sh` and its wrapper `skills/pre-merge-review/model-record-emit.sh --stage
  --model --effort [--floor-basis]` print the one valid `model-record` line, checked by parsing it
  back, or nothing (exit 2). `ORCHESTRATOR.md` hands each role that command with `--stage` and
  `--effort` filled in; the role adds its own model id and pastes the output as the first line of
  its report. `model-record-gate.sh` now reports, for the latest marker of each of the five
  stages, an unquoted, empty or missing `model` or `effort`, and a malformed marker of any stage
  (a hand-typed `stage="Planning"` included). The marker grammar is written down only in
  `model-choice`. Findings stay `model-record:`, never `role-played:`; the merge guard is unchanged.
- **Fix #392: Review must be at least as capable as Implementation, not a different model.**
  Review's model and effort, taken together, must clear Implementation's, the cheapest
  combination that does; a different model is no longer required and `same-model-exception`
  is retired (ignored by every script). Every Review `model-record` marker now carries
  `floor-basis="<one sentence>"` on why; `model-record-gate.sh` flags a same-model Review at
  lower effort and a missing `floor-basis` (non-blocking, never `role-played: `), and
  `compliance-evidence.sh` gate 2 reports different models as `unverifiable-from-artifacts`
  and compares effort for the same model. Shared parsing moved to `lib/model-record.sh`.
  `ORCHESTRATOR.md` has the orchestrator assess each stage's floor (#396). `CHANGES.md`
  `quality-review-before-merge` is now meaning version 3: adopters that answered yes are
  re-surfaced to re-confirm. What the `floor-basis` says, and which of two different models
  is more capable, stays the Reviewer's judgment.

- **Fix #371: sessions in opted-in projects apply the multi-agent pipeline automatically.**
  In a project whose `WORKFLOW-ADOPTION.md` answers `process-multi-agent-roles` yes (this
  repo now included), a new `SessionStart` command runs `session-context.sh`, which prints the
  `role-contracts` skill's new `ORCHESTRATOR.md` (the single home of the run rules: work item
  definition, stage table, fresh non-fork dispatch, human override record, stop-and-ask,
  resume) into every session; a no or unanswered row prints nothing. It also warns when the
  project's `CLAUDE.md` is no longer the link to `WORKFLOW.md`. `model-record-gate.sh` flags a
  role-played run (several stages' markers in one text, or a stage missing) with a
  `role-played: ` line, opted-in projects only, unless a valid `pipeline-override` record is
  present; the merge guard refuses `gh pr merge` on it (opted-in projects only, fail-open
  without `gh`/network). One shared `answered_yes` rule in `lib/changes.sh` replaces
  `adopt.sh`'s hard-coded helper. Every `CHANGES.md` entry now carries a required
  `Reaches session:` field (vocabulary in the `CHANGES.md` preamble), checked by `./check`.
  `model-choice` no longer says one session doing every stage is fine regardless of the row.
  Adopted projects get all of this through the existing symlinks; the behaviour itself
  (whether a session follows the rules it is given) needs a human dry run.

- **Multi-agent workflow is adoptable, opt-in** (#369, PR #385): `role-contracts` moved
  from `wip/` to `skills/`, so `adopt.sh` installs it, and was rewritten to be self-contained
  (installed skill names instead of `vendor/` paths, a "Running the pipeline" stage/label
  table, the decision-maker named by role). New `CHANGES.md` entry `process-multi-agent-roles`
  (default `question`, applies always): every adopted project is asked it at its next session.
  The three evidence scripts are offered by path from the clone
  (`$SPEC_DRIVEN_GUARDRAILS_DIR/<script>`, run from the adopted project's checkout); they are
  not installed. `pre-merge-review` now runs `classify-review-depth.sh` by that path too: it
  said `./classify-review-depth.sh`, which no adopted project has. README no longer says the
  pipeline is not adoptable. Automatic activation followed in #371 (above).

## v0.2.1 — release-branch workflow and commit-time check (2026-10-03)

- **Epic #370: formalize the release-branch workflow.** Issue #309's informal
  precedent (one real exercise: `release/295-multi-agent-workflow-v1` →
  v0.2.0) is now a real, adoptable mechanism. New `skills/release-branch-workflow/SKILL.md`
  (#372): when to open a release branch (a recorded Product+Architect judgment
  call, no numeric threshold, either at design time or promoted mid-flight),
  membership freeze at creation time, work-item merges on the executing
  session's own judgment once CI-green + tests-pass, a mandatory always-thorough
  QA+Reviewer holistic review before the maintainer's merge decision, and a
  version-bump proposal folded into that same confirmation. Adoptable from day
  one — symlinked like every other skill, a new `CHANGES.md` question
  (`release-branch-workflow`) and `WORKFLOW-ADOPTION.md` row. `hooks/git-guardrails`
  fix (#373): `check_stray_closes_guard` now treats any already-closed issue
  as never-stray regardless of base branch — the exact friction hit merging
  PR #368 (34 already-closed issues flagged stray, forcing a classifier-blocked
  escape hatch) — and documents, alongside the skill, that GitHub's own
  auto-close-on-merge doesn't fire for a non-default-branch-base PR (closing
  such an issue is the merger's own responsibility). Documentation (#374):
  README.md's release-branch section now points at the skill as source of
  truth and states the mechanism is adoptable; `WORKFLOW.md` (symlinked as
  `CLAUDE.md` into every adopted project) gained a pointer and a clarification
  that the merge-confirmation requirement is specifically for a `main`-bound
  merge.

- **Fix #378: `pre-commit` no longer runs the full `./check`.** It runs the project's declared `check-commit` within a 30 s budget: a static failure blocks, a timeout (TERM, 2 s grace, then KILL to the whole process group) warns, a non-integer `COMMIT_CHECK_BUDGET` is rejected, and the test suite never runs at commit time. A project without `check-commit` gets one warning line, and the full `./check` runs in CI as before. Adopters with a `check`: see `CHANGES.md` `ci-commit-check`.

- **Fix #377: `./check` and the test suite are isolated from git's repo-local environment.**
  git exports `GIT_DIR`, `GIT_INDEX_FILE`, `GIT_PREFIX` and similar variables to hooks; a
  `./check` that ran fixture git commands from the `pre-commit` hook acted on the real repo
  (moved branches, added tags, set `core.bare=true`, rewrote the index of a partial commit).
  `hooks/pre-commit` now clears git's repo-local variables (`lib/git-env.sh`) for the
  `./check` child only, and skips `./check` with a warning if that library is missing;
  `test/lib.sh` clears them on load and `sandbox_guard` refuses if one is set again. Adopted
  projects get this with no action of their own, through the existing `pre-commit` symlink
  (not a project that kept its own pre-existing hook). Accepted cost: a `./check` that
  inspects *staged* content during a partial or `-a` commit now sees the real index, not
  git's temporary one. No `CHANGES.md` entry: there is no choice to make (ARCHITECTURE.md
  A20).

## v0.2.0 — multi-agent development workflow (2026-10-01)

Epic [#295](https://github.com/TiesL/spec-driven-guardrails/issues/295): the multi-agent
development workflow (epic #65's design, accepted 2026-09-21) becomes **executable** — real
scripts and role contracts a fresh session can actually run, not prose an orchestrator
hand-derives from a design document each time. A MINOR bump from `v0.1.0`, not a MAJOR one:
deliberately not `v1.0.0`/`v2.0.0` — the latter would collide with epic #307's own internal
name ("multi-agent workflow v2," the next round of improvements this release's own dogfooding
already surfaced).

### What shipped

- **Compliance-evidence collector** (`compliance-evidence.sh`, W1) — given a PR, renders the
  OQ9 gate/status/evidence table from pre-existing artifacts (model-record markers,
  `pre-merge-review` markers, CI, PR↔issue links). Read-only, no posting, no judgment.
- **Role-contracts skill** (`role-contracts/SKILL.md`, W2) — the five role contracts (Product,
  Architect, QA, Fullstack Developer, Reviewer) as a real, quotable skill: per-role write/action
  scope (A4), floor-or-ceiling input scope (A8), Reviewer's security-trigger table. Supersedes
  the earlier `ROLE-DESCRIPTIONS.md` prose file.
- **Role-label staleness detector** (`role-label-staleness.sh`, W3) — catches a `role:<name>`
  GitHub label that's fallen behind the latest evidenced pipeline stage.
- **Review-depth classifier** (`classify-review-depth.sh`, W4/#328) — decides `quick` vs.
  `thorough` review for a PR, reusing Reviewer's existing six-category security-trigger list;
  `thorough` dispatches Reviewer plus a fixed 2 independent lens-Adapters. The first work item
  this epic ran through the complete five-role pipeline end to end (Product → Architect → QA →
  Fullstack Developer → Reviewer, two review rounds) — the run that resolved OQ11 (below).
- **OQ11 resolved** (issue #294): the multi-agent workflow has now run end-to-end on a real
  work item, with genuine, independently-verified findings surfaced and fixed at every stage.
  Target release: this one.

### BMad Method comparison (methodology credit)

A co-thinking session (issue #324) compared this repo against the
[BMad Method](https://docs.bmad-method.org/) — not adopted wholesale, but directly responsible
for several mechanisms in this release: the `--force-thorough` override and fixed lens-Adapter
count on the review-depth classifier (candidate 2.4), the `adversarial-review` pattern for
co-thinking sessions (candidate 2.5), "built" vs. "done" vocabulary (candidate 2.6), severity
and disposition fields on the finding format (candidates 2.2/2.7), and the halt-preservation
patch-artifact pattern, A12 (candidate 2.8). Explicit non-adoptions are recorded too (BMad's
single-agent build model, standing reviewer personas, `tickets.toml` tracking) — see
`wip/bmad-method-comparison/` for the full reports and decisions.

### Defects found and fixed while dogfooding this epic's own construction

Real correctness gaps, not hypothetical — each found by running the mechanism live, not by
reading the source: a marker merely quoted in prose faking real compliance evidence (#308); a
mawk-specific regex panic silently producing wrong verdicts, not just a crash (#319); GraphQL
`gh` calls blocking entirely from inside a Claude Code session, and separately being blind to
every non-default-branch PR — fixed across four scripts (#318/#320/#323) plus a fifth,
`hooks/git-guardrails`'s own merge guard (#355), found only in this release's own pre-merge
holistic audit. The Reviewer role now posts its own `pre-merge-review:done` marker on approval
(#357), closing a redundant-review-pass gap the pipeline's own dogfooding surfaced.

### Known, deliberately deferred

Filed as debt, not blocking this release: `compliance-evidence.sh`'s test-fixture diversity
(#300), a residual false-`evidenced` edge case in the same script (#338), the same
quoted-marker-as-evidence defect class in two more scripts (#310), a non-deterministic
conflict-message ordering (#304's AC1), shared boilerplate across three scripts with no
common lib (#356), and `finding-carryforward-gate.sh`'s own quoted-string false-positive
(#347). All tracked under epic #307 (v2 backlog).

**Versioning (decided 2026-09-29, issue #348):** releases from this point on are tagged with
[Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`), a genuinely new convention
— the two named-slug tags below (`personal-workflow-to-shareable-product`,
`from-md-to-mechanism`) predate it and were never treated as a numbered release scheme.
Starting deliberately at `v0.1.0`, not `v1.0.0`: SemVer's own `0.y.z` range means "initial
development, anything may change," which is honest about where this project actually is
rather than presumptuous about a stability promise it hasn't made. `1.0.0` is a future,
deliberate decision, not something to back into by accident. Each named-slug era below gets
folded into whichever numbered release first covers it once this scheme starts; older
entries keep their original slug names as the historical record they already are.

## v0.1.0 — 2026-09-29

Everything on `main` up to this point, retroactively version-tagged as the starting line for
SemVer going forward — not a new epic of its own, but the first point this repo commits to a
numbered release identity. Encompasses both prior named releases below in full, plus
everything since `personal-workflow-to-shareable-product` (2026-09-13):

- **Full Dutch→English translation completed** (W40-W43, issues #118-#207): every script,
  skill, hook, test file, and identifier this repo's own code touches — not just prose. What
  `personal-workflow-to-shareable-product`'s decision 3 scoped (layers A and B) is now fully
  executed, not just decided.
- **This repo adopts its own workflow** (#102): the self-adoption exception that used to
  exclude `spec-driven-guardrails` itself from `adopt.sh` is gone — this repo now follows the
  same rules it enforces on adopted projects.
- **Traceability hardened**: the 4th link (issue → acceptance-criteria structure, #251),
  drift guards between `check-traceability.sh` and `templates/` (#232), heading-correspondence
  enforcement between `test/cases/` and `TEST-SCENARIOS.md` (#273), and machine-readable
  model-record/finding-carryforward gates (#249) that make `pre-merge-review`'s own process
  mechanically checkable instead of resting on an agent remembering to follow it.
- **CI and commit-time enforcement tightened**: `./check` wired into `pre-commit`, blocking a
  bad commit before it lands (#269); `gitleaks` secret-scanning in `pre-push` with a CI
  backstop (#270); the merge guard extended to block a stray commit-level `Closes #N` the
  PR's own title/body doesn't share (#224); `wait-for-ci.sh` encoding the 5-minute-then-1-
  minute polling cadence as a script instead of a norm an agent has to remember (#279).
- **`model-choice` skill added** (#236): capability/cost-aware model selection guidance at
  every stage of a work item's pipeline, not just review.
- **Epic #65 (multi-agent development) begins as design work**: direction accepted, a
  co-thinking session on turning `spec-driven-guardrails` into a Claude Code plugin, and W1
  (the compliance-evidence collector, #296/#298) as the epic's first concrete artifact — still
  exploratory at this point (`wip/multi-agent-development/`, directional, explicitly marked
  **TBD**), not yet an executable, dogfooded pipeline. That's `v0.2.0`'s scope (issue #349),
  not this one's.

## personal-workflow-to-shareable-product — 2026-09-13

Epic [#52](https://github.com/TiesL/spec-driven-guardrails/issues/52): from
a workflow built for TiesL's own multi-machine use into something a stranger
could plausibly adopt — the rename to `spec-driven-guardrails`, the
provider-agnostic boundary (naming only), full translation to English, a
front page ordered for a non-technical reader first, and a tagged,
pinnable install path for a second user (W37, #79).

### Decided in W29 (#53)

Design session with TiesL, no code (AC3 of that work item) — four decisions
that steered this epic, each with its reasoning. Follow-up items that
anticipated this were updated: W31 (#55), W32 (#56), W33 (#57), W35 (#59),
and epic #52 itself.

**Revised after an independent second opinion** (a fresh model, with no
context from the design session itself, asked to critique purely the
content of the four decisions — not the writing). That review found a hard
naming collision and three substantiations that had the right outcome for
a weak reason. All four were adjusted as a result; decision 5 is new and
follows from a gap the review exposed.

#### 1. The name: `spec-driven-guardrails`

**Revised.** The original working title `agentic-SDD-workflow` turned out,
on external research, to be **GitHub's own Spec Kit's term** for its
methodology ("Agentic SDD"). For the audience that knows this field, that
name reads as a derivative of Spec Kit, not as something standalone — and
the field is already full of similar names anyway (`cc-sdd`,
`agentic-sdlc-spec-kit`, `specky`). For a release whose whole point is
shareability, that's not a detail.

`spec-driven-guardrails` — the previously considered and dropped
alternative — collides with nothing and puts the emphasis on what
distinguishes this project from an arbitrary SDD approach: **the
enforcement**, not yet another spec generator. It also avoids the
acronym that collided with decision 4's audience. Consistently lowercase
(no mixed casing) — it becomes a directory name, a repo URL, and the basis
of an environment variable, and mixed casing is a known source of
cross-platform trouble there.

#### 2. Provider-agnostic: level a — naming only

Of the three levels (a: name it, b: an adapter layer with one
implementation, c: build a second implementation alongside it), **a** was
chosen. The boundary between agent-independent and Claude-Code-specific
(see W31/#55) gets documented, not built as a contract.

**Substantiation revised.** The original reason ("a contract with no
second implementation stays an assumption") proves too much — by that
reasoning, no abstraction is ever justified before its second consumer.
The real reason is a rule-of-three: there's no second agent in sight and
no concrete requester, so a contract is speculative right now. The
strongest reason was already there, but in second place: epic #52's own
boundary ("no new functionality").

**The risk that *is* real:** after this release, the product presents
itself externally as neutral (new name, a front page for a non-technical
reader), while it's 100% tied to Claude Code — hooks, skills,
`.claude/settings.json`. That's not technical debt but promise debt, sold
to exactly the new reader. To make level a strong rather than merely
cheap, W31 (#55) gets two concrete steps added to it: a `check` test that
enforces the boundary (not just describes it), and a one-time measurement
of what actually still works without Claude Code.

The existing technical-debt row ("Skills bind this repo to Claude Code")
isn't closed by this decision — that only happens once W31 delivers the
boundary table and the two steps above, and then not as "resolved" but as
"deliberately bounded, with a concrete trigger to go further (level b or
c)".

#### 3. Translation scope: A + B, via a criterion — not via a list

That this repo itself — documentation, hook messages, test names,
comments — becomes English isn't in question; that's W33 (#57)'s main
work. What this decision is actually about: which pieces of that
translation move along in the four Dutch adopted projects, where they
aren't translated themselves.

**Revised: the criterion replaces the enumeration.** The original list
(two items: entry IDs and `**Dekt:**`/`AC<n>`) turned out, on closer
inspection, to be incomplete — the review independently found at least
five machine-matched Dutch tokens missing from it (the filename
`WORKFLOW-ADOPTIE.md` itself, the `ja`/`nee` answer values, the "requires
substantiation" stamp, the `.gitignore`-managed block marker, and the
issue templates that get refreshed on every `adopt.sh` run anyway). A
hand-maintained list has exactly the failure mode this decision says it's
fighting: something gets missed and quietly falls through.

The underlying, actually durable criterion:

> **Migrates along: every literal string that a script from this repo
> matches in a file of another repo.**

That's layer **A** (physically shared files — symlinks: `CLAUDE.md`,
`WORKFLOW.md`, `skills/*/SKILL.md`, `session-hooks.json`) plus layer **B**
(shared vocabulary that sits as a loose token in someone else's file, and
that a script from this repo reads back). W33 (#57) generates the full
inventory of layer B by searching the scripts themselves for what they
match in other files, instead of trying to keep the list here complete by
hand.

Explicitly out of scope stays a third layer, **C — scaffolded document
headings and script output** (e.g. `check-traceability.sh`'s own messages
*inside* the four projects) that, after scaffolding, have become locally
owned by those projects, and that no script from this repo reads back.
That doesn't migrate along. Newly scaffolded copies, for future projects,
are English — the source templates in `templates/` are part of this repo
and so do migrate.

Considered and not chosen: backward-compatible parsers (e.g. letting both
`Dekt:` and `Covers:` work, with a transition warning) instead of a single
migration. That would avoid the cross-repo mutation, but wasn't chosen
because it keeps the dual-language period open-ended — exactly what this
repo elsewhere (see R9, the baseline) tries to prevent.

#### 4. Front page: which question gets answered first — not which reader is primary

**Revised.** "The functional reader is primary" turned out to have two
gaps: the original substantiation ("the developer finds their way via
`WORKFLOW.md`") is insider logic — that file is agent-instruction text,
not an installation manual, and so no guide for a genuine outsider. More
importantly: the functional reader can't take the first installation step
(cloning, setting an environment variable, running a bash script, having
Claude Code) themselves anyway — a front page optimized for someone who
can't act on it converts nothing.

The question therefore isn't "which reader is primary," but **which
question gets answered first**: functional framing above the fold (what
problem, for whom, what does it cost — business analysts, product owners,
and product managers read that first), followed by a self-contained
developer section that's complete on its own for installing, with no need
to have read the rest. W35 (#59) gets an extra acceptance criterion for
this: a developer who never saw the repo installs it using only
`README.md`.

#### 5. Installation and update model: a tagged, pinnable release

**New, from the second opinion.** None of the four original decisions
answered what "installing" means for someone who isn't TiesL. The current
model — a loose checkout, an environment variable, `adopt.sh` — is a model
for one person on multiple machines, not for a consumer who doesn't want
to follow main. This document previously explicitly excluded "a pinnable
version for consumers" (see "Out of scope" above, and F15's "a tag is a
human reference point, not a pinnable version" — both updated with a
reference here), which contradicted this release's own promise
(shareability).

Decided: consumers pin a **tagged release** (building on W22/#35's
existing tag/CHANGELOG mechanism from epic #11 — F15 correctly described
that mechanism for TiesL's own live-via-symlink usage; W37 builds a second,
pinnable path on top of it, not a replacement); the loose-checkout-plus-
env-var model continues to exist alongside it for TiesL's own multi-machine
usage. Worked out as a new work item: **W37 (#79)**.

Also decided: `CHANGES.md` is read as **product defaults**, not as TiesL's
personal preference register. Every entry thereby implicitly gets a
defensible default for a new adopter; TiesL's own answers in the four
existing projects remain as a worked example, not as a prescription. Also
worked out in W37 (#79) — that text in `CHANGES.md`'s intro changes along
with it.

## from-md-to-mechanism — 2026-09-06

Epic [#11](https://github.com/TiesL/claude-workflow/issues/11): de conventies
van dit repo verplaatsen van proza (tekst die onthouden moet worden) naar
mechanisme (hooks, scripts, `check`, skills), overal waar handhaving mogelijk
is. Aanleiding: over vier projecten en 27 gemergede PR's verwees **nul** PR's
naar een issue, had **nul** een kwaliteitsreview, en was
`quality-review-before-merge` door geen enkel project ooit beantwoord — terwijl
`WORKFLOW.md` dat allemaal al voorschreef.

### Herkomst en volgordebesluiten

Dit epic verving drie eerder los aangemaakte epics —
[#7](https://github.com/TiesL/claude-workflow/issues/7),
[#8](https://github.com/TiesL/claude-workflow/issues/8),
[#9](https://github.com/TiesL/claude-workflow/issues/9) — nadat de
kwaliteitsreview op PR #6 vier structurele problemen (→ #7) en een
traceability-gat (→ #8) blootlegde; #9 kwam later, vanuit een vergelijking met
`mattpocock/skills`.

**Overrulen van de "één echt work item end-to-end"-blokkade.** #7 en #8 waren
daarop geblokkeerd; de beste kandidaat (tennis-admin PR #5) haalde het niet —
issue vooraan, review in het midden en acceptatietest vóór de merge ontbraken
alle drie. TiesL overrulede de blokkade met twee mitigaties: de veldformaten
uit #8 eerst samen doornemen (W17, menselijke review in plaats van het
ontbrekende praktijkbewijs), en de nulmeting vastleggen als uitvoerbare tests
vóór er iets verandert (W1-W3) — refactoren tegen aannames is precies wat de
blokkade moest voorkomen, tests waren het alternatieve vangnet.

**De afgesproken volgorde (a)-(b)-(c)-(d) stond op één plek** — de body van
#8 — en is nooit op GitHub bediscussieerd: #7 verwijst alleen naar "de
discussie in #6", en PR #6 zelf heeft precies één comment, nul reviews, nul
inline-opmerkingen, en noemt geen volgorde. Het gesprek liep in een
chatsessie. De wél opgeschreven rationales bleken smaller dan de volgorde die
eruit werd afgeleid: "refactoren tegen een ongebruikte workflow refactort
tegen aannames" raakte de skills-migratie en de veldformaten, niet het
dedupliceren van een `case` of het uitvoerbaar maken van tests — die waren
intern en toetsbaar zonder praktijkbewijs.

**Volgorde in fasen** (werkitem-ID's `W<n>` zijn de schakel naar de
GitHub-issues van destijds):

- **Fase 0 — Fundament, geen gedragsverandering** (W1 testharnas + `check` +
  CI, W2 nulmeting-fixtures voor alle vier projecten, W3 R1-R4/R6/R9 als
  tests tegen ongewijzigde `main`, W16 blocking-edges in issue-templates,
  W12b documentatiecorrecties). W3 was de kern van de mitigatie: groen op
  ongewijzigde `main`, vóór er iets veranderde.
- **Fase 1 — Refactors, aantoonbaar gedragsbehoudend** (W4 gedeelde parser +
  predicaten, W5 nfr-register + generator, W6 changes-archief, W7
  onderbouwingssignaal, W10 git-guardrails-hook, W23 sessiestart-melding, W24
  `ci.yml` valideert PR's/`main`). W4 moest vóór alles wat een derde
  consument aan de duplicatie toevoegde; W5 haalde de duplicatie echt weg in
  plaats van hem te overbruggen. **W10 hoorde hier en niet later**: de
  hookconfiguratie is gesymlinkt en dus live na `git pull`, het guard-script
  arriveert via diezelfde pull en wordt gevonden via de bestaande
  `readlink`-keten — `adopt.sh` speelt geen rol. Het was bovendien de
  grootste directe veiligheidswinst van de release, dus hoorde alleen het
  testharnas (W1) hem te blokkeren.
- **Fase 2 — De structurele wijziging, hoogste risico** (W8 `adopt.sh`
  installeert skills + hooks, W9 `WORKFLOW.md` → kern + Wegwijzer). W8 vóór
  W9: installer-eerst-met-no-op was strikt veiliger dan een vroege puller die
  naar nog niet geïnstalleerde skills zou verwijzen.
- **Fase 3 — Skills en guards** (W13 `pre-merge-review`-scoping, W10b
  merge-guard, W14 `tdd-seams`, W15 `diagnose-bug`, W16b `CONTEXT.md`, W25
  push-na-commit, W26 git-hooks in het project).
- **Fase 4 — Traceability** (W17 ontwerpreview met TiesL, W18 `Dekt:`/`AC<n>`,
  W19 offline traceability-check, W19b CI-hard-slot, W20 PR-poort, W27 CI
  detecteert `main` buiten een PR).
- **Fase 5 — Release** (W21 PR-linkbacks herstellen, W22 dit `CHANGELOG.md` +
  tag + `README.md`).

**Uitbreiding na het doorlichten van de dekking.** W23-W27 stonden niet in de
oorspronkelijke opzet — ze kwamen er nadat, ná afronding van W10, bleek dat de
guard alleen dekt wat Claude zelf uitvoert, niet wat in een eigen terminal,
een IDE, of op een tweede machine gebeurt. Zie F17 in `PRD.md` voor de
blijvende specificatie van die dekking; deze vier werkitems zijn de
implementatie ervan. Ingevoegd op de plek waar hun afhankelijkheden ze
toelieten, niet achteraan: W23 en W24 hingen alleen van het testharnas af (W24
inhoudelijk van niets, maar rood-vóór-groen gold ook voor hem) en kwamen dus
in Fase 1; W25 en W26 hingen aan de guard zelf (W26 ook aan `adopt.sh`) en
volgden in Fase 3; W27 had het bijgewerkte CI-sjabloon nodig en landde in
Fase 4.

**Extra verificatieronde nodig bevonden voor:** W2 (een onherhaalbare
nulmeting als hij fout werd vastgelegd), W8 (schrijft in andermans repo's,
migreert een getrackte `.gitignore`), W9 (betekenisverlies dat `grep` niet
ziet), W10 en W10b (een vals positief blokkeert werk in élk project, en
bereikt ze zónder her-adoptie omdat de hookconfiguratie gesymlinkt is), en W26
(schrijft git-hooks in andermans repo's, en een te strenge hook blokkeert
daar élk commando, niet alleen dat van Claude).

**Vereiste actie na deze release, per project en per machine:**

- Draai `adopt.sh` opnieuw in elk geadopteerd project (`a2t-emails`,
  `tennis-admin`, `tennis-registration`, `tennis-invoicing`), op elke machine
  waarmee je eraan werkt — dat ververst de skill-symlinks en de nieuwe
  `CHANGES.md`-vragen verschijnen als openstaand. Sjablonen die al bestaan
  (`ci.yml`, `PRD.md`, …) worden **niet** overschreven; alleen wat nog
  ontbreekt wordt gescaffold, en de issue-templates worden altijd ververst.
- Draai `adopt.sh --user` één keer op elke machine waarmee je aan deze
  projecten werkt. Zonder die stap ontbreekt de user-level skill
  `adopt-workflow`, en verwijst de bijgewerkte `USER-CLAUDE.md` naar iets dat
  er niet is — precies in een nog niet-geadopteerd project, waar je het niet
  merkt.

**Belangrijkste toevoegingen:**

- Hooks: `git-guardrails` tegen destructieve git-commando's, en (W10b) de
  merge-guard op `gh pr merge` zonder review-marker.
- `check`: NFR-registerdrift, PR-linkbacks in `CHANGES.md`, en (per project,
  via `check-traceability.sh`) traceability-schakel 1.
- CI: een hard slot op "PR verwijst naar issue" (W19b).
- `pre-merge-review`: echte scoping in plaats van proza (W13), plus een
  PR-poort voor schakel 2 en 3 (W20).
- Negen skills, waaronder de nieuwe `tdd-seams` en `diagnose-bug` (W14, W15).
- `templates/CONTEXT.md`, een optioneel begrippenkader per project (W16b).
- De nulmeting-fixtures vriezen nu ook het `nfr/`-register in, niet alleen
  `CHANGES.md` (W28).

Volledig overzicht: de work items onder epic
[#11](https://github.com/TiesL/claude-workflow/issues/11).
