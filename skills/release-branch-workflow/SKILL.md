---
name: release-branch-workflow
description: >
  When and how to use a release branch between work-item branches and
  `main`: the trigger (a recorded Product+Architect judgment call, no
  numeric threshold), who may merge what into it, the current membership
  set, the mandatory holistic review before it can go to the project
  maintainer for the final merge decision, and the version-bump proposal
  that merge carries. Use this when an epic is being scoped, or when an
  in-flight epic turns out to need this tier partway through.
---

# Release-branch workflow

A release branch is an optional third tier between short-lived work-item branches
(`feature/<n>-...`/`fix/<n>-...`) and `main`, for an epic whose work items are
easier to land, review, and version together than one at a time. Most epics never
need one — a work item merges straight to `main` once it's reviewed and CI is
green. This skill is for the minority that do.

## When to open one

There is no numeric threshold (issue count, file count, or otherwise) — a fixed
number invites exactly the kind of per-epic second-guessing this project's own
review-depth classifier deliberately avoided for the same reason (see
`classify-review-depth.sh`'s own design notes). Instead: Product and Architect
make an explicit, recorded judgment call, written into the epic issue itself,
either —

- **at design time**, when the epic is first scoped and its own PRD/architecture
  work already shows multiple work items that belong together as one release, or
- **mid-flight**, when an epic that started as ordinary work items targeting
  `main` grows, partway through, into something that warrants the same
  treatment.

Either way, the call and its reasoning go on the epic issue, not just in an agent's
own working notes — a future reader (human or agent) should be able to see why a
release branch exists for this epic without reconstructing the decision.

## Opening a release branch

Branch name: `release/<epic-issue-number>-<kebab-case-slug>`, forked from the
current tip of `main` — same naming shape as `feature/`/`fix/`, one level up.

**Membership amendment — maintainer acceptance required.** The current
membership includes issues that gain the Epic field after branch opening.
The sole child signal is a live whole-line `**Epic:** #<epic>` field. Normalize
these fields and the epic's single `## Work items` checklist before the release
PR, reconciling both with the PRs merged into the release branch. Late Epic
fields count; labels alone do not establish membership. This replaces the
previous membership freeze. Historical closed children are not retroactively
normalized as part of this change.

**Mid-flight promotion**: if work-item PRs are already open against `main` when
the epic crosses into needing a release branch, retarget them —
`gh pr edit <pr> --base release/<n>-<slug>` — rather than letting some land on
`main` and others on the release branch. No rebase is needed; the release branch
forks from the same point those PRs already branched from.

## Merging into the release branch

Any role, or an orchestrating session on its own judgment, may merge a
work-item PR into the release branch once the CI verdict is green under
WORKFLOW.md, including any valid A83 local macOS replacement, and all tests
pass.

No separate human confirmation is required per work item here — this is
deliberately lower-ceremony than the release branch's own merge into `main`
(below). The existing merge guard (review marker + CI status) still applies the
same way it does for any other PR.

**Method.** An ordinary work-item PR merges into the release branch by squash
(`gh pr merge <pr> --squash`). The one exception is the dedicated sync item of
"Bringing `main` into a release branch" below, which merges with a merge commit.

**Preflight.** Before a merge into a release branch, the merger runs the
release preflight immediately before the merge, with the method and the
reviewed head, and merges with the same method and
`--match-head-commit <that head>`:

```bash
"$SPEC_DRIVEN_GUARDRAILS_DIR/merge-preflight.sh" <pr> --squash --match-head-commit <reviewed-head-sha>
gh pr merge <pr> --squash --match-head-commit <reviewed-head-sha>
```

The sync item uses `--merge` in both commands. In spec-driven-guardrails a
preflight that passes the ancestry rule prints one line that starts with
`merge-guard: release ancestry rule passes:` and names the PR, the method and
the commit IDs of the head, the base and `main` that it judged. The merger
records that line; in the multi-agent pipeline it goes in the Pipeline log.
If the base branch or `main` has moved since that line, the merger runs the
preflight again before merging.

**Release branches stay unprotected** — no GitHub branch-protection rules. This
matches the low-ceremony merge path above: protection (required reviews,
required status checks blocking even a merge attempt) is the opposite of what a
judgment-call merge path needs. For a typical adopted project this is doubly
true for a different reason: most adopted projects are private repositories on
a free plan, where GitHub branch protection isn't available at all regardless
of what the project would otherwise choose. (This project's own `main` is the
exception — public, with real protection — because it's a public repository;
that reasoning doesn't carry over to a typical private adopted project, but the
practical outcome — nothing to configure here — is the same either way.)

## Bringing `main` into a release branch

`main` reaches a release branch only through a dedicated sync work item with
its own issue, branch and PR, merged with a merge commit
(`gh pr merge <pr> --merge`), never by squash or rebase. A squash or a rebase
keeps the files and drops the history: `main` is then not an ancestor of the
release branch, and the release PR conflicts with `main` again (PR #1048,
repaired by #1050).

The sync item:

1. Whoever merges into the release branch opens it; in the multi-agent
   pipeline the orchestrator opens it without asking, and it runs through the
   pipeline like any other work item. Its issue names the `main` commit it
   brings in.
2. On the item's WIP branch, forked from the release branch, that commit is
   merged in: `git merge --no-ff <main-sha>`. If the merge conflicts, it is
   committed with the conflict markers unedited, as a checkpoint, and each
   conflicted file is then resolved by the role that owns it, in a commit of
   its own. The merger resolves nothing.
3. The reviewed PR merges with a merge commit, after the preflight above with
   `--merge`.
4. After the sync merge and before the sync item is closed, the merger
   verifies that the intended `main` commit is an ancestor of the new release
   tip:

   ```bash
   git fetch origin
   git merge-base --is-ancestor <main-sha> origin/release/<n>-<slug>; echo $?
   ```

   `0` means it is. If it is not, the item stays open and the merger reports
   it.

An ordinary work-item PR merges by squash. If it already took in `main`, it
waits: the sync item lands first, the PR is then updated from the release base
(`gh pr update-branch <pr>`), its D6 evidence and its Review are refreshed for
the new head, and it then merges by squash. It is never switched to `--merge`
to get past the guard.

An escape hatch (`CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1` or
`CLAUDE_WORKFLOW_GUARDRAILS_OFF=1`) is never used to land a merge that the
ancestry rule refused.

The guard enforces the rule in spec-driven-guardrails only (F93). There it
refuses a squash or rebase into a `release/*` branch whose head holds commits
of `main` that the release branch lacks, a release merge that names no single
method or uses `--auto`, and a squash or rebase whose base or ancestry it
cannot establish. Elsewhere the route is guidance. A merge in the GitHub web
UI, a skipped preflight and the escape hatches bypass the guard, and release
branches stay unprotected.

## Completing a release branch

**Readiness check.** Before the holistic review starts, and again before the
confirmation request for the release PR, the merger verifies that the release
branch contains current `main`:

```bash
git fetch origin
git merge-base --is-ancestor origin/main origin/release/<n>-<slug>; echo $?
```

`0` means it does. If it does not, a sync item comes first ("Bringing `main`
into a release branch" above).

Once every issue in the current membership set (above) is merged into the
release branch:

1. **A full holistic review runs before anything goes to the maintainer.**
   Dispatch QA and Reviewer fresh (not re-reviewing individual work items,
   which already had their own per-PR review) — scoped to the release branch's
   entire accumulated diff against `main`. QA re-checks the epic's functional
   and non-functional requirements in aggregate; Reviewer does the final
   evidence/quality gate on the whole.
2. **This review always runs at thorough depth, unconditionally** — no
   `classify-review-depth.sh` call. A release-branch gate is the last check
   before `main`, regardless of what any individual work item's own trigger
   category was.
3. **Propose the version bump.** Read the release branch's accumulated
   `CHANGELOG.md` entries and propose a SemVer bump type (patch/minor/major)
   under the project's existing versioning rules. This is a proposal, not a
   decision — see below.
4. **After the tag, archive closed items from the project board.** Once the maintainer has
   merged the release into `main`, the release is tagged and the release items' Status is
   set, archive every board item closed before the tag; an item closed after the tag waits
   for the next release. A project without a board skips this step.

## Epic evidence and ledger bookkeeping

The orchestrator keeps a running ledger of child, stage and record-or-waiver
URL on the epic, refreshing it at each child merge and rechecking it before
requesting release approval. The ledger is a human view, never gate evidence.
Discovery, Planning, Test and Implementation must each be covered for every
child by its issue or verified closing PR evidence, or its own valid human
skip. A closed no-PR disposition needs all four child-issue skips. Review
belongs on the release PR itself, including its floor-basis.

In the existing Pipeline log, record the child count and
`epic ledger complete: yes|no`. An open child requires no; refuse yes for
unmerged closing PRs or incomplete evidence. Unchecked output cannot justify
yes or a complete ledger. Closing an issue after its release-branch PR merges
is still the merger's responsibility, as described below.

Record the release PR's exact closing-reference set and the stages waived by
it in the Pipeline log and approval request. Any issue named by a closing
keyword (including Closes) can carry a valid skip that waives that stage for
the whole release PR; it removes that stage's inherited absence obligation
but never membership reconciliation or a multi-stage-text finding. Child-only
skips remain local. A child single-session supplies no missing stage coverage.
A manual epic override retains the complete legacy path, including partial
skips; release-wide single-session also retains legacy behavior.

**A18 override amendment — maintainer acceptance required.** The release-wide
skip effect above preserves existing override semantics. Present this A18
amendment and the membership amendment alongside the bundle's temporary panel
decisions for maintainer acceptance; neither grants a new override authority.

## Merging the release branch into `main`

This is always the project maintainer's explicit call — never automatic, and
never inferred from an earlier, unrelated approval. Once the holistic review
above is clean and CI is green:

- Present the release branch as ready, along with the proposed version bump.
- Wait for explicit confirmation.
- The maintainer's confirmation covers both the merge itself and the version
  bump proposal in one step — don't make this two separate round-trips.
- Every merge into `main` gives the runtime-appropriate fresh-context reminder
  (Claude `/clear`; Codex CLI `/clear` or `/new`; desktop New chat), and the
  reminder notes that a release being tagged is tagged first; it is not a
  stop. Tagging is a maintainer-requested follow-up that can happen before
  the reset; it is not detected and gives no reminder of its own. A work-item
  merge into `release/*` continues without a reminder. Complete durable
  reporting before the merge; context reset stays human.
- The release PR may use A83 on its own current merge tree; work-item records do not substitute for a release-wide run. The same human confirmation and holistic review are required. This applies in spec-driven-guardrails only.

After the merge, release-scope temporary resources become due (role-contracts, Temporary role resources).

## Restarting the contract-text freeze at a release

This section applies in spec-driven-guardrails only: an adopted project has no exact-bytes freeze of contract text. It applies at every release tag, whether or not a release branch was used, and it runs after the tag is on `main`. QA does it as its own small work item. It changes no frozen byte and needs no behavior run.

`R` is the commit that carries the release tag on `main`. Changes merged after `R` stay; every change merged on or before `R` is dropped. In this order:

1. In a fresh full clone at `R`, with every ref the old freeze reads fetched and no fixture edit, the old freeze exits 0. If a case is red, or a difference between an old base and `R` belongs to no row of the list of what is dropped, stop and report it; nothing is re-pinned to make it pass.
2. Replace every freeze base by the full SHA of `R` in the one base record, empty the chain of the changes merged on or before `R`, re-pin each stored digest to the SHA-256 of `git show R:<path>`, and write the list of what is dropped to `test/fixtures/freeze-resets.md`.
3. Show that every frozen path stays frozen at the same strength: the path sets and strengths before and after are equal, and the same comparison reports a path that is deliberately removed in a scratch copy.
4. In scratch copies, change one byte of each frozen path, and add one byte where a check can see it: each red case names that path. Register a synthetic change the way a real one is registered: it is accepted, and each mutant of it and the unregistered edit is refused.
5. Show that no frozen path differs between the PR base and head and that the stamp check passes. Run the checks the Developer brief names, and the whole suite once, before the PR opens.
6. The PR description lists everything dropped, with its decision record, and the evidence of steps 1, 3 and 4. The merge needs the maintainer's explicit approval, asked only once the description holds that list and never in advance; Review runs at thorough depth.

A change merged after `R` adds a pair file, a loader line and a chain entry, and nothing else.

## GitHub won't auto-close issues for you here

GitHub's own auto-close-on-merge (the "Closes #N" behavior) only fires for a PR
whose base is the repo's **default** branch. A work-item PR merged into a
release branch (not `main`) will not auto-close the issue it declares — the
same way issue #308 had to be closed by hand. This is a GitHub server
limitation, not something `hooks/git-guardrails` or this skill can fix.
Whoever merges a work-item PR into a release branch is responsible for
explicitly closing the issue(s) it declares (`gh issue close <n>`), the same
moment they'd otherwise have relied on GitHub to do it automatically.

## What this skill does not cover

This skill is procedural guidance, not a script. The existing merge guard
(up-to-date check, review marker and CI) applies to every PR regardless of
its base branch. Beyond it, one rule of this skill is mechanically enforced,
and in spec-driven-guardrails only: the ancestry rule for merges into a
release branch ("Bringing `main` into a release branch" above). Everything
else here is guidance. If your
project's own merge guard still treats an already-closed issue as "stray"
when referenced from a release-branch-base PR's commits, that's a defect in
the guard itself, not something this skill works around — see
`hooks/git-guardrails`'s own handling of this.
