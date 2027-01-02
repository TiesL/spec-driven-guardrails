# PRD — claude-workflow, release "From prose to mechanism"

**Status:** As-built for epic #11 (closed, shipped 2026-09-06) and epic #52
(closed, shipped 2026-09-13) — see `CHANGELOG.md` for both, including the
W29 (#53) design-session decisions that steered epic #52.

---

## Context

`spec-driven-guardrails` (formerly `claude-workflow`, renamed in W32/#56 —
full reasoning in `CHANGELOG.md`, "Decided in W29 (#53)", decision 1) is the
shared source of truth for TiesL's personal Git/GitHub workflow, adopted by
four projects via local symlinks.

This document is the integrated plan for epic #11, which merged three
earlier, separately created epics after the quality review on PR #6 exposed
structural problems and a traceability gap — see `CHANGELOG.md` for the full
history and the ordering decisions that followed from it.

**The common thread**: this repo prescribes conventions it doesn't check itself.
The NFR list lives in two places and is kept in sync by hand. The predicate
logic exists twice, the predicate list even three times. "Never directly to
`main`" is an agreement with no lock. The substantiation requirement is prose
that no script can see. The traceability fields are free text nobody reads.

The measurable consequence, across four projects and 27 merged PRs: **zero**
PRs reference an issue, **zero** have a review, **zero** scenarios have a
coverage field, and `quality-review-before-merge` has never been answered by
any project. The conventions exist; compliance is nil.

This release moves those conventions from prose to mechanism.

---

## Architecture

Four layers, from hard to soft enforceability. **Where enforcement is possible, no prose.**

| Layer | Mechanism | Enforces? | What's there |
|---|---|---|---|
| 1 | **Hooks** (`settings/session-hooks.json`) | Yes, hard | Git guardrails (`PreToolUse`), merge guard, fetch/push, outstanding-changes notice |
| 2 | **Scripts + `check`** | Yes, in CI | Predicates, NFR consistency, traceability, regression tests |
| 3 | **Skills** (`skills/<name>/SKILL.md`) | No — loads on demand | Deploy, adoption protocol, review, TDD, bug diagnosis |
| 4 | **Prose** (`WORKFLOW.md` → `CLAUDE.md`) | No | Only what every session needs |

### Correction to the assumption in #9

#9 states: *"Prose policy erodes; an invoked skill doesn't."* That's half true,
and the distinction determines what this release can promise.

Verified in the documentation: **a hook cannot invoke a skill.** It can
reference one via `systemMessage`, but Claude may ignore that. Skills provide
**locality and lower token cost** — the text loads fresh at the moment it
matters — but **no enforcement**. The enforcement gain comes from layers 1 and 2.

### Two hard constraints

**Bash 3.2.** macOS ships `/bin/bash` 3.2.57, and hooks run non-interactively with
a minimal `PATH`. No `declare -A`, no `mapfile`, no `${var,,}`. Set
comparisons therefore go via sorted tempfiles and `diff`/`comm`, not
associative arrays.

**`settings/session-hooks.json` must not move.** The SessionStart hook
locates this repo via `dirname(dirname(readlink .claude/settings.json))`. Moving
that path silently breaks every adopted project — those symlinks are local,
untracked, and the chain ends in `|| true`.

From that follows a design rule that touches the whole release: **what's
symlinked is live in all four projects immediately after a `git pull`; what
`adopt.sh` installs is not.** So every change to `session-hooks.json` must be
safe in a project that hasn't re-run `adopt.sh` yet.

---

## Data source(s)

N/A, substantiated. This repo has no data layer; its "sources" are tracked
markdown files (`CHANGES.md`, soon `nfr/*.md`) parsed by bash scripts. Their
parseability is a functional requirement (F3), not a data source in the
sense this template means.

---

## Functionality

### F1 — Test harness and its own `check`

Pure bash, no framework. `./check` runs `bash -n` over all scripts,
validates `settings/session-hooks.json` as JSON (`jq empty`, otherwise
`python3 -m json.tool` — the file is symlinked, so a single typo is
instantly broken in four projects and `bash -n` won't see it), runs `shellcheck`
if present (warn, not require), then `test/run.sh`. Every test runs in a
`mktemp -d` sandbox with injected `HOME` and `CLAUDE_WORKFLOW_DIR`, with a
hard refusal to run if `HOME` is still the real home after sandbox setup.

Makes R1–R9 and T1–T5 executable instead of prose checkboxes in a PR body.
Also delivers the `check` command this repo itself prescribes but doesn't have.

As of issue #216/PR #217, `test/run.sh` runs its cases concurrently
(`xargs -P`, default `min(cores, 4)`, override via `TEST_JOBS`) instead of
one at a time — each case already ran in its own fully isolated sandbox, so
the only thing forcing serial execution had been the runner's own
bookkeeping (a single, reused HOME-leak sentinel, now one per test). Cuts
this repo's own CI wall-clock time roughly in half to two-thirds, depending
on the runner's core count.

For every run, including a filtered or failing one, `test/run.sh` records
each case's start and end time, actual exit status, and CPU time when
available next to its log and status; an unavailable measurement is reported
as absent, never inferred as zero. After the existing `Tests:` summary it
prints up to 25 slowest cases (name, wall seconds, exit status), the number
of cases run, the sum of available case wall times, and the suite wall time.
The existing live
`ok`/`FAIL` lines, summary text, pass/fail meaning and suite exit codes stay
the same. This runs with macOS's bash 3.2 and BSD tools as well as Linux.

The optional `TEST_SHARD` selector is unset for the full case list, including
`./check` and nested runs; `0`, `1` and `2` each select one of three shares,
and any other value fails before cases start. A name-fragment filter still
works within a selected share. The runner verifies before dispatch that the
three shares contain every case exactly once, with no omission or duplicate;
an invalid partition fails the run. The selector does not carry into case
scripts or their nested runs. The existing `TEST_JOBS` worker limit is
unchanged (#829).

**Do not add a `package.json`** just to reuse `templates/ci.yml`'s npm
steps — nothing here needs them. CI calls `./check` directly (#248: the
CI-adoption predicates key on that executable, not on `package.json`) —
exactly the "different stack" case the `check-convention` skill already
describes.

As of issue #377, `test/lib.sh` also clears git's repo-local variables
(`git rev-parse --local-env-vars` plus a fixed floor, from `lib/git-env.sh`)
when it is sourced, and `sandbox_guard` refuses if one is set again. A
hook, `git rebase --exec` or git alias exports them (`GIT_DIR`,
`GIT_INDEX_FILE`, ...), and without this a fixture `git -C <fixture> ...`
acted on the repo the suite was launched from (S165, S168).

### F2 — Recorded baseline as fixtures

The current outcome for all **four** adopters, frozen in
`test/fixtures/baseline/` as golden sets, before anything changes.

A manual dry run against copies isn't repeatable; freezing it as a fixture
makes R9 a permanent regression test. All four sources live locally —
`tennis-registration` and `tennis-invoicing` as full-fledged git repos (own
`.git`, own remote, own `WORKFLOW-ADOPTIE.md`) nested inside `tennis-admin/`.

`a2t-emails` is the fourth and has **no** `WORKFLOW-ADOPTIE.md` at all. Its
baseline is therefore "everything outstanding" — record it as found, don't fix
it first, or the fixture would capture the fix instead of the actual state.

**W28:** the question set has come from two sources since W5, `CHANGES.md` and
`nfr/`, and until W28 only the first was frozen (`CHANGES.md.snapshot`).
`nfr.snapshot/` (a verbatim copy of `nfr/`, a single `cp -r`) closes that
gap — see `test/fixtures/baseline/LEESMIJ.md`.

### F3 — Shared parser and predicates (`lib/changes.sh`)

It's not just the predicates that are duplicated — the entire `CHANGES.md`
parser is too (`## ` headings, `${line##*\*\* }`, the `case` skeletons). Both move.

```
predicate_true <predicate> <project_dir>   # the sole predicate logic
iterate_entries <source> <callback>        # callback <id> <default> <predicate>
```

The **deliberate asymmetry** (`adopt.sh` skips `Standaard: vraag`,
`pending-changes.sh` ignores `Standaard`) lives in the caller's callback, with a
comment on both sides pointing to the other. Better than a `--negeer-standaard`
flag, which would hide the difference inside the library and make it look
like an accident.

The prose list in `CHANGES.md` now refers to the library instead of listing
the predicates a third time.

### F4 — One source of truth for the NFRs: an `nfr/` registry

The NFRs currently live in **two canonical places** in this repo: as
`spec-*` entries in `CHANGES.md` (the adoption question) and as `###`
subsections in `templates/PRD.md` (the fill-in guidance). Neither is logically
the owner; they're two consumers of the same fifteen concepts. The right fix
is therefore not "link A to B," but **abstract into C and let A and B point
to it**.

```
nfr/spec-security.md
nfr/spec-data-integrity.md
…  (fifteen files)
```

Each file carries everything known about that one NFR:

```markdown
---
id: spec-security
heading: Security
default: yes
applies-if: always
production-gate: yes
status: active
---

## Question
Is Security relevant enough for this project to specify (access,
authorization, secrets)?

## Yes means
`PRD.md` answers the "Security" subsection — who is allowed to do what, what
permissions are minimally needed, where secrets live.

## Guidance
Who is allowed to do what? What permissions are minimally needed? Where do
secrets live, and how do they stay out of git?
```

What this eliminates:

- **The naming problem gets solved instead of managed.** `id` and `heading`
  live in the same file, so `spec-compliance` ↔ "Compliance and
  auditability" needs no normalization, no stopword rule, no alias table.
- **`CHANGES.md` shrinks from 27 to 12 entries.** The scripts iterate
  `CHANGES.md` and `nfr/*.md`. That serves the growing reading burden more
  directly than the archive alone: fifteen of the twenty-seven entries leave
  the file every project walks through every session.
- **Retirement becomes a field** (`status: retired`) instead of a file
  move, for these fifteen.

The `production-gate` field carries F6's second gate: which NFRs must be
substantiated before the first production rollout is now a recorded decision
instead of a list in a script.

**`templates/PRD.md` is generated** — only the NFR block, from `heading` +
`Guidance`, with the `id` as an HTML comment inside it. `check` fails if the
checked-in block doesn't match what the generator produces. The PRD becoming
a build artifact is the price; it's worth it because the generator also
plants the anchor F11 leans on.

**Only the fifteen NFRs move.** The remaining twelve entries (`proces-*`,
`test-*`, `ci-convention`, `deploy-guards`) have no second consumer and
therefore no duplication problem.

### F5 — Retirement with an archive (`CHANGES-ARCHIEF.md`)

For the twelve entries that stay in `CHANGES.md`. Retired entries move with
their ID and reason, so a project that once answered the entry can still
find it via `grep` across both files.

At the same time, **disambiguate the section separators**:
`## Proces en ontwerpdiepte` and `## Niet-functionele kenmerken (NFR's)`
become `###` or bold. Right now a section separator is indistinguishable
from a retired entry to the parser. After this, `## ` in `CHANGES.md`
unconditionally means "entry," and the shared parser can warn on an entry
without a `Van toepassing als`.

Both existing retirement forms get named explicitly:
remove-if-never-answered versus freeze-if-already-answered.

### F6 — The substantiation requirement becomes visible — without breaking R9

`beantwoord()` in `pending-changes.sh` currently only checks *whether a row
exists*, never what's in it. So a freshly adopted project reports nothing
outstanding while all seventeen seeded rows still carry "requires
substantiation."

**Don't change `beantwoord()`.** That would change the outstanding set and
thereby break R9 — the release's most important regression test. Instead, a
**second, separate notice**:

```
17 row(s) in WORKFLOW-ADOPTION.md are still waiting on substantiation.
Replace the provisional stamp with a reasoning grounded in this project,
or change the row to 'no' with a reason — while you're already on the topic.
```

Counted by grepping the answer file, not by changing what "answered" means.
R9-neutral by construction.

Also included here: the **outdated-adoption notice**. If the project is
missing skills that do exist in `$CLAUDE_WORKFLOW_DIR/skills`, the hook
no longer only reports that `adopt.sh` needs to run again: since #505 it
creates the missing links itself and reports each one (see F9 for the
create-only limits); the "run `adopt.sh` again" warning remains for every
skill the hook leaves alone. Without this signal, a release ships and
adopted projects silently keep the old world.

**Decided: substantiate in phases, secured by three gates.** Clearing
seventeen rows at once is unrealistic homework; the signal alone would then
become chronic noise. So substantiate on first contact, with a deadline for
each row:

1. **Per PR** — if a PR touches a topic whose row still says "requires
   substantiation," that's a review finding in `pre-merge-review`, and the row
   gets answered before the merge (F11).
2. **Before the first production deploy** — the deploy guards require that no
   row with `production-gate: yes` still says "requires substantiation" (F4).
3. **Every session** — the signal above stays; phased doesn't mean invisible.

Touched → answered on that PR; never touched but critical → by the first
production rollout at the latest; the rest → visible until you get to it.

### F7 — Git guardrails as a `PreToolUse` hook

Blocks `reset --hard`, `clean -f[d]`, `branch -D`, `checkout .`/`restore .`,
`commit` **on `main`**, and `push` **to `main`**.
It also blocks actual `commit --no-verify`, commit `-n` (including short
option clusters), and `push --no-verify` options before branch checks.
Option operands and paths after `--` remain data; push `-n` remains a dry
run. These bypass options require the existing, visibly warned
`CLAUDE_WORKFLOW_GUARDRAILS_OFF=1` escape hatch. The merge-only escape hatch
does not disable this Git policy. This applies to recognized Claude Bash
calls; native hooks and Codex cannot intercept their own `--no-verify`
bypass.

**Blocking `commit` on `main` is a deliberate extension**, added at TiesL's
request after it turned out that blocking only the push creates a bad moment:
you work through an entire session, commit everything on `main`, and only hit
the wall at the end. Worse — the `SessionEnd` hook skips its push on `main`,
so that work never reaches the remote at all, whereas before this guard you
could still have pushed it manually. The block moves that moment earlier;
F18 addresses the flip side of it.

The message must therefore name the way out (`git checkout -b`) and that the
changes come along. Without that, the work stays *uncommitted*, which is less
safe than the local commit it just blocked. Exception: a repo with no
commits — a new project's very first commit is on `main` by definition.

That last case is **two-fold**: explicit refspecs that touch `main`
(`git push origin main`, `git push origin HEAD:main` — from whichever branch)
and the state-dependent bare push (`git push origin HEAD` while `main` is
checked out, so `git rev-parse --abbrev-ref HEAD` needs consulting). Keying
only on the current branch misses the first category. `mattpocock`'s version
blocks *all* `git push` — adopting that here would break the mandatory
feature-branch pushes and the existing `SessionEnd` hook.

**The guard judges the repository the command acts on, including after a
`cd` (A79, #813).** A leading `cd <dir> && git commit ...` (also `;`, and a
chain of several `cd`s, each relative to the previous one) is judged against
`<dir>`, exactly as `git -C <dir>` would be. A role agent that commits in its
own clone from a session checkout on `main` is therefore not refused, and a
session on a `wip/*` branch that `cd`s into a checkout on `main` before
committing or pushing is refused. A line break directly after `&&`, `||`,
`|` or `;` ends the segment, so the next line is judged as its own command
rather than swallowed into the previous one. Where the guard reads no
directory (`reset --hard`, `clean -f`, `branch -D`, `checkout .`/`restore .`,
`push` with an explicit non-`HEAD` refspec), `cd` changes nothing: those stay
refused as before.

**A `cd` the guard cannot follow** (a variable or command substitution, `cd -`,
`pushd`, a subshell, a `cd` inside `if`/`while`, a conditional or piped `cd`,
a directory that does not exist) is never silently judged against the session
directory. The guard fails closed exactly where the verdict depends on the
directory: it refuses `git commit`, a `git push` with no refspec or a `HEAD`
refspec, and `gh pr merge`, and every other command passes. The block message
names the way out: run it as `git -C <absolute dir> <subcommand> ...`, without
the `cd`. An absolute `-C` after an unreadable `cd` is not refused. Branch
creation skips its issue-existence lookup with a visible warning instead of
judging the wrong repository.

**Line continuations and comments do not hide a command.** A backslash at the
end of a line (`git status && \` followed by `git push origin main`) joins the
lines the way the shell does, and a `#` comment ends at its line break; the
next line is judged as the command it is. **File-descriptor redirections are
not backgrounding.** `2>&1`, `>&2` and `&>` are read as redirections, so
`cd <clone> && git commit -m x 2>&1` after a known `cd` is judged in `<clone>`
and not refused as a `cd` the guard cannot follow.
**A redirection word is never a push argument.** `2>/dev/null`, `2>&1`, `>file`,
`<file` and `&>file` are not read as a refspec or any other argument, so
`git push origin 2>/dev/null` from a session on `main` is refused exactly like
`git push origin`; a push with a real explicit refspec keeps its verdict with
or without the redirection.

What this hook by definition *cannot* see is anything outside the agentic
loop: a command TiesL types himself in his terminal never passes through it.
That gap isn't an implementation detail but a property of `PreToolUse`, and
it's addressed separately in F17.

JSON parsing: `jq` if present (ships in `/usr/bin` on macOS 26), otherwise
`python3`; if both are missing, warn loudly and allow.

**No `sed` fallback.** An earlier version named that as a third layer. On
reflection, that's more harmful than useful: a `sed` approach to JSON
misreads strings with escapes, and a guard that misreads the command can
either block something harmless or let something destructive through —
exactly the two outcomes it's supposed to prevent. Being unable to read
anything and saying so loudly is more honest than a guess.

The hook rule must be `if [ -x … ]; then exec …; fi; exit 0`, **not**
`[ -x … ] && … || exit 0` — that second form swallows exit code 2 and
silently disables the guard while it appears to be installed.

**Name-selecting kills (#986).** In a covered role session the guard also
refuses a `pkill` or `killall` that selects by name or pattern and is not
restricted to a pid, a process group or a parent pid, because such a command
can signal other sessions' processes on the same Mac. The refusal is not lifted
by `CLAUDE_WORKFLOW_GUARDRAILS_OFF=1`, and its text names no bypass (D986-2): a
session uses a pid, a process group or its own terminal, and the text tells it
to keep the pid when it starts a process. The guard checks that a restriction is
present, not that the session started what the restriction names.

The block below is the one place that says what the refusal covers, what it
does not cover and what is still `unverified`. A row says `verified` only with
a `record:` link to a live record (surface, version, command, outcome), as F57
requires; an installed file alone is not a claim of enforcement.

<!-- BEGIN kill-guard-coverage -->
| Row | Status |
| --- | --- |
| Allowed: `kill <pid>`, `kill -- -<pgid>`, `pkill` with `-g`, `-P` or `-F` (or `--pgroup`, `--parent`, `--pidfile`) and without `-v`/`--inverse`, `pgrep`, `killall -l`, text that only names the commands | allowed |
| Claude role session started through `route-child.sh` whose working directory links SDG's `settings/session-hooks.json` (an adopted checkout): kind (a), through the project hook | covered; `unverified` until a live record |
| Claude role session started through `route-child.sh` whose working directory does not link SDG's settings (a fresh clone, a scratch directory): kind (b), through the hook the wrapper adds (F75, D986-4) | covered; `unverified` until a live record, and only while the D986-4 condition holds |
| Kind (b) launch whose command carries its own `--settings`: the wrapper puts its kill-hook pair first and the caller's `--settings` after it, so if Claude Code keeps only one `--settings` value, the caller's replaces the kill hook with no message | `unverified`; counted as not covered until a live record shows the hook still refuses `pkill -f <token>` with the caller's own `--settings` present |
| Kind (b) launch where the wrapper finds no executable `hooks/git-guardrails` in its own checkout, or `python3 -I` does not run: it adds no hook, prints one stderr line and starts the child (fails open, as the guard does) | not covered |
| Every kind (b) launch, if the D986-4 condition fails (no live record that `--settings` hooks load in `claude -p` children) | not covered, until the maintainer decides again |
| Codex role session: sandbox, macOS seatbelt, only via `codex-role-launch.sh` (the Codex bundle copy of the guard counts for nothing in such a run) | `unverified` until the live record exists |
| Claude session not started through `route-child.sh` that does not load the project hook (the maintainer's own, hand-started, and those of projects that did not adopt the workflow) | not covered |
| Codex child started by `route-child.sh` directly, not through `codex-role-launch.sh` | not covered |
| `pkill`/`killall` inside a script, fixture or program a role runs | not covered |
| Name lookups ending in `kill`: `kill $(pgrep …)`, `pgrep … \| xargs kill`, `lsof -ti … \| xargs kill` (D986-3) | not covered, known limit |
| The value of a restriction (`pkill -g 1`, `pkill -P 1`, `kill -9 -1`) | not checked |
| `eval`, a command in a variable, other interpreters, a computed command name, `$( )` in an unquoted heredoc body, wrappers other than sudo/env/command/nohup/time/timeout/exec | not covered |
<!-- END kill-guard-coverage -->

### F8 — Merge guard: no merge without review evidence and green CI

Same `PreToolUse` mechanism, second case: `gh pr merge` gets blocked if the
PR carries no machine-recognizable review marker (see F11). The merge is the
workflow's real choke point, and the baseline (0 reviews on 27 PRs) proves
that a requirement with no lock doesn't work there — warning instead of
blocking would repeat that failure pattern.

**Extended with a CI check (issue #81).** Six CI runs in a row failed
unnoticed after PR #76 — PR #76, #78, and (initially) #80 were all merged
red, because nothing in the merge flow looked at it: this repo then had no branch
protection (private, no paid plan) and `gh pr merge` doesn't itself warn on
failing checks. The same gate that checks the review marker now also checks
`gh pr checks` on the PR: any check that isn't `pass` or `skipping` (failing,
or still running) blocks the merge, naming that check in the message.

Preconditions, for both checks: **fail-open** without `gh` or network (warn
loudly, allow) — including when a project hasn't adopted CI (no reported
checks is not a red flag, CI is optional, see F6); a substantiated `no` row
for `quality-review-before-merge` in `WORKFLOW-ADOPTION.md` disables both
checks for that project (local grep, no network); and there's an explicit
override that loudly reports what's being skipped — the same philosophy as
the deploy guards. One exception, in spec-driven-guardrails itself only and
once F93 is built (issue #1052, maintainer decisions 104 and 105): when the
PR's base cannot be established, a squash, rebase, method-less or `--auto`
merge is refused instead of allowed, and a squash or rebase into a known
`release/*` branch is refused when its ancestry cannot be evaluated (F93
items 5 and 6). A plain `--merge` there, and every merge in an adopted
project, keep the fail-open rule above.

**Extended with an up-to-date check (issue #516).** Parallel work items can
take the same S/F/A number, and CI does not re-run when the base moves, so a
stale green run could merge a duplicate. `gh pr merge` is also blocked when
the PR's base tip is not an ancestor of its head, for `main`, `release/*`
branches and adopted projects' bases. The message names `gh pr update-branch`
as the remedy (a merge, no force-push); after it, the existing review-marker
and CI checks apply to the new head. The check is ancestry only: approval
state is not enforced here (see F55). A clash that then goes red is renumbered
through the ordinary finding route.

**Explicit repository selection (issue #593).** For a recognized `gh pr merge`, `--repo <value>`, `-R <value>`, `-R<value>` and `--repo=<value>` do not exempt a merge whose repository matches the checkout’s origin. Determine checkout identity offline from `remote.origin.url`, supporting HTTPS, scp-style SSH and `ssh://` remotes. Normalize to host/owner/repository, compare case-insensitively and remove an optional terminal `.git` suffix. Explicit `HOST/OWNER/REPO` supplies its host; `OWNER/REPO` uses `GH_HOST` when set, otherwise `github.com`.

A matching identity receives the existing merge checks, subject to their existing opt-outs and failure rules. Bind every downstream lookup, including delegated role checks, to that identity despite conflicting gh defaults. A demonstrably different identity is allowed: this guard provides no merge protection for that other repository. If identity cannot be established, allow with a visible warning that repository identity could not be established and merge checks were skipped; do not use a network fallback for identity resolution.

Claude’s hook and Codex’s `--merge-only` mode use the same guard. `merge-preflight.sh <pr-number>` retains its numeric-only Interface and returns the same policy verdict for the equivalent plain merge command.

**Host aliases and repository URLs (issue #1091; maintainer decisions D115, D116 and D117, 2026-12-15).** The guard compares repository hosts the way `gh` resolves them, not as literal text. A host is folded to lower case. A host that is `github.com` or ends in `.github.com` (at a label boundary) becomes `github.com`. A host `<x>.<tenant>.ghe.com` becomes `<tenant>.ghe.com`. Otherwise one leading `www.` is removed. This holds for the origin's host, for a selector's host and for a host taken from `GH_HOST`. A selector (`-R`, `--repo`, `GH_REPO`) is read in the same forms as the origin, so a selector and an origin in the same form give the same identity: `[HOST/]OWNER/REPO`, `http(s)://HOST[:PORT]/OWNER/REPO[.git]`, `git@HOST:OWNER/REPO[.git]` and `ssh://[USER@]HOST/OWNER/REPO[.git]`; D117 adds the schemes `git://`, `git+ssh://` and `git+https://` (exactly these three, lower case) and a `?query` or `#fragment` tail on the URL and `git@` forms, cut at the first `?` or `#` and only after `://` or `git@` was recognised, never on the short form. The cut supplies neither host nor path: what remains must still parse. In the URL forms the user information and the port are dropped; in the short form `HOST/OWNER/REPO` a host with a port is not readable. A PR URL target (`http(s)://HOST[:PORT]/OWNER/REPO/pull/N`) takes the same host rule.

A selector that `gh` resolves to the checkout's own repository therefore receives the merge checks, whichever of these spellings it uses, in every repository that uses the guard and with the same verdicts, messages and exit codes as the plain command. In spec-driven-guardrails a PR URL target or `GH_REPO` that `gh` resolves to the repository takes the A88 CI verifier, not the generic `gh pr checks` path. Only a selector whose identity is readable and differs from the origin's counts as another repository, and keeps the allow decided in #593. A spelling the guard cannot read stays unknown, never "another repository", and keeps each caller's existing consequence: a warning and skipped checks for `-R`, a refusal under A88 in spec-driven-guardrails. Forms that `gh` accepts and this rule does not name (percent-escapes in the path, repeated or leading slashes, `git@HOST:/OWNER/REPO`) are unknown. The warn-and-skip consequence of unknown applies to `-R`/`--repo` only: an unreadable `GH_REPO` or PR URL target is refused by A88 in spec-driven-guardrails, and other repositories do not read an inherited `GH_REPO` for identity.

**Accepted residual: odd host spellings (issue #1095; maintainer decision D119, 2026-12-16, accepting option a as part of the D117 leftovers).** The residual named above is not limited to those three forms. `gh` folds onto `github.com`, or onto `<tenant>.ghe.com`, every host that ends in `.github.com` (or is `<x>.<tenant>.ghe.com`) whatever its leading labels are, and it ignores an empty port (`HOST:`) in any URL form. The guard reads only the labels its host rule above accepts and a URL form without an empty port. So the family is this, by rule and not by example: (1) any host that ends in `.github.com`, or is `<x>.<tenant>.ghe.com`, with any leading label the host rule above does not read: an empty label, a leading `.`, `-` or `_`, or any other character outside that rule (for example `_`, `$` or `~`), in any letter case, in the short, URL and `git@` forms; and (2) an empty URL port, `HOST:` followed by `/` with nothing between, on any host, github.com and ghe.com tenants included, in any URL scheme the rule reads. The guard reads every spelling of this family as unknown, never as "another repository". The consequence is the one of any unknown spelling: for `-R`/`--repo` the guard warns that the repository identity could not be established and skips every merge check, so a deliberately typed spelling of this kind passes without checks and only the warning shows it; a `GH_REPO` or PR URL target in such a spelling is refused by A88 in spec-driven-guardrails with `guard.pr-number`. The guard's parser is not changed for this family, and a later `gh` spelling that this rule does not name stays unknown in the same way.

D116, with D117's added spellings, supersedes the warn-and-skip that #593 decided for `-R`, `--repo` and `GH_REPO` in URL or SSH form: those forms are now read and receive the checks, and they no longer reach the unknown path. The fail-open policy for an identity that stays unknown is unchanged. This rule changes which repository identity the guard decides and nothing in the CI verdict path of any other repository: another repository's CI check stays the generic `gh pr checks` path (F80, item 8). It follows `gh` 2.102.0 as probed, so a later `gh` alias that this rule does not name is "another repository" until the rule is updated. Decision, trade-off and cost are recorded on issue #1091.

**Codex guard bundle (issue #594).** The optional Codex hook runs
`.codex/sdg-guard/hooks/git-guardrails --merge-only` from the adopted
project. At the same source revision, the bundled and source guards produce
identical stdout, stderr and exit status for the same merge inputs. The
bundle remains runnable with `.guardrails/source` absent or broken. Existing
merge policy, opt-outs and fail-open behavior remain unchanged; merge-only
mode does not acquire unrelated Git checks.

**Release-ancestry rule (issue #1052, F93; PROPOSED, not built).** In
spec-driven-guardrails itself, the same guard will also refuse a squash or
rebase merge into a `release/*` branch when that merge would drop `main`
ancestry. F93 states the rule. Once built, it changes two statements of this
entry. First, `merge-preflight.sh` still names the PR by number only and
keeps its one-argument form, and it additionally takes the merge method and
the expected head. Second, two failure rules in F93 (items 5 and 6) depart
from the fail-open preconditions above, in this repository only. The
maintainer decided both on #1052 (decisions 104 and 105, 2026-12-15); the
preconditions paragraph above carries the exception sentence. Until F93 is
built, the guard still fails open in those cases.

### F9 — Skills infrastructure in `adopt.sh`

**Per-skill symlinks in a real `.claude/skills/` directory**, plus cleanup of
orphaned workflow-owned symlinks.

A single directory symlink (`.claude/skills -> $CLAUDE_WORKFLOW_DIR/skills`)
is tempting — one line, and new skills ride along on a `git pull`. Rejected
anyway: it would make the **project's entire skills namespace owned by
`claude-workflow`**. `tennis-admin` could then never have a skill of its own
without de-adopting. That's exactly the coupling this repo exists to avoid.
Moreover, only the per-skill form is documented.

**Who creates which link (issue #505).** `adopt.sh` installs, refreshes and
cleans up skill links; it stays the only owner of refreshing, repairing and
orphan removal. The SessionStart hook (`pending-changes.sh`) additionally
**creates missing links, create-only**, so a skill added to the workflow
checkout after the last adoption no longer waits on someone re-running
`adopt.sh`. It acts only in an adopted project (`.claude/settings.json`
symlinked into the checkout) whose `.claude/skills/` is gitignored, using the
same absolute link target as `adopt.sh` (`<workflow_dir>/skills/<name>`), and
creates `.claude/skills/` itself if absent. It never overwrites or removes any
existing path (a real directory, a foreign or dangling symlink), fails open to
the existing warning, and reports each created link. A link created during
SessionStart may be visible to the runtime only from the next session. Claude
runtime only; the Codex equivalent is #507.

The cleanup is the part that matters: skills get renamed, and an orphaned
`.claude/skills/old-name/` isn't inert — Claude Code reports a load error for
it every session, in four projects at once. Rule: only remove symlinks that
point at `$CLAUDE_WORKFLOW_DIR` and no longer exist. Never touch real
directories (a project's own skill).

`.gitignore` gets a **managed block** instead of loose lines: the list is
going to churn, and the current append-only function can't remove anything.
Migration must strip the two existing loose lines, or they'd end up duplicated.

### F10 — The skill register

Names in English, body and description in Dutch. The name is an identifier
that sits in the same flat namespace as `code-review` and `security-review`;
`quality-review-before-merge` next to those reads like an accident. Everything
TiesL reads and maintains stays Dutch.

| Skill | Invocation | What goes in it |
|---|---|---|
| `pre-merge-review` | model + user | "Quality review before the merge" (40 lines) + scoping + F13's PR gate |
| `deploy-guards` | model | Deploy conditions per environment (~52 lines) + F6's production gate |
| `check-convention` | model | `check`/`deploy` naming convention + CI (~22 lines) |
| `adoption-registry` | model | Adoption registry (35) + substantiation requirement (15) + the protocol from `USER-CLAUDE.md` |
| `write-spec` | model + user | Specifying work + `Covers:` convention + `CONTEXT.md` glossary |
| `refactoring-triggers` | model | Complexity/debt/refactoring (32 lines) |
| `tdd-seams` | model + user | New: seams, red-before-green, three anti-patterns |
| `diagnose-bug` | model | New: reproduction → hypotheses → regression test before fix |
| `model-choice` | model | New (F26): capability/cost-aware model selection at every pipeline stage, stated qualitatively, never a model name |
| `adopt-workflow` | **user-level** | Adoption question + setting up a new project |

**Three choices that deserve explanation:**

*The substantiation requirement goes to `adoption-registry`, not `write-spec`.*
It currently sits under "Specifying work," but it's actually about answering
`WORKFLOW-ADOPTION.md` rows — the same subject as the registry section, which
already restates it in summary, and `USER-CLAUDE.md` a third time. One skill
folds three copies into one.

*`adopt-workflow` is the only user-level skill.* `USER-CLAUDE.md` sits at
`~/.claude/CLAUDE.md` and loads in **not-yet-adopted** projects, where
`.claude/skills/` doesn't exist. So every skill `USER-CLAUDE.md` refers to must
live in `~/.claude/skills/`, installed by `adopt.sh --user`. That asymmetry is
easy to get wrong and produces a dead reference in exactly the projects where
you won't notice.

*`CONTEXT.md` gets no skill of its own.* It's a template plus a convention:
`templates/CONTEXT.md`, a `CHANGES.md` entry, and two sentences in
`write-spec`. Ten skills is already the limit of what stays coherent.

### F11 — `pre-merge-review` as an executable skill

**Supersession note (#953, D953-2):** The qualitative, model-only and
same-model floor history below is superseded by F87/F88 (#735/#699,
A95–A97). Those sections govern ordinary Review: use the tracked model-and-
effort scores and require a strictly higher score on a different table model.

The strongest post. `WORKFLOW.md` *asks in prose* for a review "with fresh
context and on a different model" (reversed by #392, F39: at least as
capable, not necessarily different). Frontmatter expresses part of that
literally: `context: fork` gives the fresh, isolated context;
`allowed-tools` keeps it read-only. The model itself is deliberately
*not* pinned in frontmatter — a stale prior description here said it was —
`model-choice`'s qualitative floor (#392, F39: the model at least as
capable as Implementation's, judged on the model alone since #424, with a recorded `floor-basis`; #244's
different-model rule is reversed) governs the choice instead, so the
rule survives new model releases without editing this skill.

The skill reads `WORKFLOW-ADOPTION.md` → `yes`-answered `spec-*` → the anchor in
the project PRD → the review scope. Reading the diff itself is delegated to
the existing `code-review` skill; this skill owns the *scoping*, the
context/model requirement, and the "findings in the PR, then resolved or
filed under Technical debt" step.

Two additions from the merge-guard and substantiation decisions: the skill
places a **machine-recognizable marker** in its findings comment (which F8
keys on), and it treats a touched topic whose `WORKFLOW-ADOPTION.md` row still
says "requires substantiation" as a review finding — that row gets answered
before the merge (F6's first gate).

### F12 — The core: `WORKFLOW.md` + routing table

`WORKFLOW.md` shrinks from 250 to ~85 lines and keeps what every session
needs: branch strategy, session start, during the work, the four-step
wrap-up sequence, and the closing note.

New and load-bearing: a **routing table** — a situation → skill table. That's
the R7 evidence ("directly in the file, or via an explicit, directly
followable reference"). It must name every moved topic; R7's five terms
(branching, quality review, substantiation requirement, deploy-guards,
adoption registry) must each resolve in a single jump. Two of them land in
the same skill — so two rows, not silently merged into one.

### F13 — Traceability, redesigned around reality

The original design assumed `F<n>`/`S<n>` everywhere. Reality:

| Project | PRD ids | Scenario ids | Issues used? |
|---|---|---|---|
| tennis-admin (flagship) | F1–F26 | **R(44) / A(24) / B(22) / P(6)** | 1 ever, still open |
| a2t-emails | F1–F8 | S1–S20 (+ `S2b`) | 6, **all open** |
| tennis-registration | F1–F7 | S1–S16 | never |
| tennis-invoicing | **no `F<n>`** | S1–S29, **S26/S27/S28 duplicated** | never |

**Decided in W17 (#29)**, the design review with TiesL that replaces the "one
work item end-to-end first" blocker. All four decisions below are confirmed,
with one addition: decision c gets an explicit limitation, see there. The
substantiation was re-verified against the four projects before the decision —
two claims turned out incomplete and are corrected below.

Four design decisions that rescue the design from this reality. The letters
**a** through **d** below are prose labels, not IDs: only `F13` is a
functionality item. The collector from decision c therefore only gathers ID
tokens from **headings** — forms like "F13a" in running text, and other
projects' IDs like the `F1–F26` in the table above, don't count.

**a. `AC<n>` in `work-item.md`.** That template numbers its own acceptance
criteria `### S1:` — the same namespace as `TEST-SCENARIOS.md`, so any `grep`
on `S<n>` is guaranteed to hit the issue itself. Not `A<n>`, and that
collision is sharper than it looks at first glance: `templates/ARCHITECTURE.md`
uses `A1` for architecture requirements, and tennis-admin has 24 `A<n>`
scenarios. If tennis-admin scaffolded that template, `A1` would mean two
things within one project — not a collision between projects, but within one.
Verified: `AC` doesn't occur in any of the four projects.

**b. One field name, `**Covers:**`**, in both directions; the token's prefix
says which link it is. Strict: start of line, comma-separated tokens
matching `^[A-Z]{1,2}[0-9]+[a-z]?$`. Both quantifiers come from reality, not
taste. The `[a-z]?` is there for `a2t-emails`' `S2b`; the `{1,2}` for
tennis-admin's `OP<n>` — that project uses `OP` for open points in both
`PRD.md` and `ARCHITECTURE.md`, and `O<n>` for weighed architecture options.
A grammar that rejects either one is unusable on day one in one of the four
projects. Only the field counts; that prevents false positives by construction.

**c. Don't hardcode `F`/`S` — check link integrity instead.** Collect the ID
tokens from the headings of `PRD.md` and `TEST-SCENARIOS.md`, and check that
every `Covers:` token resolves in the other set. This makes tennis-admin's
`R/A/B/P` work unchanged (the B-series was overlooked in an earlier
inventory — exactly the kind of mistake a hardcoded prefix list runs into),
turns tennis-invoicing's duplicate IDs into a **reported error** (a real
latent bug the original design didn't see), and gives a PRD without `F<n>` a
**warning**, not a hard error. A check that fails on day one in one of the
four projects is off by day two.

When Product adds a PRD ID before QA can add its covering scenarios, a
`**Covered by:** pending (#<issue>)` line directly under that heading allows
the commit-time check to pass with a warning naming the ID and issue. QA
removes the line when it commits the covering scenarios. Promotion's strict
`./check --no-tests` and CI reject any remaining marker; the existing merge
guard refuses a red CI check. In projects without CI, that guard warns and
passes, while the strict promotion check still rejects the marker.

*What this choice costs*: see "Known limitations" below (the OP5 case).

The scope is bounded by decision c itself: the collector only reads headings
from `PRD.md` and `TEST-SCENARIOS.md`. tennis-admin's `O1`–`O5` — weighed
architecture options, four of which were rejected — live exclusively in
`ARCHITECTURE.md` and therefore aren't collected. `Covers: O2` therefore
correctly fails to resolve and gets reported. This problem can only occur for
things that live in the two scanned files.

That's deliberately accepted in W17. A reference to a wrong-but-existing
target is a documentation error a human catches in review; a hardcoded
`F`/`S` list makes the check useless in two of the four projects. Three
alternatives were weighed and rejected, on the same ground each time — they
require per-project configuration that silently goes stale:

- **Per-prefix exclusion list.** Goes stale the moment a project starts using
  a new prefix.
- **Filter by file.** Excludes `ARCHITECTURE.md`, but decision c already does
  that; the `OP<n>` case lives in the PRD itself and remains.
- **Filter by section within the PRD**, e.g. only headings under
  `## Functionaliteit`. Attractive, and therefore checked: of the four
  projects, only tennis-admin uses a `## Open punten` section; the other
  three have no open-points section at all, and `templates/PRD.md` doesn't
  either — this repo itself uses `## Open questions`. So the section names
  already diverge before anything is built on them, and filtering on that
  would move the staleness from prefixes to heading text instead of removing it.

See *Known limitations*.

**d. Split by network dependency.** Link 1 (functionality → scenario) is
offline and lives in `templates/check-traceability.sh`, scaffolded like
`ci.yml`, invoked from the project's own `check`. Links 2 and 3 (scenario →
issue → PR) are **not an audit script**, but a **gate in `pre-merge-review`**:
that skill runs at exactly the moment before the merge, already has `gh` and
network, and already writes its findings into the PR. "Does *this* PR
reference an issue" is one `gh pr view --json closingIssuesReferences`.

Link 3 additionally gets a **hard block in CI**: a skill remains voluntary,
and the baseline proves what comes of that. On GitHub Actions,
`GITHUB_TOKEN` is available for free — the gh-auth argument that keeps links
2/3 out of the local `check` doesn't apply there — and the check only judges
the current PR, so it's just as retrofit-free as the gate.

That eliminates the retrofit problem: an audit over 27 issueless PRs would
fail forever; a gate applies from the next merge onward.

In a project that answers the `traceability-link-2` adoption row yes (#767),
link 2 also blocks at the merge guard, not only in `pre-merge-review`: a
scenario the PR under review adds that no issue's `**Covers:**` names is
refused, while gaps that already existed stay informational. Other projects
are unchanged.

**What link 1 reads (#760, A91).** A link-1 pass must mean the script read
what the project holds, so a gap it cannot read is a named error, not a
silent `traceability: ok`. A heading ID may be followed by whitespace, by
`:` or `.` and then whitespace, or directly by an em dash: `### F2: name`,
`### F2. name` and `### F2—name` are IDs; `### F1-name` and `### Fix 2: x`
are not. Nothing inside a fenced code block (backticks or tildes) is read:
a heading there is not an ID, a duplicate, a reference target or a place for
the pending marker, and a `**Covers:**` or `**Covered by:**` line there is
neither a field nor a marker and gives no finding. A fence that never closes
is an error naming its line. A line that looks like a coverage field but is
not one in the required form (no bold, the colon outside the bold, bulleted,
indented, lower case), a `**Covers:**` line with nothing after the label, a
field with an empty piece (for example a trailing comma), and a piece that
contains `<` but is not one whole `<…>` placeholder are each reported with
file, line and text.
A whole placeholder, including the scaffold's `<F<n>>`, is still skipped, so
a freshly scaffolded project passes with its usual warning. A missing
`PRD.md`, a missing `TEST-SCENARIOS.md`, a spec file that exists but cannot be
read or a project path that does not exist exits 1 instead of warning.
Adopters get this only after refreshing their scaffolded copy; the steps are
in A91 and the release notes. Link 2 reads the headings of `TEST-SCENARIOS.md`
by the same rule (A105): the IDs it lists are the IDs link 1 reads from that
file.

### F14 — Blocking edges in the issue templates

`**Blocked by:** #` / `**Blocks:** #` in `work-item.md` and `epic.md`.
Deliberately a plain field, since `gh issue view` already shows
`blocked-by`/`blocking`; native sub-issues would tie the convention to
GitHub Projects.

### F15 — Release mechanism

This repo has no tags, releases, `CHANGELOG.md`, or version field. This
release adds `CHANGELOG.md`, tags the merge point, and restores the stalled
`**PR:**` reference — which currently holds for 3 of 27 entries, since the
convention stalled right after being introduced. Plus a test that enforces
that permanently.

Adopted projects follow `main` live via symlink, so a tag is a human
reference point, not a pinnable version. *(Revised for consumers outside
TiesL's own use: W37 (#79) builds a pinnable consumer path on top of this tag
mechanism — see `CHANGELOG.md`, "Decided in W29 (#53)", decision 5. This —
following `main` live via symlink — remains TiesL's own model.)* The first CHANGELOG entry
documents the required action: **run `adopt.sh` again in every project on
every machine, and `adopt.sh --user` once per machine** — without that last
step, the user-level skill is missing and the updated `USER-CLAUDE.md` points
at something that isn't there (the same asymmetry described under F10).

### F16 — Deferred maintenance

- `a2t-emails`: no `WORKFLOW-ADOPTIE.md` (fill it in, don't freshly seed it
  with today's date — that would misrepresent when a choice was made).
- `a2t-emails`: an untracked `AGENTS.md`, a 15 KB **copy** of `WORKFLOW.md` —
  a second, drifting source of truth that will actively contradict the new,
  slim core. Remove it.
- `README.md`: "**five** non-functional questions" — there have been fifteen
  since `4821bac`.
- `tennis-registration`: a leftover branch `chore/sessionend-push-hook`.
- All four: refresh the anchors in the project PRDs (a companion task, not a
  blocker — `pre-merge-review` falls back to heading names and reports that
  the anchors are missing).

### F17 — Coverage outside the agentic loop

The guard from F7 is a `PreToolUse` hook, and it only ever sees what Claude
itself executes. The documentation describes the event as "before a tool
call executes" and names no other hook point; commands TiesL types himself in
his terminal are not a tool call and therefore never pass through it. That's
an inference from the documented scope, not a warning the documentation
itself gives — but it's conclusive: there simply is no mechanism by which
those commands would reach the hook. The same `git reset --hard` in TiesL's
own terminal window, in an IDE, or on a second machine without `adopt.sh`
goes through unchecked.

On a free private repo, server-side branch protection is unavailable (see
README.md, "What it costs, and where it doesn't hold"). Coverage there has
to come from three local-and-CI-based layers:

- **`templates/ci.yml` validates pull requests and `main`** (W24). The
  template used `on: push: branches-ignore: [main]` and therefore validated
  *neither* PRs *nor* `main` — just like this repo's own workflow, which had
  the same form. Every new project therefore starts weaker than
  `tennis-admin`, which has a hand-written `ci.yml` with `on: pull_request`
  and `push: branches: [main]`. The `pull_request` event is also needed to
  set up a check as a *required check* — the form that can actually block a
  merge. Fixing the template only helps new projects, so it comes with a
  `CHANGES.md` entry (`ci-on-pr-and-main`, `has-check-command`): existing
  projects would otherwise keep their weaker CI without anyone asking. That
  entry is separate from `ci-convention` — that answer covers *what* the
  workflow does, this one covers *when* it runs.
- **Git hooks in the project** (W26). A `pre-commit` and `pre-push` hook
  cover every tool on that machine. They reuse the decision logic from
  `hooks/git-guardrails`. Note what's actually reusable: a native
  `pre-commit` receives no command string, so the quote-aware tokenization
  from `read-command.py` is `PreToolUse`-specific by definition. What can be
  shared is the *rules* — which branch is protected, what the message says,
  which way out it names. That's narrower than "reuse the script," and W26
  must make that distinction explicit instead of assuming a simple reuse
  exercise. Limitation: git hooks are machine-local and don't travel with a
  clone, so a new machine only has them after `adopt.sh`. That's the same
  limitation as the existing hooks, and F6's outdated-adoption notice makes
  it visible. `pre-commit` does not run the full `./check` (#378): a project
  opts in by having an executable `check-commit` at its root, the fast static
  subset, which the hook runs under a 30 s budget (`COMMIT_CHECK_BUDGET`, a
  positive integer of at most six digits (1 to 999999 seconds), without a
  leading zero, checked once against the whole string; anything else,
  including an oversized value, is rejected, never clamped or read as a
  timeout). A
  static failure blocks, a timeout (TERM, a short grace, then KILL to the
  whole process group) lets the commit through with a warning, red tests never block, and
  the full suite runs in CI (`CHANGES.md` `ci-commit-check`).
- **CI detects commits on `main` that don't come from a PR** (W27). This is
  detection rather than prevention — the command has already run by then —
  but it's the only mechanism that works on every machine with every tool.
  The check only judges the incoming push, not the history: a retrofit that's
  red from day one teaches you to ignore the message.

The three layers are deliberately not interchangeable. W24 and W26 prevent,
W27 catches what slips through.

As of issue #377, the `pre-commit` hook runs the declared `check-commit`
without git's repo-local variables (cleared for that child process only,
via `lib/git-env.sh`), so a check that makes fixture git repos can't act on
the committing repo; git's own commit flow keeps them. If `lib/git-env.sh`
is missing, the hook warns and skips `check-commit` rather than run it
unisolated (S166, S167).

### F18 — Securing work without relying on the session end

The `SessionEnd` hook is currently the only automatic push. All work since
the previous session depends on it. Claude Code's documentation only says
that `SessionEnd` fires "when a session terminates," with a shared time
budget of 1.5 seconds, and names `clear`, `resume`, `logout`,
`prompt_input_exit`, and `other` as reasons. About a crash, a closed
terminal window, or a power outage it says **nothing** — so there's no
guarantee the hook runs then, and the budget also doesn't care how much
there still is to push. That silence isn't proof it goes wrong, but it is
reason not to make it the only safety net.

The commit block from F7 sharpens that further: block the commit on `main`
and ignore that message, and the work stays *uncommitted* — `SessionEnd`
then has nothing to push. Two additions close that gap on both sides:

- **Session start reports that `main` is checked out** (W23). The commit
  block only engages once work already exists; a notice at session start
  engages before that, while branching is still free. The guard blocks the
  commit, but not editing files — Edit, Write, `git add`, and `git stash`
  proceed normally. Purely informational: the hook mutates nothing and
  blocks nothing, and follows the same rule as the substantiation signal
  (exit 0, nothing on stderr).
- **Push as soon as something is committed** (W25). A `PostToolUse` hook
  pushes the current branch after a successful `git commit`. It's the same
  action `SessionEnd` already does, just earlier and more often. Under F76, the checked-out branch is the shared
  WIP branch, so these pushes checkpoint work without advancing the PR ref.
  `WORKFLOW.md` already prescribes "push regularly"; this makes that mechanical instead of
  something that has to be remembered. Without network or `origin`, it
  reports that and doesn't hold anything up.

### F19 — Issue-first branching (issues #212, #706)

Link 3 (`check-pr-issue-link.sh`, W19b) already hard-blocks a PR that
references no issue — but only at PR time, which is after the branch,
after the commits, sometimes after CI has already failed once with
nothing to report against (the concrete case that triggered this: a
session opened a PR with no issue behind it at all). The same gap F17
already named for destructive commands applies here too: catching a
problem late doesn't stop the work that happened before it.

**Decision:** the branch name itself carries the issue number —
`feature/<issue-number>-<short-desc>` / `fix/<issue-number>-<short-desc>` /
`wip/<issue-number>-<short-desc>` (#706 D7). The first two replaced the
previous `feature/<short-desc>` convention; F76 adds the WIP checkpoint
branch. Creating an issue first remains required. The numbered name makes
that link explicit, but mechanical enforcement does not guarantee existence:
D8 accepts the failed-lookup risk described below.

Enforcement follows F17's three-layer shape, adapted to what's actually
checkable at each layer (branch names don't survive a squash-merge, so
CI can't be the third layer here the way it is for F17):

- **`hooks/git-guardrails` (PreToolUse)** blocks `git checkout -b`/
  `git switch -c` for a `feature/`/`fix/`/`wip/` branch whose name doesn't match
  `^(feature|fix|wip)/[0-9]+-[a-z0-9-]+$`. When it does match, one `gh issue
  view <n> --json state` call permits OPEN and blocks a successfully
  observed non-OPEN state. A failed, empty or unavailable lookup warns and
  allows, including a nonexistent issue that produces such a failure.
  [maintainer decision D8](https://github.com/TiesL/spec-driven-guardrails/issues/706#issuecomment-7186930378) accepts option A
  and its risk from [panel-706-d1](https://github.com/TiesL/spec-driven-guardrails/issues/706#issuecomment-7186787989): a mistyped or
  invented issue number can pass with a warning whenever lookup fails.
  This is the fail-open pattern from F8; no verified-absence classification
  is required. D7 applies the same checks to feature, fix and wip.
  QA reconciles S97/S97b/S99 to this resolved boundary.
- **The native `pre-commit` hook** re-checks the same pattern, syntax
  only, on commits on `feature/*`, `fix/*` and `wip/*` — no network call, so this
  hook keeps its existing offline character, and it's the layer that
  covers branch/commit activity outside Claude Code (plain terminal, an
  IDE), the same coverage argument as F17.
- No CI layer: unlike F17's destructive-command case, a branch name is
  local metadata that doesn't reach a PR's merged history, so there's
  nothing for CI to detect after the fact. The two hook layers above are
  the whole mechanism.

Both hooks share the pattern and message text via `hooks/rules.sh`
(`BRANCH_ISSUE_PATTERN`, `REASON_BRANCH_NO_ISSUE`) — the same
one-source-of-truth arrangement F17 already established for
`MAIN_BRANCH`. Same escape hatch as every guard here:
`CLAUDE_WORKFLOW_GUARDRAILS_OFF=1`.

Plain checkout/switch of an existing branch does not invoke creation-time
validation. Native commit-time syntax checks still apply, including to a
pre-existing malformed WIP branch after D7. Release and unrelated branch
families remain outside issue-first validation; main's separate protections
and the native unborn-HEAD exception remain. F76 does not add a green-push
check to either hook.

Preservation evidence is source lookup, not a test-pass claim: at supplied
main `255040eb0802798a2f81ff408be4008826873b61`, `hooks/rules.sh`,
`check_branch_creation` in `hooks/git-guardrails` and `hooks/pre-commit`
select feature/fix only. The lookup warns/allows on nonzero or empty output.
QA must run `./test/run.sh s96_s101` and `./test/run.sh s12_` on the actual
PR/main merge base and candidate, recording both SHAs. Expect preserved
feature/fix results, plain checkout/switch and unrelated-branch allowances,
main protection and escape-hatch behavior; add both creation forms and
native coverage for WIP separately. Reconcile the nonexistent-issue row to
D8's failed-lookup warn/allow boundary; no preservation pass is claimed.

### F20 — Epic auto-close (issues #219, #683)

An epic (`templates/ISSUE_TEMPLATE/epic.md`) stays open until every work
item under it is done, then someone has to remember to close it by hand —
found concretely with issue #211: both its work items (#212, #213) closed
via PR #214, but the epic itself sat open until TiesL noticed. The same
"don't rely on memory, build the mechanism" reasoning as F19.

**Mechanism**: `.github/workflows/epic-auto-close.yml` triggers on
`issues: closed` and calls `epic-auto-close.sh` with the closed issue's
number. That script extracts `**Epic:** #<n>` from the closed issue's body
(the field `templates/ISSUE_TEMPLATE/work-item.md` already asks every work
item to fill in), and — if the named epic is still open — lists every
issue in the repo whose body names that same epic (`gh issue list --json
number,state,body`, filtered locally). If none of them are open anymore,
the epic closes, with a comment naming which issues were checked. Before
closing, the script checks whether the epic is managed through a release
branch: if a remote branch `release/<N>-<slug>` exists, or an open
same-repository PR with head `release/<N>-<slug>` and base `main` exists
(exact epic number), the epic stays open, because GitHub closes it natively
through `Closes #N` in the release PR. If either query fails, the epic stays
open and the script exits non-zero (#683).

**Deliberately not the epic's own "Work items" checklist.** That section
is for human readability and can drift — #211's checklist was never filled
in at all, yet the mechanism still needs to work from #211's own history.
The work item's `**Epic:** #` field is the one signal guaranteed to exist
by the template; same "only the field counts, not prose" rule
`check-traceability.sh` already applies to `**Covers:**`.

No fail-open the way the merge guard (F8) has one: this runs after the
fact, on its own event, and a missed close is recoverable by hand (as #211
was) — nothing here blocks other work if it errors. Repo-local for now;
scaffolding this to adopted projects (`templates/` + a `CHANGES.md` entry)
is a deliberately separate, later decision (#219's own "Out of scope").

### F21 — Merge guard: block a stray commit-level Closes (issue #223)

**Detects, deliberately, rather than preventing at the source** by forcing
an explicit `gh pr merge --body`/`--subject` on every merge. Controlling
the squash message only closes the *default-concatenation* path — someone
still has to remember to pass `--body`, and a hand-written `--body` can
just as easily carry a stray keyword by mistake (this repo's own PR #224,
which built this check, did exactly that in its *description*, not a
commit — see the Technical debt row below). Detection over the PR's
`closingIssuesReferences` versus its commits catches every source at once,
regardless of how the merge is invoked, instead of relying on a
convention that only covers one specific path and still needs the same
detection logic behind it to be worth anything.

`gh pr merge --squash` composes the squash commit's message from *every*
constituent commit by default, not from the PR's own title/body — a fact
that bit this repo concretely: PR #217 had an intermediate commit reading
"Closes #218" (a note-to-self about separate, still-unfinished follow-up
work), the PR's own title/body never mentioned #218, but the squash-merge
commit carried the concatenated commit list onto `main` anyway, and GitHub
closed #218 for real. Only caught by chance and had to be reopened by
hand.

This is the flip side of a fact `WORKFLOW.md` already documents (F8's
context, "Wrapping up" step 1): `closingIssuesReferences` — what link 3
checks — comes only from the PR's title/body while the PR is open. Once
merged, a commit-level closing keyword becomes real regardless of what the
PR itself intended.

**Mechanism:** a new, third check in `hooks/git-guardrails`,
`check_stray_closes_guard`, run from `check_merge_guard` after the
existing review-marker and CI checks (F8). Fetches the PR's own
`closingIssuesReferences` and every constituent commit's message (`gh pr
view --json closingIssuesReferences,commits`), scans the commits for
GitHub's own closing-keyword grammar (`close(s/d)`, `fix(es/ed)`,
`resolve(s/d)`, case-insensitive, followed by `#<n>`), and blocks the merge
if any referenced issue isn't also in the PR's own `closingIssuesReferences`
— naming the issue and the offending commit.

**Same gate, not an independent switch.** First implemented as a
separate, top-level check with its own escape-hatch logic — reverted
after it broke S18: `CHANGES.md`'s `quality-review-before-merge` entry
already establishes that a substantiated `no` disables *every* check in
this gate at once ("this isn't an independent on/off switch, since it's
the same gate" — written for `ci-gate-on-merge`, equally true here), and
S18 asserts, as a hard requirement, that `no` means **zero** `gh` calls
from the merge guard at all. `check_stray_closes_guard` therefore lives
inside `check_merge_guard`, inheriting both that early return and the
`merge_guard_off` escape hatch (AC6) from the caller — no separate check
of its own. Same fail-open rule as every other check in this guard: no
`gh`/network, or an unreadable response, means a loud warning and the
merge proceeds.

### F22 — No SIGPIPE/pipefail race, as an ongoing check (issue #218)

`printf '%s' "$var" | grep -q ...` under `set -o pipefail` races: `grep -q`
exits as soon as it matches, which can `SIGPIPE` the still-writing `printf`
before it finishes, and `pipefail` then reports that `SIGPIPE` exit as the
pipeline's failure instead of `grep`'s real, successful one — a value that
genuinely matches gets wrongly reported as not found. Found while
parallelizing the test suite (#216/#217): rare at low concurrency (the
write is tiny, usually finishes before `grep` even starts reading), much
likelier under the CPU contention parallel workers create. Ten instances
remained after the three that broke CI were fixed directly in #216/#217
— two in production scripts (`pending-changes.sh`, `scenario-gate.sh`),
eight in test cases.

**Fixed at all ten, plus two more** (`hooks/git-guardrails`,
`hooks/pre-commit`) that `check-no-sigpipe-race.sh` — the new check itself
— found on its very first run: added by F19 (issue-first branching, #212)
*after* #218 was filed, direct proof of the "easy to reintroduce by habit"
risk #218's own description named.

**Any producer, not just printf/echo — found the same way, one review
round later.** The check's own pre-merge-review (PR #226) found a live,
undetected thirteenth instance the PR itself was supposed to eradicate:
`pending_ids "$project" | grep -qx "..."` in
`test/cases/r8_retirement_stays_grepable.sh`, where `pending_ids` ends in
`sort` — a producer, just not `printf`/`echo`. The race is structural to
*anything* piped into an early-exiting `grep -q` under `pipefail`, not
specific to those two commands. Generalizing the check's own pattern
surfaced two more gaps in its first version: a combined flag cluster
(`-qx`, `-qF`, ...) wasn't matched (only a bare `-q`, or `q` as the last
character), and a pipe split across a backslash-continued line wasn't
either. Fixed, with `||` (boolean or between two independent, file-reading
greps — no producer, no pipe at all) explicitly not a false positive,
verified against real instances already in `adopt.sh` and
`s85_migration_reported_per_row.sh`.

**Ongoing check, not a one-time cleanup** (#218's AC3): this repo prefers
a mechanism over relying on a habit not slipping, the same reasoning
behind every other guard here. `check-no-sigpipe-race.sh` scans every
`*.sh` file plus extensionless bash/sh-shebanged scripts for the pattern,
excluding comment lines (a line documenting the anti-pattern, as several
fixed files now do, must not itself trip the check) and its own source.
Wired into `check` as a hard error, gated on the script's own presence —
same pattern as `check-no-dutch.sh` (S88) and `check-traceability.sh`
(link 1).

### F23 — The pre-merge-review marker is pinned to a commit SHA (issue #225)

Two related problems, one fix. **Problem 1** (existed regardless of
timing): the merge guard's marker check only checked whether the literal
string `<!-- pre-merge-review:done -->` appeared anywhere in the PR's
comments, not whether it was posted for the PR's *current* HEAD commit —
a commit landing after the marker (a last-minute fix, or a fixup after a
red CI) still got a stale marker accepted. **Problem 2**: `WORKFLOW.md`
had the review wait for CI to go green specifically to avoid problem 1 —
running earlier, in parallel with CI, risked exactly that staleness if CI
then failed and a fix commit followed. That serialization cost real time
on every PR: CI (F22) then review (2-5min) in full
series.

**Mechanism**: the marker becomes `<!-- pre-merge-review:done
sha=<commit-sha> -->` (`pre-merge-review`'s own `gh pr view --json
headRefOid` at review time). The merge guard (`check_merge_guard`) now
fetches `comments,headRefOid` in one call, parses the marker's `sha=` via
python3 (not a substring match — needs a real comparison), and blocks
unless some comment carries a marker whose sha equals the PR's *current*
`headRefOid`. stdout/stderr kept separate before parsing — the same
stream-contamination hardening as `check_ci_guard` (issue #81) and
`check_stray_closes_guard` (PR #224's own review), now needed here too
since this check moved from a substring case match to real JSON parsing.

**Fixing problem 1 removes problem 2's reason to wait.** Once a stale
marker is structurally rejected, running the review immediately —
alongside CI, not gated on it — is safe: whichever finishes first, a
commit landing afterward (whether the review or CI ran first) simply
requires a fresh review before merge, by construction. `WORKFLOW.md`'s
"Wrapping up" and the `pre-merge-review` skill both changed: review starts
as soon as the PR is open; the CI-watch cadence from issue #215 (5min then
1min) moved to where it now actually applies — knowing when it's safe to
ask for merge confirmation, not when to start the review.

### F24 — No apostrophe closing a `python3 -c '...'` block early (issue #228)

A bash *single-quoted* string has no escape mechanism at all — a literal
apostrophe anywhere inside a `python3 -c '...'` block (ordinary English
prose, e.g. a comment reading "PR #227's own pre-merge-review") ends the
string right there. Everything after is reparsed as bash code, with no
error until a syntax mismatch surfaces somewhere later in the file, often
at a completely unrelated line — exactly what happened building F23 (issue
#225): the resulting break in `hooks/git-guardrails` blocked every `Bash`
tool call in the session, since this repo adopts itself and that file is
also the session's own `PreToolUse` hook. Recovered only by reading the
file blind and manually counting quotes until the apostrophe surfaced.
Recorded as Technical debt at the time, with this issue as the trigger.

**Mechanism**: `check-no-quote-break.sh`, wired into `check` the same way
as `check-no-sigpipe-race.sh` (F22) — gated on presence, a visible skip
line (not a silent one) without `python3`. Doesn't need a real bash/python
parser: every `python3 -c '...'` block in this codebase closes on a line
whose *first* non-blank character is the closing `'` — checked across
every existing instance (`hooks/git-guardrails` ×3, `epic-auto-close.sh`,
two different closer shapes) before relying on it. Bash itself closes a
single-quoted string at the first `'` it finds after the opener, no
exceptions, so scanning forward from the opener for the first line
containing a `'` and checking whether that quote sits at the line's very
start tells us whether bash's real close point matches the block's
visually-obvious intended one. An apostrophe in ordinary prose is never
the first character of its line, since it always follows a word character
("it's", "#227's") — that's what distinguishes an accidental break from
the real, intended closer.

**Found live during its own development**: an early test fixture used
`print('hi')` — a single-quoted Python string literal, itself invalid
inside this exact bash construct for the same underlying reason — and the
new checker correctly flagged its own test fixture before the test was
even finished, one more direct demonstration of the class of bug it
exists to catch.

### F25 — `check-traceability.sh` stays in sync with `templates/` (issue #230)

`check-traceability.sh` (this repo's own root copy) and
`templates/check-traceability.sh` (scaffolded into adopted projects) are
meant to be identical — nothing enforced that, and they drifted silently
twice: #147 wired the root copy into this repo's own `check` at all
(until then it was unused, so drift went unnoticed by construction), and
#167 found and fixed one real drift the disconnection allowed (the root
copy had gone untranslated — Dutch identifiers and prose — while the
template had already been translated). Recorded as Technical debt.

**Mechanism**: a plain `diff -u` between the two files, inline in `check`
(not a separate `check-no-...sh` script — small enough that delegating it
would add indirection without adding anything), gated on both existing so
a project without `templates/` (fully adopted, no longer carries the
scaffold source) isn't affected.

### F26 — `model-choice`: capability/cost-aware model selection at every stage (issue #196)

`pre-merge-review`'s "Model choice" section already established one
instance of a principle: the reviewer must use a model different from,
and at least as capable as, the model that wrote the reviewed change
(#244 — same model only with an explicit, recorded exception), and,
within that floor, the most cost-effective choice. That principle applied
at exactly one point in a work item's life. This generalizes it to every
artifact-producing stage anticipated by the multi-agent epic (#65) —
Discovery, Planning, Test authoring, Implementation, Review — before #65
moves from exploration into concrete work items.

**The rule stays relative, never a hardcoded name.** A floor is stated as
what a stage's output has to survive ("can write a test that actually
falsifies a wrong implementation"), never as a model name or tier
("mid-tier", a specific model ID). Tiers shift as models are introduced;
a name written into a skill today is stale the moment a new one ships.
Every later stage anchors its floor to the stage before it, the same way
Review already anchored to Implementation. The one stage with no
predecessor — Discovery — floors directly on the task's own demands
instead, described the same qualitative way.

**Visibility tightens.** Every stage records which model handled it
(no effort since #424), always — not only when it deviates from what's
obvious, which was `pre-merge-review`'s old bar. `pre-merge-review`'s own
"Model choice" section is replaced with a cross-reference to the new
`model-choice` skill, so there's one canonical statement instead of two
that could drift apart.

No behavior change to existing single-agent-per-stage practice — this
documents the principle so #65's future orchestration has it ready-made.

### F27 — Machine-readable model-record markers (issue #241 AC1)

`process-model-choice` was unenforceable in practice: only the Review
stage ever recorded a model in `portfolio-mgt-agents` (#238);
Discovery/Planning/Test/Implementation never did, and the skill's prose
instruction had no mechanical check behind it. Each stage now carries a
`<!-- model-record: stage=<Stage> model="..." -->` marker (effort left the marker in #424).
`model-record-gate.sh <pr-number>` checks the PR description, PR comments
and reviews, and the comments of every issue it closes for all five stages.
Stage records evidence the declared stage, not the role actually running;
F40 limits what the dispatch hook checks about that declaration.
As amended by #427 (A31a, A37), it reads live candidates through
`rec_scan_bundle`: only `ok` records count as stage presence. Every
near-miss is named once, including its stage (`?` if unreadable); quoted
records count as neither evidence nor near-misses. `no record found for
stage X` means no `ok` record for X exists anywhere in the fetched bodies.

For each stage, latest means the newest candidate (`ok` or near-miss) by
comment `created_at` or review `submitted_at`. The description counts at
the PR's `created_at`, never `updated_at`; description edits are not tracked.
Equal timestamps use source order issue, description, comments, reviews;
within one body the later same-stage line wins. A latest near-miss is named
and produces `model-record: the latest stage=<S> record is unreadable, so
no earlier record is used`; dependent floor and floor-basis checks are
skipped, with no fallback to an earlier `ok`. An earlier `ok` still counts
as presence. The latest `ok` Review needs a non-blank `floor-basis` (F39).
Fetch/reader failures and missing closing references follow F38; without
`gh` the gate remains fail-open with a warning. #427 changes the gate,
while #428 moves the staleness consumer and #429 moves the collector to
the same record-v2 latest-candidate semantics.
The collector's inter-issue conflict rule remains unchanged.

### F28 — Machine-readable finding-carryforward markers (issue #241 AC2)

A review finding could silently vanish between fresh-context rounds with
nothing to catch it — `portfolio-mgt-agents` PR #4: round 1 flagged a
missing entry, round 2 never carried it forward, merged 17 seconds later.
Every finding now carries its own
`<!-- finding:<slug> status=open|resolved -->` marker.
`finding-carryforward-gate.sh <pr-number>` compares every Review round with
the one immediately before it (issue #421, #426) and reports any slug a
round left open that doesn't reappear (as still-open or resolved) in the
next one; a slug is the maximal run of non-whitespace characters after
`finding:`, and a round mentions it only when it carries exactly that token
(`finding:abc` is no mention of `ab`, #453). A report is cleared by any later round that mentions the slug,
open or resolved, so a slug is reported only while the latest round that
mentions it leaves it open and is not the last round; each line ends with
` (round <k>)`, the round that dropped it (A37b). A round is the one definition shared with `review-rounds.sh`
(F42): a PR comment or a PR review, so a request-changes round without a
`pre-merge-review:done` marker counts. It reads the PR over REST only
(comments and reviews). With fewer than two rounds nothing is reported;
without `gh`, or when a fetch or a read fails, it warns and fails open.

### F29 — The 4th traceability link: issue structure (issue #242)

Links 1-3 (F13) check PRD↔scenario, scenario↔issue, and PR↔issue — none
of them look at the issue's own shape. `portfolio-mgt-agents` had issues
with no epic/work-item structure at all: no `AC<n>` heading, no
`**Covers:**` field, no linked work items. `issue-structure-gate.sh
<pr-number>` closes that gap, run from `pre-merge-review` like links 2/3:
for every issue a PR closes, a work item missing its `AC<n>` heading or
`Covers:`/pre-migration `Dekt:` field is a finding (one per missing
piece); an epic whose Work items list has no real `#<n>` entry (only the
unfilled template placeholder) is a finding. A well-formed issue produces
none. Fails open without `gh`.

An issue that is not a work item (OR3), such as the adoption PR's issue
(#759), is exempt when its own comments carry a valid `pipeline-override`
record with `scope="not-a-work-item"`, posted with `pipeline-override.sh`.
The gate then prints one line instead of the link-4 findings:
`issue-structure: #<n> is marked not-a-work-item by a pipeline-override record; link 4 skipped`.
Only the issue's own comments count, never the PR description, PR comments,
reviews or another issue. A `single-session` record does not exempt. If the
comments cannot be read, the findings are still printed and the failure is
warned about (A90).

### F30 — `adopt.sh` untracks a managed path already tracked before adoption (issue #243 AC2)

`CLAUDE.md` committed as a real, tracked file before `adopt.sh` ever ran
made `write_gitignore_block`'s entry a no-op retroactively — git doesn't
stop tracking a path just because it later appears in `.gitignore`.
`untrack_managed_paths()` runs `git rm --cached` on any of the three
managed paths (`CLAUDE.md`, `.claude/settings.json`, `.claude/skills/`)
already tracked, keeping the working-tree file (now the real symlink
`adopt.sh` creates, never deleted) and letting the `.gitignore` entry
actually take effect. A project where a path was never tracked is
unaffected.

### F31 — `adopt.sh`'s symlink install survives a relocated checkout (issue #56/W32)

`adopt.sh` points `CLAUDE.md` at `$SPEC_DRIVEN_GUARDRAILS_DIR/WORKFLOW.md`
and `.claude/settings.json` at its `settings/session-hooks.json` — both
absolute symlinks, so a relocated checkout (a rename, a move) leaves
every already-adopted project's symlinks dangling until `adopt.sh` runs
again with the new location. Two things make that recoverable rather
than a silent trap. First, re-running `adopt.sh` from the new location
repoints both symlinks in one action, retroactively, no matter how many
projects or machines are affected — a third run after that is a no-op.
Second, a dangling `.claude/settings.json` (the checkout moved, but a
project hasn't re-adopted yet) reports itself loudly at session start
— "doesn't exist... run adopt.sh again" — instead of silently running no
hooks at all, which is worse than an error: nothing would otherwise
indicate the guardrails had gone quiet. A healthy symlink, or a project
that was never adopted, stays silent either way — this is a diagnostic
for exactly the broken-symlink state, not a general adoption check.

### F32 — `test/cases` file ↔ `TEST-SCENARIOS.md` heading, enforced 1:1 (issue #260)

The same mistake happened twice: a new `test/cases/s<n>_*.sh` file gets
numbered without checking `TEST-SCENARIOS.md`'s actual existing scenario
numbers, colliding with an unrelated pre-existing heading — #241/PR #249
hit it, #250/PR #259 hit it again for four earlier files, both times
caught only by hand during `pre-merge-review`. Nothing mechanical checked
the correspondence at all: `scenario-gate.sh` (link 2) checks headings
against issue `Covers:` fields, never against test-file names;
`check-traceability.sh` (link 1) checks PRD-functionality ↔ scenario
headings, not scenario-to-file correspondence.

`check-scenario-file-sync.sh` closes that gap, wired into `check`. Ground
truth for which IDs a file covers is its own header comment (the line
right after the shebang) — `# S19-S23 — ...` (a range, hyphen), `# S52,
S53, S59 — ...` (a discrete list, comma), prefixes may mix (`# T1, T2,
S30 — ...`) — not the filename, which is a human mnemonic only (a
range's filename typically names just its two endpoints). Reports, and
fails, on: a file claiming an ID with no matching heading; a heading
with no file claiming it; the same ID claimed by more than one file; the
same heading appearing more than once. A heading whose very next line is
exactly `**Review-only:** no test case (#<issue>)`, or `**Review-only:** no
test case; guarded by <ID>[, <ID>]... (#<issue>)`, is a review-only
scenario and needs no claiming file; each `<ID>` names a tested scenario
that guards the rule instead, and the check still reports, and fails on, a
marked heading that a file still claims, a named `<ID>` that is not a
heading some file claims, an `<ID>` named twice in one marker, a marker
anywhere but the line right after a heading, and a malformed near-miss of
the marker line. Which scenarios may carry the marker follows the rule
"Which criteria get a test" in the `write-spec` skill: a criterion that
only fixes text gets no case file when it is information, when losing it
would change nothing an agent does, or when a named guard covers it (a
whole-file freeze alone is no guard for a high effect, one that Review
would not see); an instruction with an effect that nothing guards is
enforced by a script or gate, or gets a row in the one shared rule check,
S1298, which tests its meaning, not its exact words. In doubt, a sentence
counts as important (#1022). A curated `pending_excluded` list
(same two-tier pattern as `check-no-dutch.sh`) exempts genuinely
pre-existing orphan headings found while building this check but out of
its own scope to resolve — tracked in #272, shrinking as each is
resolved.

Building this check surfaced the pre-existing S78/S79 gap this issue's
own AC2 names (fixed directly, given real F31), plus seven more (#272).

### F33 — `wait-for-ci.sh` enforces the CI-polling cadence as a script, derived from real CI durations (issues #265, #562)

`WORKFLOW.md`'s merge step stated a CI-polling cadence (issue #215: a short fixed interval produces a dozen-plus premature "still pending" checks) as prose, and later as fixed numbers (5 minutes, then 1 minute) that went stale once CI got slower (#562). The rule already lived in always-loaded context, so the gap wasn't discoverability — an agent could still improvise a different interval ad hoc, the same "agreement in prose, mechanism in a script" gap `check-pr-issue-link.sh`/`check-main-via-pr.sh` already closed for links 3 and W27.

`templates/wait-for-ci.sh` (scaffolded alongside those two, same has-check-command gate — meaningless without CI to poll) derives its timing from the median duration (`updatedAt - createdAt`) of the last 10 successful runs of the `CI` workflow (`WAIT_FOR_CI_WORKFLOW` overrides the name): it waits 85% of that median without checking at all, then polls `gh pr checks` every 5% of it (never less often than every 30 seconds) until every check reaches a terminal state, printing each check's name and state and exiting non-zero if any of them didn't pass. With fewer than 3 successful runs, or when the history can't be read, it says so on stdout and uses 5 minutes then 1 minute. `WAIT_FOR_CI_INITIAL_WAIT` and `WAIT_FOR_CI_POLL_INTERVAL` take precedence over both. Deriving the timing never changes the exit code. Kept in sync with its root copy the same way as `check-traceability.sh` (#230's own pattern, extended here). `WORKFLOW.md`'s merge step directs its use directly instead of describing the interval only as prose.

### F34 — `compliance-evidence.sh` collects pre-existing OQ9 evidence for one work item (issue #296)

Read-only script: given a PR number, gathers pre-existing evidence for
each of the six decided compliance gates (OQ9, `PRD-MULTI-AGENT-WIP.md`
§6) and renders the Gate/Status/Evidence table to stdout. Implements the
decided OQ9 report shape; does not reopen it. No posting, no judgment, no
new dependencies — same category as `check-traceability.sh`/
`wait-for-ci.sh`.

`compliance-evidence.sh` at repo root (dogfood-only — not under `skills/`
or `templates/`, no propagation to adopted projects for this epic; not
invoked by `./check`, only its tests are, since it needs `gh`/network and
`./check` must stay usable with no GitHub credentials). Status vocabulary
is closed to four values — `evidenced`, `not-evidenced`,
`unverifiable-from-artifacts`, `indeterminate` — with `indeterminate`
reserved for an artifact that was found but can't be interpreted
(malformed marker, unknown CI bucket, a failed sub-lookup), kept
distinct from `not-evidenced` (no artifact at all) because the reader's
next action differs.

As amended by #429 (A31a, A32a, A34a, A37), the collector keeps
raw bodies in U+001E-separated bundles, scans each bundle once through
`rec_scan_bundle`, and caches the result. Only strict whole column-0 `ok`
records with a model evidence a stage. Quoted candidates count as neither
evidence nor near-misses; the cached `quoted` class preserves #308's
“marker-shaped text appears but only quoted” suffix and `not-evidenced`
verdict. Inline records with prose are near-misses: an inline-only stage
is `indeterminate` and names the near-miss, reversing #308 AC3 for
model-record stage evidence only. Done and finding markers remain outside
A31/A34a. S151 Q6 is the inline `pre-merge-review:done` gate-3 regression
and stays `evidenced`; #429 AC4 requires a separate inline Planning
model-record control, not a change to Q6.

For each stage, the latest candidate (`ok` or near-miss) decides, ordered
by comment `created_at` or review `submitted_at`. The PR description
counts at the PR's `created_at`, never its edit time. Equal timestamps
use source order issue, description, comments, reviews; within one body
the later same-stage line wins. A latest near-miss gives gates 1 and 2
`indeterminate`, with no fallback to an earlier `ok`. Gate 1 reads presence
and the model from `ok` records. Gate 2 reports the same normalized model
as `evidenced` on the model-only floor, and different models as
`unverifiable-from-artifacts`. The inter-issue conflict rule remains
unchanged, keyed on normalized model. This verifies artifact syntax and
comparison, not emitter provenance, model identity or capability, agent
identity, or the truth of a recorded basis.

#429 removes the old reader and the copied-reader debt. The T1 lint guards
one definition of record parsing and Markdown helpers and rejects
instructions to pass the retired effort flag; it is a lint that can be
evaded. Full CommonMark parsing remains outside this slice.

**Locale** (issue #423, A32c). The four scripts that read text from GitHub
(`skills/pre-merge-review/model-record-gate.sh`, `compliance-evidence.sh`,
`role-label-staleness.sh`, `review-rounds.sh`) run `export LC_ALL=C` as their
first statement, so every command they run, and bash's own matching, uses the
C locale. The two text-reading libs (`lib/markdown.sh`, `lib/model-record.sh`)
are sourced, so they cannot set process state. Every external text command in
them (awk, grep, sed, tr, cut, sort, uniq) carries the per-command prefix
`LC_ALL=C`, and grep is always called as `grep -a`. A static test (S235)
enforces both rules. The other libs (`changes.sh`, `git-env.sh`, `nfr.sh`) do
not read GitHub text and are outside this rule.

This single heading exists as the narrow, stated exception to normally
not touching `PRD.md` mid-epic (issue #296's non-goals; origin:
`ARCHITECT-REPORT.md` D3 option (a), accepted by Product) — it's routine
traceability wiring for real new functionality, not premature promotion
of the WIP design: `check-traceability.sh` enforces `Covers:`
bidirectionally, so `S150` can't resolve without an `F34` heading here.

### F35 — `role-label-staleness.sh` detects `role:<name>` label staleness for one issue (issue #315)

Read-only script: given an issue number, finds the issue's current
`role:<name>` label (if any) and every PR that closes it, extracts each
source's `model-record` stage markers (skills/model-choice/SKILL.md), and
reports whether the label is stale relative to the latest evidenced
stage — Discovery < Planning < Test < Implementation < Review, the same
fixed order that skill's own "Per-stage floors" table already fixes. A5
(`ARCHITECTURE-MULTI-AGENT-WIP.md`) decided the label is a traceability
record the orchestrator updates by hand, never state an execution
mechanism reads back; this script only ever informs a reader when that
record has fallen behind, never blocks or edits anything.

`role-label-staleness.sh` at repo root (same dogfood-only placement as
`compliance-evidence.sh` — not under `skills/` or `templates/`, no
propagation to adopted projects for this epic; not invoked by `./check`,
only its tests are, since it needs `gh`/network and `./check` must stay
usable with no GitHub credentials). Status vocabulary is closed to four
values — `not-started`, `in-sync`, `stale`, `indeterminate` — with
`indeterminate` reserved for two-or-more `role:<name>` labels at once, a
live candidate with no recognized stage, a latest same-stage candidate
that is a near-miss (including a malformed or missing-model candidate),
or a PR lookup failure that leaves the evidence set provably incomplete
in a way that could still change the verdict; a label at or ahead of the
latest evidenced stage is `in-sync`, never `stale` — the label tracks the
active phase, not the last completed one.

As amended by #428 (A31a, A32a, A37), the script scans each bundle once
through `rec_scan_bundle` and caches the output. Only strict `ok` records
with a model evidence a stage; quoted candidates count as neither evidence
nor near-misses. For each stage, the latest candidate (`ok` or near-miss)
decides, ordered by comment `created_at` or review `submitted_at`; the PR
description counts at the PR's `created_at`, never its edit time. Equal
timestamps use source order issue, description, comments, reviews; within
one body the later same-stage line wins. A latest near-miss is named and
makes the result `indeterminate`, with no fallback to an older `ok` record.
In particular, S152 F-5's `<!-- model-record: stage=Review-->` without a
model changes to `indeterminate` (#428 AC1), and a newer Review near-miss
over an older `ok` Review is `indeterminate` (#428 AC4). Collector migration
and its unchanged inter-issue conflict rule remain #429's scope.

This single heading exists as the same narrow, stated exception `F34`
above already used (that exception's origin is issue #296's non-goals
and `ARCHITECT-REPORT.md` D3 option (a), accepted by Product for `F34`
itself; applied here to real new functionality again, not premature
promotion of the WIP design): `check-traceability.sh` enforces `Covers:`
bidirectionally, so `S152` can't resolve without this heading.

### F36 — `classify-review-depth.sh` classifies a PR quick/thorough by Reviewer's six trigger categories (issue #328)

Read-only script: given a PR number, reads its changed-file paths and its
own title+body text, matches the paths always, and the title+body text
only when the changed-file list holds at least one non-Markdown file
(`.md`/`.markdown`, any case; an empty list keeps prose; a Markdown-only
PR such as a template change is classified on paths alone; issue #761,
A75), against Reviewer's existing six
security-review trigger categories (`skills/
role-contracts/SKILL.md`'s "Security review triggers" table — Auth/
session, Secrets/credentials, Deploy/CI configuration, Infrastructure as
Code, Sensitive/personal data, Untrusted input), and prints `review-depth:
quick` or `review-depth: thorough (<matched categories>)` — no new risk
taxonomy, no size/files-touched dimension (A13 in
`ARCHITECTURE-MULTI-AGENT-WIP.md` explicitly rejected the latter). An
optional `--force-thorough` flag classifies `thorough` even with zero
category matches, evidenced as `(forced)` rather than a false category
claim, so the mechanism has a real, dogfoodable caller before issue #307
decides on any default-on rule; on a real match, the override is strictly
additive and never masks the genuine matched category names.

A REST call failure (changed-files or title/body lookup) fails open
toward `thorough`, not `quick` — the inverted direction from every other
gate in this repo, since this classifier's only purpose is triggering
*extra* scrutiny and an unreadable diff/description is exactly the case
with the least evidence to rule a category out. `gh` missing from `PATH`
entirely is a harder, distinct failure (non-zero exit, nothing on
stdout), never folded into that same fail-open behavior, so a caller can
tell "no answer" apart from "got an answer, chose caution."

`classify-review-depth.sh` at repo root (same dogfood-only placement as
`compliance-evidence.sh`/`role-label-staleness.sh` — not under `skills/`
or `templates/`, no propagation to adopted projects for this epic; not
invoked by `./check`, only its tests are, since it needs `gh`/network and
`./check` must stay usable with no GitHub credentials). The script also
defines and exposes (`--lens-adapter-count`) `LENS_ADAPTER_COUNT`, the
fixed number of generic lens-Adapter forks `skills/pre-merge-review/
SKILL.md`'s thorough-mode dispatch prose adds on top of Reviewer when the
verdict is `thorough` (A13) — a single named, testable seam for that
constant, so a future prose edit that lets the two numbers drift apart is
a test failure, not a silent mismatch. The classifier's own stdout never
prints this constant, or any other count/multiplier, on a `thorough`
verdict — only matched category names (or `forced`/`lookup-failed`).

This single heading exists as the same narrow, stated exception `F34` and
`F35` above already used (origin: issue #296's non-goals and
`ARCHITECT-REPORT.md` D3 option (a), accepted by Product for `F34`
itself; applied here again to real new functionality, not premature
promotion of the WIP design): `check-traceability.sh` enforces `Covers:`
bidirectionally, so `S154` can't resolve without this heading.

### F37 — The multi-agent workflow is adoptable, opt-in (issue #369)

v0.2.0 shipped the five-role pipeline as something only this repo used:
the role contracts lived under `wip/`, which `adopt.sh` doesn't install,
and `CHANGES.md` had no entry, so `pending-changes.sh` asked an adopted
project nothing. An adopting project that tried to take up v0.2.0 found
it "not adoptable yet". This feature closes that gap without adding an
orchestrator: the offer stays contracts plus read-only evidence.

What an adopted project can do afterwards:

- **Be asked.** One `CHANGES.md` entry, `process-multi-agent-roles`,
  `Default: question` (no general preference: it multiplies agent
  sessions per work item and has only been run on this repo), `Applies
  if: always`. Every adopted project sees it as pending at its next
  session; `question` rows never seed at adoption.
- **Dispatch the five roles from its own checkout.** `role-contracts`
  lives under `skills/`, so `adopt.sh` symlinks it like every other
  skill. Every pointer in it resolves from an adopted project: methods it
  relies on are named as installed skills (`grilling`,
  `codebase-design`, `model-choice`, `tdd-seams`, `pre-merge-review`),
  not as paths into this repo's `prep/.../vendor/`; anything that does
  stay in this repo (the WIP design sources, used only to settle a
  dispute about a contract's intent) is named as living in the clone
  `SPEC_DRIVEN_GUARDRAILS_DIR` points at. The human who receives
  escalations and decisions is named by role (the project's human
  decision-maker), not by person.
- **Know what the run needs.** The skill states the fixed stage order
  (Discovery, Planning, Test, Implementation, Review), the
  `model-record` marker each stage leaves (`model-choice`), the five
  `role:<name>` labels (`role:product`, `role:architect`, `role:qa`,
  `role:dev`, `role:reviewer`) the project must create in its own
  GitHub repo if it wants `role-label-staleness.sh` to say anything, and
  that every role takes part in every change (no phase skipping in v1, except the named short track: skip=Planning plus skip=Test, recorded with `pipeline-override.sh`).
- **Optionally read the evidence.** `compliance-evidence.sh`,
  `role-label-staleness.sh` and `classify-review-depth.sh` stay at this
  repo's root (not copied, not run by any `check`), and are invoked by
  path from the clone with the adopted project's checkout as working
  directory; they address `repos/{owner}/{repo}` from that directory's
  remote, need `gh`, and never write. This narrows the "no propagation to
  adopted projects" clause in `F34`-`F36` to "not installed or wired";
  invoking them from the clone is supported.

Not part of this feature: an orchestrator, the release-branch tier
(still this repo's own practice), and shortening the pipeline per change
type.

### F38 — A session in an opted-in project runs the five-role pipeline without being prompted (issue #371)

F37 made the multi-agent workflow adoptable, but nothing makes a session
apply it. Verified failure (2026-10-01, while working on #369): a session
in this repo did the whole change itself, playing every role, and only
started the pipeline after the human asked why. Nothing it loaded told it
to: this repo's local `CLAUDE.md` link had gone missing (machine-local
drift that nothing reported; `WORKFLOW.md` said nothing conditional on a
yes row anyway), `SessionStart` reports only unanswered
rows, `role-contracts` isn't auto-loaded, `model-choice` says a single
session per stage is fine, and the evidence can't tell a dispatched
pipeline from one session playing five roles. This feature states the
requirement; the Architect designs the mechanism.

Requirement: in any project whose `WORKFLOW-ADOPTION.md` answers
`process-multi-agent-roles` yes, this repo included, a session that
starts a work item (a request that produces a commit intended for a PR)
acts as orchestrator and dispatches the five roles as separate role
sessions, from the first work item, unprompted. A session that doesn't is
detectable from the work item's own evidence before merge. The same
guarantee covers future workflow changes: a change that alters what a
session must do can't ship as prose no session loads.

Acceptance criteria (full text in issue #371):

- **AC1-AC2** activation in an opted-in project and in this repo (no
  special case); **AC3** no activation without a yes; **AC4** none for
  non-work-items (questions, research, reviewing an existing PR, adoption
  questions, git/ops on reviewed work, co-thinking).
- **AC5** role sessions never nest a pipeline; **AC6** a human override
  is explicit and leaves a machine-readable record, never self-granted
  ("trivial"); **AC7** if the session can't dispatch, it says so and asks
  rather than role-playing; **AC8** a new session resumes at the next
  unevidenced stage.
- **AC9** a run where one session played every role, with no override
  record, is distinguishable from a dispatched pipeline and flagged before
  merge, fail-open without `gh`/network.
- **AC10** a `CHANGES.md` entry whose *Yes means* changes what a session
  must do fails `./check` unless it declares how it reaches the session
  (always-loaded context, hook, or gate), and that path is tested.
- **AC11** updates reach opted-in projects through the existing symlinks;
  **AC12** no always-loaded or installed text calls a single session
  doing every stage the norm (`model-choice`'s "No behavior change"
  section is reconciled).

What is honestly not mechanically testable: the session's own behaviour.
AC1 and AC4-AC8 (starting the pipeline, declining it for non-work-items,
never nesting, stopping when it cannot dispatch, resuming at the right
stage) can only be shown by a human dry run in a real session. Scenarios
cover the loaded text and hooks that are supposed to cause that
behaviour, not the behaviour. The merge-time block in AC9 is mechanical:
the merge guard refuses `gh pr merge` on the gate's `role-played:`
finding in an opted-in project (S183, S186); S185 checks the review
procedure says the same. Delivery of the core is stated in #750 below; the original probe (Claude
Code 2.1.287, headless) found `SessionStart` output reaches the top-level
session but not a freshly dispatched subagent.

Record-v2 acceptance (#427 AC2, AC4-AC6, AC8; A31a, A34a): role-play
uses the same live strict records as F27. Quoted records supply no stages
and cannot create a “stages in one text” finding. Two distinct live stages
in one body are role-played; repeated records of one stage alone are not.
A near-miss-only stage, including an inline Planning record, is missing
and yields `role-played: stages missing: ...` in an opted-in project.
Only a live strict `pipeline-override` waives the checks within its stated
scope: `single-session` waives role-play; `not-a-work-item` (#759) waives
it the same way and also exempts its issue from link 4 (F29); `skip=<Stage>`
waives only that stage's absence. `pipeline-override.sh` refuses
`single-session` or `not-a-work-item` combined with any other scope. Quoted or malformed overrides waive nothing. Values,
including `reason`, may contain no double quote, `<`, `>` or control byte;
a live near-miss override is named once. Authorship cannot be verified.

Posting the override (#564): `pipeline-override.sh` builds and posts the
record on the work item's issue, so nobody types one. It refuses a value
the grammar cannot hold instead of altering it, reads the built comment back
through the gate's own reader before posting, and has a `--dry-run`. The
named short track, the "abbreviated workflow", and its human authority,
scopes and conditions are defined in `skills/role-contracts/SKILL.md`,
"Running the pipeline"; F61-F63 describe stage selection under that source.
The record is seen by the gate only when the PR
title or body names the issue with a closing keyword. The reminder to post it
before the first commit or PR is text (OR34 in the session context and the
policy), not a hook or gate. Tests: S376, S377.

Every early exit in an opted-in project emits a nonempty
`role-play-unchecked: <reason>` on stdout: PR comments, reviews or
description fetch failure, unreadable closing issue, or reader failure.
A main-path reader failure also produces one `model-record:` finding and
skips dependent checks; incomplete input gives no missing-stage verdict.
The guard prints unchecked lines as warnings and blocks only on
`role-played: `, never on `model-record:` or unchecked lines alone. A block
shows the near-miss diagnostics as context and both remedies: re-post the
emitter's whole line, or supply a valid override. A closing-reference HTTP
404 instead prints `model-record: closing reference #N does not exist and
was ignored`, skips that reference and continues checking complete input;
it is not unchecked. Without another source of Discovery, the missing
stage blocks. Other fetch failures remain unchecked. #427 establishes that
the hook prints the warning. In the #430 AC3 run (one headless Claude Code
run with a fake `gh`) it appeared in the stream transcript only and did not
reach the agent as command output (https://github.com/TiesL/spec-driven-guardrails/issues/430#issuecomment-6132587414). The stated
limit is therefore “visible in the transcript only”; delivery to the agent
is not established.

#427 AC10 moves `process-multi-agent-roles` to meaning v2 for the refusal
of inline-only records and `<`/`>` overrides. `quality-review-before-merge`
stays at v4 with its grammar text amended; `process-model-choice` stays
at v2. This repo's adoption and the A18 override documentation must follow.

Core delivery (#750, A66; supersedes the hook delivery of #499, A41):
`ORCHESTRATOR.md` is a condensed core of rules with stable IDs `OR<n>`. It
reaches the session as always-loaded instructions in both runtimes, only in a
project that answered `process-multi-agent-roles` yes: `adopt.sh` symlinks
`.claude/rules/sdg-orchestrator-core.md` to the clone's `ORCHESTRATOR.md`
(Claude) and installs a status-checked block in the project's `AGENTS.md`
chain, with a managed `project_doc_max_bytes = 65536` in the project
`.codex/config.toml` (Codex). Never `~/.claude/CLAUDE.md` or `~/.codex/`. The
`SessionStart` hook no longer carries any rule text and there is no second
copy: it prints one warning line when an opted-in project's core link is
missing or stale, or a non-opted-in project still has it. After a yes turns
into a no without an `adopt.sh` re-run the core keeps loading, with that
warning, until the re-run; enforcement stops at once. Always-loaded text is
followed on a best-effort basis; the binding layer is the script checks and
hooks, and a rule that needs one to work for Codex is enforced by that same
check or hook for Claude too. The `Agent`-dispatch hook, the merge guard and
the model-record gate stay as they are. The repo holds one copy of each rule's
text; a `./check` assertion keeps hooks and gate scripts from containing rule
text, quoting by `OR<n>` instead. `CONTEXT_BUDGET_CHARS` (9,000 characters)
still bounds what hooks print but no longer measures rule text; the only size
limit on the core is Codex's `project_doc_max_bytes`, guarded by the adoption
`status` check (`instructions-over-limit`), not by cutting text. The
inventory `orchestrator-rules.tsv` proves no rule is dropped. The *Yes means*
delivery sentence is rewritten without a meaning-version bump: obligations
are unchanged. Judgment rules are covered by Given/When/Then behavior scenarios
run as an on-demand differential test of old against new text, and a
committed stamp of that run is compared by `./check`. A `PreToolUse` hook on
the `Agent` tool (`hooks/agent-dispatch`) denies a role dispatch whose
shape breaks a rule, quoting the rule's own core line, and fails open.
For emit role/stage agreement (F40, OR31), this covers only A48's
supported brief format and bounds; malformed or over-limit input leaves
the dispatch unchecked under the fail-open policy.

Not part of this feature: orchestrator software, per-change-type phase
shortening (#281), changing the role contracts' content (#369), and
verifying the role sessions' quality (AC9 covers only that they were
separate dispatches).

### F39 — Review is at least as capable as Implementation, not necessarily a different model (issue #392)

**Supersession note (#953, D953-2):** The decisions and acceptance criteria
below are retained as history. F87/F88 (#735/#699, A95–A97) supersede the
model-only, same-model and no-table comparison rules for ordinary Review:
the tracked model-and-effort scores govern, with a strictly higher score on
a different table model. Exact runtime IDs resolve through
`policy/model-ids.tsv`; unmapped historic markers remain a gap and cannot
establish a passing Review pair.

#244 resolved a contradiction between `CHANGES.md` and `pre-merge-review`
in favour of the stricter rule: a genuinely different Review model,
same-model only as a recorded `same-model-exception`. A bounded dry run of
the pipeline (#371) showed the cost: the orchestrator chose one model and
one low effort for every stage, and the gate flagged Review. The
maintainer reversed the choice (2026-10-03).

Requirement (as amended by #424, A33: the floor is judged on the model alone, effort is neither chosen nor checked): Review's model is at least as
capable as the Implementation stage's, and among the combinations that
clear that, the cheapest is chosen (the `model-choice` principle applied
to Review). A different model is not required. No text or script names a
model or tier.

Decisions (maintainer, 2026-10-03):

- (Effort part superseded by A33/A33a, #424: the same-model lower-effort
  gate finding was removed, an accepted risk.) For two different models no capability finding is raised:
  there is no ordering a script can check without a model table, and a
  table would break the rule that floors never name a model.
- `quality-review-before-merge` moves to meaning version 3, so adopters
  that answered at v1 or v2 are re-surfaced to re-confirm.
  `same-model-exception` is retired: ignored completely for one release
  (not counted as a substitute for anything), not repurposed.
- Every Review `model-record` marker carries `floor-basis="<one
  sentence>"`, the Reviewer's stated reason why its model clears
  Implementation's (effort part removed by #424). A missing, empty or
  whitespace-only basis on the latest `ok` Review is
  a non-blocking `model-record:` finding, even without Implementation
  presence; an older basis cannot supply it (#427 AC9). A latest
  near-miss instead follows F27 and skips the dependent checks. The text
  is never verified.
- `compliance-evidence.sh` reports two different models as
  `unverifiable-from-artifacts`, never `evidenced`.
- Documentation names the full model id as the platform reports it, but
  does not require it. A short alias and its full id then count as
  different models: gate 2 reports `unverifiable-from-artifacts` (the script
  cannot tell an alias from a different model), never a pass. `normalize_model` stays generic (no model table).
- The orchestrator assesses each stage's floor per `model-choice` and
  sets the model per stage, not one for the whole run (effort is neither
  chosen nor recorded, as amended by #424, A33).

Acceptance criteria (full text in issue #392): **AC1-AC2** the rule is
stated one way and no live text demands a different model; **AC3** same
model: effort comparison superseded by #424; **AC4** different models:
no mechanical verdict,
stated as such; **AC5** a legacy `same-model-exception` is ignored;
**AC6** gate 2 keeps its lookup-failure degradation to `indeterminate`;
**AC7** the meaning-version bump and its fixtures; **AC8** the
orchestrator wording; **AC9** the recorded judgment (`floor-basis`);
**AC10** specs and scenarios follow.

What is mechanically verified: that Review and Implementation markers
exist; that `floor-basis` is present
and non-empty; that the orchestrator text states the per-stage rule; that
no live text demands a different model. What stays judgment and is only
recorded, never checked: whether `floor-basis` is true; whether a
different model clears Implementation's capability; whether the same model at a lower effort was adequate (an accepted risk,
A33a, #424: effort is no longer recorded or checked); and whether the
orchestrator in a real session actually chooses a model per stage (model
behaviour, shown only by a human dry run). A short model alias that
doesn't normalize equal to its full id counts as a different model, so gate 2
reports `unverifiable-from-artifacts`, never a pass.

Delivery: two PRs in the same release as #369/#371, before its release PR
opens, so the gate never blocks a Review the new rule allows. PR 1 changes
only `skills/role-contracts/ORCHESTRATOR.md`. PR 2 is the rest: the shared
`lib/model-record.sh`, both scripts, `model-choice` and `pre-merge-review`,
the `CHANGES.md` v3 entry, this repo's adoption row, and the specs and
tests. The dispatch tool takes a model but not an effort, so the
orchestrator may not control effort; its wording covers that by choosing a
more capable model instead.

Not part of this feature: a model-capability table, verifying `floor-basis`
text, a hard merge block (findings use the existing non-blocking
`model-record:` prefix), and changing the markers of the other four stages.

### F40 — Dispatched roles write well-formed `model-record` markers, and the gate says when one is unreadable (issue #402)

A rerun of the bounded full-pipeline dry run (release head fa1beae) showed
two gaps in the multi-agent pipeline. The Product, Architect, QA and
Developer roles wrote their markers unquoted
(`model=claude-haiku-4-5 effort=low`), so `compliance-evidence.sh`
reported gates 1 and 2 `indeterminate`; only the Reviewer, which read
`pre-merge-review`, wrote the documented quoted form. And
`model-record-gate.sh` printed nothing for a PR whose Implementation
marker had no parseable quoted `model=`, while the collector said
`indeterminate`: the same unreadable marker was visible in one tool and
silent in the other.

Requirement: (1) nobody types a marker. One command,
`skills/pre-merge-review/model-record-emit.sh` (A26, amended by A48),
prints the one valid line, checked by parsing it back, or nothing. The
orchestrator puts that command into every dispatch prompt with the role
filled in; the emitter derives the stage from that role. Put each command
on its own physical line, or use explicit trailing backslash continuations
within A48's limits; keep explanatory prose off the argument suffix.
The role adds its own exact model id (and, for Review, its `floor-basis`)
and pastes the output unchanged as the first line of its report. Effort
is no longer passed or recorded (#424, A33).

As amended by #599: `--stage` alone remains accepted for old prompts,
and may also be supplied with `--role`. If the role and stage disagree,
the command exits 2, prints nothing on stdout and gives one stderr reason
naming the role, the supplied stage and the stage that role owns. The
dispatch hook checks lines mentioning model-record-emit.sh and their
explicitly continued lines within A48's bounds. Within this supported
brief format, a parsed emit role or legacy stage that disagrees with the
ROLE SESSION role denies the dispatch, including a stage-only command.
Shell spellings that bash resolves to a role but that are not plain spelled
roles are denied and unsupported: dollar-single-quote Product,
dollar-double-quote Product, Product followed by an empty command
substitution, and a tab between the flag and value; a deny is expected in
these cases.
A brief quoting the OR31 rule text produces an unchecked diagnostic (the
dispatch is allowed), while a prose mention of the script together with a
guarded flag spelling in a brief without a ROLE SESSION line is denied,
both by design.
Prose outside those lines is not shell input. Quoted examples and fenced
commands are checked too. Literal quoted multiline values and shell
evaluation are outside this check. Malformed or over-limit input allows
the dispatch with an unchecked diagnostic under the existing fail-open
policy.
Observed today, as on main: a quoted legacy stage value with extra text
(for example "Discovery extra" or a trailing space) is allowed unchecked;
denying it is a follow-up.

The marker format and grammar are written down in one place:
`model-choice` points to A31 and states the two reader rules (whole
column-0 line; no double quote, `<`, `>` or control byte in values);
`ORCHESTRATOR.md` carries no copy.

(2) As amended by #427 (A31a, A37),
the gate names every live near-miss once, of any stage, including an
unquoted, empty or missing `model` and a quoted `stage="..."`. It reports
the latest unreadable candidate without using an earlier record, as F27
specifies; this replaces the per-stage/per-field diagnostic rule. The
`model-record:` diagnostics are non-blocking. They supply context for a
separate `role-played:` block when an opted-in stage has no `ok` record
(F38), rather than themselves becoming a blocking reason.

Decision (maintainer, 2026-10-03): fix before the release PR that carries
#369, #371 and #392. The scratch repo is kept for a re-run that validates
the fix. Further decisions on the Architect's design (A26): an unquoted
marker is reported, not tolerated; the finding covers all five stages and
both `model` and `effort` (effort part superseded by A33, #424); the role fills in `model`. The agreed emitter refusal rules
for `floor-basis` (A31/A33a) cover a double
quote, `<`, `>`, C0/DEL, C1, U+2028/2029 and bidirectional controls
U+202A-202E/U+2066-2069; a blank or over-long text; and a floor-basis on a
stage other than Review. Backticks and shell-like text alone are valid
value content and must not hide a whole-line record (#404 item 5).

Acceptance criteria: full text in issue #402.

What is mechanically verified: that `ORCHESTRATOR.md` tells the
orchestrator to pass the emit command with the role filled in and contains
no second copy of the grammar; that every line the emitter prints reads back
through the parser in both locales, and every refused input prints
nothing; that the gate names near-misses and applies the presence/latest
rules in F27 and the role-play/unchecked rules in F38; and that the
dispatch hook checks emit role/stage agreement only within A48's supported
brief format and bounds, not for every shell-equivalent prompt.
Plain non-candidate text and quoted records produce no near-miss
diagnostic. What stays judgment and is not checked: whether the
orchestrator in a real session actually pastes the marker line (model
behaviour, shown only by a re-run on the scratch repo); whether the role
or model name supplied to the emitter is the role or model actually
running (a role can still lie about either); and whether every role
session follows the instruction.

Not part of the original #402 fix: the role-played-in-fence issue (#400,
now included in #427 through F38), the
dispatch tool having no effort argument (A25), interactive-mode and fork
dispatch coverage, and verifying the actual role or model from marker
contents.

**Amendment (#1023; Human decision 8 on #1004):** `model-record-emit.sh` no
longer accepts `--effort`, which #424 had kept, ignored, for one release. It is
refused like any unknown argument (exit 2, nothing on stdout). `--launch-effort`
is unchanged.

### F41 — Every Review round is a fresh Reviewer dispatch (issue #414)

The meta review (#405) found one Reviewer continued through `SendMessage`
across rounds 3 to 5 of #397 and again for #403, so the later rounds
inherited the earlier round's view. Requirement: every Review round is a
new dispatch of a fresh agent, never a resumed or continued one (not via
`SendMessage`, not via the dispatch tool's `fork` type); its brief is built
from artifacts (PR head SHA and diff, the work-item issue, the previous
round's findings), never from the earlier Reviewer's conversation; the
previous round's findings are inputs the new Reviewer re-checks, not
memory. Whether two rounds came from different agent instances cannot be
checked from GitHub artifacts: the rule states that limit, and the
fallback is a pipeline-log line per dispatch plus a self-check line before
asking for a merge.

Acceptance criteria: full text in issue #414. Mechanically verified: the
rule text in the three files, the explicit Reviewer ban on `SendMessage`
and `fork`, the brief inputs, the carry-forward wording, the stated limit
and the log and self-check text. Not verified: that a real orchestrator
follows the rule, and that two rounds were different instances (the
stated limit, case (b) of AC5: not a pass).

### F42 — Design defects loop back to the Architect, and the orchestrator is held to it (issue #410)

The meta review (#405) found the marker parser's six Reviewer rounds on one
PR patched in code, often with the Reviewer's own suggested fix, never sent
back to the Architect. Requirement: every finding carries a class (`design`,
`code`, `test`, `spec`) that names the role whose step the fix starts at, and
a falsifying check; a Reviewer (and QA, and the Developer) names the defect,
its class and a falsifying check and never a fix, with no exception for a
trivial finding. A `design` defect goes to the Architect, then QA, then the
Developer, then a fresh Reviewer, from any stage; the orchestrator never
relays a suggested fix as a decision and never downgrades a class. Two
consecutive Review rounds on one PR that each have an open medium-or-worse
finding force an Architect step before any further fix; the count starts
again after that recorded step. The orchestrator is held to it by a
self-check line before asking for a merge and by a read-only
`review-rounds.sh` that counts Review rounds and reports the Planning
markers after each; it is not a gate, because severity and class are not
machine-readable. Overriding the route is a recorded human decision that
follows the pushback and risk-note flow of #415, which this feature does not
redefine.

Review rounds have one definition (issue #426): `rr_rounds` in
`lib/review-rounds.sh`. A round is one PR comment or PR review whose first
record candidate is `stage=Review` (well-formed or malformed), or a legacy
body with only a `pre-merge-review:done` marker; a fenced record and the PR
description do not count. `review-rounds.sh` and the finding carry-forward
gate (F28) both read their rounds through it and so always agree on the
count.

Acceptance criteria: full text in issue #410. Mechanically verified: the
rule text in the role contracts, `ORCHESTRATOR.md` and `pre-merge-review`,
and `review-rounds.sh` (round count, Planning markers, quoted markers not
counted, read-only, REST only, warns and exits 0 on a failed fetch). Not
verified: that a finding is classed correctly, that severity is as
reported, and that a real orchestrator follows the route (the stated limit:
a script can only check that the route left evidence).

---

### F43 — CI also runs the full test suite on the macOS platform tools (issue #422)

CI ran only on Linux, so a defect that shows only on BWK awk, BSD grep or
bash 3.2 (the locale class of #397) reached review unseen (#405 R8).
Requirement: `.github/workflows/macos.yml` holds one `macos-latest` job
with three matrix executions, each running a different share of the cases.
Together the shares run the full suite exactly once; the runner checks this
before dispatch, and a missing or doubled case fails. The suite step passes
the matrix value through `TEST_SHARD` in its own environment and still runs
`/bin/bash test/run.sh` as a single command. A failing shard turns the macOS
check red; neither the workflow nor the suite step swallows its exit status.
Each macOS job proves its platform tools, UTF-8 locale and bash 3.2 in a
platform-identity step before running its share; a failing identity step
fails that job. The Linux job and unsharded `./check` invocation are
unchanged (#829). The file is pinned by S219. The pin has two parts (A35d).
First, a byte alphabet: the
file may hold only LF and printable ASCII (0x20 to 0x7E), so no CR, NEL, LS, tab,
form feed, NUL, BOM or other non-ASCII byte can make a YAML reader see a line
break the text check does not. Second, comments and blank lines are allowed
only in the leading header before `name:`; from `name:` to the end the
content must be byte-identical to the pinned block, with nothing stripped,
so no comment can sit inside an open YAML structure. Editing the header's
comments stays free. Edits to `ci.yml` stay free, within S222. `/usr/bin` is
first on PATH, so BWK awk and BSD grep are the tools in use; mawk is installed
for S153 only and replaces nothing. The job names a UTF-8 locale. The tool
identity is also checked inside the suite: on the macOS runner
(`GITHUB_ACTIONS=true`, `RUNNER_OS=macOS`), a suite case runs
`test/platform-identity.sh` in the suite's own environment. That script checks
that awk is BWK, grep is BSD, and both the bash on PATH and the running bash
are 3.2. It also checks that the **effective** locale is UTF-8 (`locale
charmap`): `LC_ALL` or `LC_CTYPE` set to C, or a locale that is not installed,
fails. A mismatch fails the suite, and so the job, with a message naming the
tool or the locale, and never skips. The job log shows the identity the suite
ran on. The Linux job is unchanged. Slice V1 of #411 (A35a, amended by A35b, A35c and A35d).

Capacity fallback (F80, issue #855): the hosted macOS job, its three shards,
its pin and the identity step stay exactly as above and stay visible and
non-`continue-on-error`. A local macOS run can stand in for a hosted job only
under F80's conditions; a hosted cancellation is never turned green.

Acceptance criteria: AC1 and AC2 of issue #422. Mechanically verified: the
macOS workflow's pinned content (S219), and the identity script's behaviour
against PATH shims and real locales on a macOS host (S224 to S227, S229). Not
verified (AC3, a stated limit): that the leg is red on a real locale-class
defect and the Linux job green. That is a human-visible CI run on a throwaway
branch (the `LC_ALL=C` prefix removed from one awk call of the marker parser)
that the PR links; it cannot be a unit test because it needs the hosted
runners.

Stated limits (A35c, A35d): the pin judges the file's text, not how GitHub
interprets it. The suite's own files (`test/run.sh`, `test/lib.sh`,
`test/platform-identity.sh`, the S229 case, and its test seams `S229_INNER`
and `PLATFORM_IDENTITY_UNDER_TEST`) are trusted; a commit that weakens them is
caught by review, not by a guard. Settings outside the repo are not seen:
repository or organisation Actions settings, a disabled workflow, and
required checks (not available on this plan). Runner image drift and future
BWK or BSD banner wording are not tested. The gate variables are spelled by
the runner.

The suite's result must not depend on untracked local state: a test that
copies the repo root copies tracked files only, through the one shared helper
(A76, issue #687), so a git-ignored `.guardrails/source` symlink or an
untracked `.codex/` cannot change the result.

---

### F44 — The orchestrator settles bounded routine choices and records human overrides (issue #415)

The #405 meta review counted 37 numbered human decisions, about 22 of which
could have been settled by an existing rule. Requirement: the orchestrator has
a short decision table, owned in `skills/role-contracts/ORCHESTRATOR.md` per
A29, with a decision, rule and log location in each row. It covers at least
the tool for a scratch run, a role's model when its floor is clear, disposition
of a low-severity finding, and conventional naming and numbering. A row can
settle only a choice the role contracts leave open. It cannot waive their
stage order, fresh Reviewer rule (F41), or finding route (F42). The table
explicitly excludes merges into `main`, version and meaning-version bumps,
spec content, outward-facing actions, security trade-offs, departures from a
role's recommendation, and contract waivers.

The table also has an "own choice" row (OR50; #1241; D259), for a choice that no
fact, rule, role or human settles, that no role refers to the human and that the
orchestrator would not ask the human about. The orchestrator makes it alone only
when all of these hold: it is neither excluded above nor reserved by the
temporary-decision panel; undoing it costs at most one short round of rework; no
other work builds on it before the human sees it; no test or protection gets
weaker; and nobody outside the repository is affected. On any doubt it is a
question to the human, sorted as any other question. A fact that can be looked
up, and a choice another rule settles or leaves to the orchestrator (for example
model and effort), is not an own choice and follows that rule and its log. An
own choice is logged as a decision by rule, row "own choice", with its reason.

Each decision taken by a table row is logged in normal prose on the work-item
issue with the row, decision and date; an orchestrator record carries no
`model-record` marker. If the maintainer rejects a role's recommendation,
the recommending role pushes back once with its reasons before a numbered
human decision is recorded. The maintainer may still overrule it; that record
links the pushback, and the Architect writes an issue risk note stating what
is accepted and its likely consequence. A waiver of F42's route follows this
same flow. The maintainer decided both open points
on 2026-10-12 (human decisions 1 and 2 in the #415 Pipeline log). Low-severity
default (issue #488, which supersedes human decision 1 of #415 at the maintainer's
request; ARCHITECTURE.md A38): a low finding whose `Fix cost` is `trivial`, as
defined once in `skills/role-contracts/SKILL.md`, is fixed in the PR, at most one
trivial-fix commit per PR; any other low finding is deferred in one bundled issue.
An out-of-scope finding still needs its recorded Disposition and any
scope-expansion decision. Objection deadline: the maintainer may object to a
decision taken by rule until the change reaches `main`, including after a
work-item merge into a release branch.

Structure of the injected file: the "Decided without asking" section holds
only the table, the never-list, the record template and the override flow.
The run rules that follow it (merge self-check, model per stage, marker line,
no self-granted shortcuts, cannot dispatch, resume) are not under that
heading, so none reads as a decision taken without asking, and each paragraph
renders as its own paragraph.

Acceptance criteria: issue #415 AC1–AC8. Tests can assert the four seeded
rows, exclusions, contract-waiver limit, record template, pushback and risk-note
text, and green `./check`. Completeness beyond the seeded rows and correct
application of a row in a live session require human review (AC7). This item
lands after F41/F42 and before the release documentation and acceptance work
in the agreed #408 scope.

### F45 — Shared workflow guidance across supported agents (issue #455 AC1)

An adopted project provides the same role definitions, stage order, role scopes,
opt-in behavior and human override rules in Claude Code, Codex CLI and Codex
desktop. Shared workflow meaning follows the completed `v0.4.0` baseline;
adding Codex support does not redesign the five-role workflow.

### F46 — Detectable drift between shared guidance and runtime adapters (issue #455 AC2)

When shared workflow rules change, applicable repository checks report
mechanically detectable drift between the shared source and runtime adapters.
Users can distinguish a consistent adapter from one requiring an update.

### F47 — Codex CLI adoption and guidance discovery (issue #455 AC3)

A user beginning work in an adopted project with Codex CLI can discover project
instructions and relevant shared skills, including grilling and role-contracts.
Adoption supports machine-local setup without requiring Claude-only files or a
committed machine-specific absolute path.

**Optional Codex guard bundle (issue #594).** Explicit
`adopt.sh --runtime codex --hooks` installs a self-contained, machine-local
bundle in the real directory `.codex/sdg-guard/`, with the seven guard files
byte-identical to source, their modes and relative layout preserved, and a
`MANIFEST` recording each file's sha256 and mode and the source revision.
The managed hook command points at this bundle. Repeated adoption of the
same state adds no duplicates or changes. The bundle is gitignored, and
installation provenance version 4 records ownership, the committed manifest digest and a strictly validated refresh transaction containing old/new manifest digests, staging path and phase. Versions 1-3 remain readable; upgrade is explicit.

Only explicit `--hooks` refreshes the bundle, using verified staging and atomic directory exchange. Unsupported exchange refuses refresh. Refresh and recovery require quiescent hook execution. Default adoption neither creates, refreshes nor removes the bundle, and neither default adoption nor status recovers or cleans up a pending transaction. A second explicit `--hooks` run authorizes recovery.
If preparation is interrupted and the source changes before recovery,
the explicit retry discards transaction-owned staging data and rebuilds
from the source available at retry time, recording the new target digest.
A refresh preserves foreign files in
`.codex/` and reports changed files and the old and new source revisions.
A symlink at `.codex`, `.codex/sdg-guard` or inside the bundle is refused
before any adoption write, with the offending path named. An unrecorded or
tampered bundle conflicts before any write rather than being taken over.

Status distinguishes current, stale, corrupt and absent bundles, and reports a valid interrupted refresh as recovery pending while retaining applicable current/stale content classification. Exit meanings remain: 0 complete and current, including valid default absence; 1 stale, conflict or recovery pending; 2 invalid or unreadable. Structural
status always reports `activation: unverified`; installation alone proves
neither activation nor sandbox protection.

### F48 — Codex desktop guidance discovery (issue #455 AC4)

A user beginning work in the same adopted project with Codex desktop can
discover the same shared project instructions and relevant skills available
in Codex CLI, including grilling and role-contracts.

### F49 — Explicit handling of unavailable Codex role dispatch (issue #455 AC5)

When a Codex surface cannot dispatch a required fresh role session, the workflow
stops at that stage and requests the existing human override decision. Roles
are not silently collapsed into the current session.

### F50 — Consistent shared check outcomes (issue #455 AC6)

Runtime-independent artifact and convention checks produce the same results
in either supported workflow. Runtime-dependent behavior is identified so
users can interpret differences without mistaking them for shared guarantees.

### F51 — Accurate runtime capability documentation (issue #455 AC7)

Adoption and project documentation clearly distinguish shared behavior,
Codex-specific behavior, Claude-specific behavior and limitations for hooks
and dispatch. Practical parity means consistent workflow and check outcomes;
documentation makes no unverified claim of identical runtime automation or
mechanically proven behavioral compliance.

**Codex bundle limits (issue #594).** Documentation distinguishes an
installed bundle from observed sandbox protection. Until the live result
is recorded, protection remains [A]. A stale bundle continues enforcing
its installed rules until explicitly refreshed; status warns about
staleness, reports corruption as a conflict and distinguishes valid
interrupted refreshes as recovery pending. Documentation and status say
that TiesL must refresh or recover outside the sandbox; SDG does not work
around that protection.

The first migration to the bundle changes the hook command and requires
one further review and trust in `/hooks`. A later content-only refresh
does not force fresh trust: its output says trust is not re-prompted.
The bundle does not protect the `quality-review-before-merge` row in
`WORKFLOW-ADOPTION.md`, escape-hatch environment variables or tools supplied
through PATH. These limits remain explicit; offline checks do not prove
live protection or activation.

### F52 — Accurate Codex workflow evidence and deferred live observations (issue #455 AC8)

For #455's expedited release, report available Codex CLI and desktop
observations with their raw or attributed provenance and limits. Separate
static installation/adapter checks from observed guidance loading,
start/resume, dispatch, finding routes and unavailable-dispatch behavior.
Unobserved live variants remain unverified, are enumerated in QA-owned
follow-up #503, and are collected during actual Codex work. A passing check,
installed link, route answer or partial trace is never treated as a completed
runtime dry run or proof of behavioral parity.

### F53 — Continued Claude workflow usability (issue #455 AC9)

Adding Codex integration preserves supported Claude workflow behavior as a
requirement; existing Claude workflow checks and the available attributed
runtime record are assessed for regressions, while remaining live Claude
variants are documented as unverified and tracked in QA-owned follow-up #503.
Codex web, other agent products and the completed Stageuur invoice change
remain outside the #455 product scope.

### F54 — Autonomous Codex role handoffs and honest evidence boundary (issue #455 AC10)

Once the five-role workflow is authorized, the shared policy and Codex adapters
require the orchestrator to continue routine Product, Architect, QA, Developer
and fresh Reviewer handoffs and existing finding routes without asking for
confirmation at each stage. Preserve scopes, stage order, opt-in, durable
artifact-based resume, fresh unforked Review and human override rules. Stop
for an unresolved human decision or override, unavailable required fresh-role
dispatch, or explicit human confirmation before merging into `main`.
Structural review verifies this contract is present and consistent; live
execution across CLI and desktop remains unverified where not actually
observed and is tracked in QA-owned follow-up #503. This release makes no
claim of proven runtime behavioral parity.

### F55 — Advance merge approval into `main` (issue #516)

The maintainer may approve a merge into `main` in advance ("merge once
everything is green"), replacing the earlier rule that confirmation comes
only after the final head is known (Human decision 1 on #516, 2026-10-19).
The approval holds only while the branch can be merged without further
changes: Review approves, CI is green and every pre-merge check passes. The
maintainer names no head SHA; the orchestrator records in the Pipeline log the
head at which the approval was given and the head it merged. Any control that
requires a change (a finding to fix, red CI, a failing gate) lapses the
approval, and the orchestrator asks again after the fix. `gh pr update-branch`
only merges the base into the branch, so the approval survives it when CI and
the pre-merge checks are green again on the updated head. A confirmation
relayed through the manager is the maintainer's verbatim words about that PR.
The rule is written in CLAUDE.md / WORKFLOW wrapping-up step 4 and offered to
adopted projects through a `CHANGES.md` entry. Merge autonomy without a
per-PR approval stays with #511.

### F56 — Remind to start fresh after a successful main merge (issue #500, #561)

After a successful agent-run merge into `main`, whatever the head branch, the
session prints a reminder to start a fresh context before the next work item,
and continues; it does not stop. The reminder carries a short note: if a
release is being tagged, tag it first. Nothing detects or tracks tags in
either runtime, and tag publication triggers no reminder; whether to clear is
the maintainer's own judgment, as with the merge confirmation. This applies to
agent-run `gh pr merge` commands, including supported explicit or
omitted-number targets, repository selection, and provable compound-command
and output-redirection forms; unrelated commands and GitHub web-UI or subagent
merges do not trigger it. A merge into a `release/*` branch continues the epic
without a reminder. The maintainer performs the context reset. Failed or
queued-only merges and uncertain lookups do not count as successful
completion and give no reminder. Claude Code uses its PostToolUse hook to
print the decided reminder and does not stop the session; Codex CLI/desktop
gives the reminder, `/clear` or `/new` in CLI or New chat in desktop, through
its installed instructions and continues. Codex instruction following has no
mechanical guarantee and no automatic context reset. The behavior is available
through the applicable adoption path. Verification must distinguish
script-level behavior and generated/adopted instruction coverage from live
runtime behavior: Claude live display of the reminder is unverified in the
Codex environment, and Codex live reminder or context reset is reported only
for a named surface/version actually observed; unavailable live checks remain
explicitly unverified.

### F57 — Least-privilege Codex permission baseline (issue #590)

A documented, TiesL-applied least-privilege baseline for Codex sessions doing SDG work (`adapters/codex/permission-baseline.md`): a runtime-neutral list of what SDG work needs, a `workspace-write` sandbox profile with network off until proven, a narrowed rules set without a blanket `gh` allow or a catch-all prompt rule, and the stated limits of what Codex cannot match. `./check` runs to the end on a read-only tree without writing bytecode. Merges into `main` stay behind explicit confirmation, `--dangerously-bypass-approvals-and-sandbox` appears only as a prohibition, and neither `adopt.sh` nor any SDG script writes Codex config or grants trust. Live enforcement results are recorded as observations outside Codex's sandbox with TiesL's go-ahead and are not a claim of enforcement until then.

**Guard-bundle baseline (issue #594).** The trusted-hook warning describes
the installed bundle and names all seven files: `hooks/git-guardrails`,
`hooks/read-command.py`, `hooks/rules.sh`, `lib/markdown.sh`,
`lib/changes.sh`, `lib/model-record.sh` and
`skills/pre-merge-review/model-record-gate.sh`. Before live proof is
recorded, the baseline keeps "merge hook optional and off" and marks
bundle protection [A]. Neither adoption nor refresh writes Codex config
or grants trust.

Live proof is a separate QA-owned, TiesL-run follow-up and does not block
the code merge. Its observations identify surface, version, command and
outcome, covering changes inside the bundle, creation of files in
`.codex`, rename, replacement, deletion and recreation of `.codex`
itself, and creation when initially absent, both with SDG as the project
and with a clone present only as a writable root. A trusted bundled hook
blocking a plain merge is the positive control; symlink protection is
recorded informationally, while adoption continues to refuse symlinks.
Only a recorded positive result changes the baseline default. A negative
result routes to the Architect's choice between a content hash in the
command and leaving the hook untrusted; neither fallback is introduced
by this first cut.

### F58 — Codex session reports skills missing since adoption (issue #507)

A Codex CLI or local desktop session in an adopted project is instructed to
run the read-only `adopt.sh --runtime codex --status` before dependent work
and to report each stale, broken or missing skill link together with the
remedy of rerunning ordinary Codex adoption. The check never creates,
overwrites or removes a path, installs no hook and changes no Codex config or
trust; `adopt.sh` remains the sole owner of repair. A status line shows
structural drift, not live skill loading. Instruction suppression or
noncompliance and remote/cloud sessions are stated limitations, and live CLI
and desktop behavior is recorded as observation, not proven.

### F59 — Stop on spec and scenario conflicts before changing the oracle (issue #547)

**Temporary panel settlement, 2026-10-30; TiesL may overrule.**
A Developer or QA that finds a design, spec or scenario conflict stops the
change, preserves the spec and scenario text byte-identically at detection,
saves the attempted patch under A12 and reports the finding's class and a
falsifying check. The existing class route determines who resolves it; the
Developer's docs scope explicitly excludes `PRD.md`, `ARCHITECTURE.md` and
`TEST-SCENARIOS.md`, except that under a valid `skip=Test` pipeline-override
record (OR34) the Developer may append new `### <ID>` entries and their scenario
text for test files it adds in this work item; existing scenario text stays
byte-identical (skip=Test exemption: panel 2026-10-31, PR #605). This exception does not waive the conflict stop. Clauses
asserting current or unchanged behavior carry a
falsifying check with an observable expected result and evidence run or looked
up by Product or QA. Evidence records both the observed `main` SHA and the
PR's merge-base SHA, separately when they differ; the preservation assertion
runs on the merge base. Unverified or contradictory claims remain unresolved,
and relevant behavior changes on `main` require revalidation before merge.
The Architect's design review names every AC the design contradicts or
narrows, or explicitly states none. An assertion of preserved behavior must
be green on the recorded merge base; red there is a spec finding, not
permission to change the scenario or assertion to fit the implementation.
These are instruction and evidence requirements, not proof of live compliance.

### F60 — Preserve QA's exact scenario diff across the Developer handoff (issue #546)

**Temporary panel settlement, 2026-10-30; TiesL may overrule.**
The QA-artifact, OR46(c) comparison and Reviewer approval-block requirements
below do not apply under a valid `skip=Test` pipeline-override record (OR34)
(skip=Test exemption: panel 2026-10-31, PR #605).
Instead, the orchestrator logs a not-applicable line with the record link and
head; the Reviewer verifies that record and log line for the reviewed head.
A `single-session` override does not grant this exemption.
Before the Developer handoff, QA durably records its exact `TEST-SCENARIOS.md`
changes on the work-item issue as a git-format unified diff produced with
`git diff --full-index`, in a tilde fence, identifying the path, base SHA,
`base_sha256` and `result_sha256`. Reconstruction applies the diff to
`git show <base>:TEST-SCENARIOS.md` outside the repository and verifies both
file hashes; any mismatch fails closed. Base64 of the same unified diff is
the transport fallback if a hash fails in transit. Above the 65,536-character
comment limit, QA publishes the same scenario diff as an ordered chain of
comments, with the report first. The comparison takes the comment IDs in order
and concatenates their payloads to reconstruct the diff. A single-comment
artifact works as before. Empty diffs are explicit. A local working tree alone
is insufficient.
After the Developer returns, the orchestrator performs a read-only OR46(c)
comparison of the whole committed scenario file byte for byte against the
reconstructed QA file and logs the command, artifact link, compared identities
and result. Under F76, promotion precedes this comparison and every Review
round. The compared commit, OR15 Review brief and Pipeline log all name the
confirmed remote PR head SHA; a WIP-only head cannot supply that identity.
If the branch merged `main` after handoff, QA's unified diff must
be re-applied to the new base before comparing the whole file; an apply failure
leaves the handoff unresolved. Every difference must match a disclosed finding
and its resolution through the owning role; disclosure alone does not authorize
an oracle change. Any owner-resolved scenario change after the Developer step
requires a new QA artifact and a matching comparison before Review. New QA
artifacts explicitly supersede prior artifacts while retaining their evidence.
Missing or unusable evidence leaves the handoff unresolved. The Reviewer brief
links the applicable QA artifact and comparison evidence so Review can verify
scenario provenance as well as test fidelity. `check-scenario-file-sync.sh`
retains its existing requirements. QA's scope also covers the test code for its own scenarios and the red proof; the artifact above remains scenario-only (#684, A72).

### F61 — Select stages without skipping protected work (issue #647)

After Discovery and before the first work-item commit or PR opening,
Product, Architect and the orchestrator each state which stages the item's
ACs and proposed diff require. This consultation is not Planning and
supplies no Planning marker. Only Planning, Test and Implementation are
selectable, within an applicable standing human class decision (F62).
A unanimous eligible selection may be applied by the orchestrator. A
majority to retain work retains it, with dissent recorded. Missing
participants or evidence leave selection unresolved: continue the full
required pipeline or resolve the question before skipping work.

The orchestrator on every work item and panel, Review by a fresh Reviewer,
Discovery with its own separate model-record, every AC-dependent stage,
and scrutiny by at least one role other than the author can never be
skipped through this mechanism. Issue text cannot replace Discovery's
marker. An AC adding a scenario requires Test; a diff touching executable
code requires Implementation, including executable tests and scripts.
These protections are checked before class eligibility; a documentation
or test-only name does not establish permission to skip work.

A 2-1 vote to skip, any recommendation outside a standing class, an
unverifiable human source or class condition, or any proposal to skip
Review goes to the maintainer without a panel-derived waiver posting.
Review remains outside the selectable stages. A request conflicting with
protected work also escalates; neither a vote nor a class default amends
these protections. A `single-session` waiver is not a panel class and
cannot be derived from a vote. Other skips outside an applicable class
require explicit per-item human authority under OR34.

Acceptance criteria: #647 **AC1** (protected work and eligible stages)
and **AC3** (escalation).

### F62 — Apply human authority with separate, timely selection records (issue #647)

The single source for stage-selection procedure and standing human class
rules is "Running the pipeline" in `skills/role-contracts/SKILL.md`,
including its "Stage-selection panel", "Standing human class decisions"
and Abbreviated workflow text. Other instructions reference that source
or reproduce it through managed generation; they do not independently
redefine class rules. The panel reads that source, the item's ACs,
Discovery report, proposed file scope and applicable human source.
The issue and panel record alone are not the procedure.

The two named classes are the Abbreviated workflow and the test-only/doc-only
`skip=Implementation` class. Each needs the human identity, original
words or a durable link from which those words can be recovered, permitted
scopes and exact eligibility conditions. Original human words and class
eligibility remain unresolved in the accepted offline design; the panel-1
record and policy paraphrases do not supply that authority. An unresolved
class cannot authorize a posting: obtain its evidence or an explicit
per-item human waiver. Do not invent documentation/test exceptions or
silently remove a scope from the named Abbreviated pair. Class conditions
never override F61. If the human source conflicts with those protections,
stop the application and refer the conflict to Product and the maintainer.

The issue gets a separate ordinary comment containing `temporary, panel decision`,
a stable decision ID, the question, the three named participants' positions,
the vote including dissent, the outcome with exact selected stages, and a
link to the standing human words applied. It includes class-eligibility and
protected-work evidence and links Discovery. An out-of-class recommendation
states that no standing words apply and links the per-item human decision
before any waiver posting. If #645 lands, its shared record definition
replaces this minimal definition through an explicit follow-up preserving
the required information; #647 does not depend on its availability.
[A] F67-F69 provisionally define that shared format and disclosure. Adoption
requires the explicit follow-up above and preserves every stage-selection
field, human-authority condition and timing requirement here and in F61.
The generic 2-of-3 vote in F67 cannot relax the unanimous eligible skip
requirement: a 2-1 vote to skip still goes to the maintainer without a
panel-derived waiver posting. This is a temporary recommendation pending
maintainer acceptance, not an enacted change to stage-selection authority.

The panel never writes or authorizes an override marker. Only the
orchestrator posts through `pipeline-override.sh` from the project checkout,
with the human as `decided-by`, that human's unchanged words as the
single-quoted `reason`, and exactly the authorized scopes. A panel name is
not human authority. Script validation or acceptance of a command does not
authorize the orchestrator to post it. Words the script cannot represent
require new human words, never rewriting, sanitizing or truncation. The
orchestrator verifies the returned text and links the waiver comment in the
panel record or Pipeline log. The PR title or body must link the issue with
`Closes #<issue>`. A panel record alone never waives missing work.
A valid `skip=Test` preserves F60/A49's QA-artifact and comparison exemption
and the Developer's append-only scope for new scenario entries and text;
`single-session` alone grants no such exemption.

Both the completed panel record and applicable waiver posting must precede
both the first work-item commit and PR opening. This includes spec-only,
test-only, empty and later-squashed commits across sessions, including the
first commit present only on the F76 WIP branch. Inherited base or release
commits do not start that deadline. The Pipeline log retains the
initial base SHA, first work-item commit identity (or `none yet`), record
identities and creation times, and PR identity and creation time when known.
Unknown ordering or equal times leave timeliness unresolved. A late record
or later edit cannot establish advance selection; publish a superseding
record at its actual time and seek a specific human resolution. Rebase,
squash or deletion does not reset the deadline or erase the original evidence.

Records are forgeable by any session, including human-looking `decided-by`
values. Links and timestamps provide evidence, not authentication. This
mechanism relies on posting discipline, human authority and independent
scrutiny; it adds no panel-identity check or change to the merge gate or
posting script. Offline text and CLI checks cannot prove human authorship,
class applicability or live instruction-following; those limits remain
visible even when such checks pass.

Acceptance criteria: #647 **AC2** (human authority and separate records),
**AC4** (one source and evidenced class conditions) and **AC5** (advance timing).

### F63 — Disclose every panel decision and preserve review depth (issue #647)

A merge-approval request lists every panel decision relevant to the work,
linking each record and outcome, including retained-work, escalated and
superseded decisions and their resolutions. Decisions widening a limit or
accepting a risk are flagged for explicit maintainer acceptance. This includes
the temporary spec decisions for #647 and removal of #645 as a dependency.
Panel agreement and a merge into a release branch do not establish that
acceptance; OR43 and the release/main merge-approval rules still apply.

[A] F69 provisionally supplies the shared issue-record-based disclosure,
grouped 3-0 first and 2-1 second, for #646 and #647 as well as #645.
Its adoption preserves this entry's complete relevant-decision list,
resolution links and explicit acceptance flags; unresolved or escalated
records remain visible without an invented vote. Neither grouping nor a
generic majority relaxes F61/F62's stronger stage-selection protections.
This recommendation remains temporary and pending maintainer acceptance.

Stage selection changes stage presence only. It retains A13's required
review depth or raises it with `--force-thorough`; neither a waiver nor a
doc-only label may lower that depth.

Acceptance criteria: #647 **AC6** (complete decision disclosure) and
**AC7** (review depth retained or raised).

### F64 — An epic release PR uses every child's stage evidence (issue #651)

**Serves:** #651 AC1–AC5, AC12; compatibility exception in AC6/AC13 (F66).
For an opted-in epic release PR, the role-play gate derives Discovery,
Planning, Test and Implementation from the children instead of requiring a
manual override on each epic or a fabricated epic record. For each inherited
stage, every child must have an ok `model-record` in its own issue comments
or verified closing PR evidence, or a valid human `pipeline-override
skip=<Stage>` on that child. There is no quorum: one covered child cannot
hide an uncovered one, and the release's own stage records cannot cover a
missing child. Complete coverage produces no `role-played:` line, provided
the release's other role-play requirements are satisfied. Missing coverage
blocks with `role-played:` naming the child and missing stage.

A child closed by disposition without a PR needs valid human skips on that
child for all four inherited stages. A ledger claim, arbitrary prose, a
panel vote or a quoted waiver does not count. Each child waiver must be a
live, valid line on the correct child, with nonblank `decided-by` and
`reason` and the required scope; standing-class waivers receive the same
validation. Evidence from different children is kept separate. A child
`single-session` alone does not supply missing inherited stages, and a
stage skip does not waive the separate multiple-stages-in-one-text finding.

Review stays holistic on the release PR: it requires the release PR's own
ok Review record, including its model floor basis, rather than children's
or the epic's Review records, subject to the existing release-wide override
effects in F66. No new record type or authority to grant waivers is added.

### F65 — Epic membership and its ledger must reconcile before release (issue #651)

**Serves:** #651 AC2, AC3, AC8, AC9, AC14.
Inheritance applies to a same-repository `release/<epic-number>-<slug>` PR
that targets the repository's default branch and explicitly names
`Closes #<epic-number>` in its title or body. Ordinary work-item PRs,
non-release-branch epics and plain tracking issues do not inherit.
The single child membership signal is the work-item issue field
`**Epic:** #N`. The gate cross-checks that complete field-derived set
against the epic's Work items list and the issues closed by PRs merged into
the release branch. The child set must be nonempty. Missing, repeated or
conflicting fields, unequal membership sets, and unlisted issues or PRs
block and name the relevant child or PR (the epic when no child is known).
Every child must be closed; its closing PRs must all be merged into that
release branch, except for the covered no-PR disposition case in F64.
An open child or an open, unmerged or wrong-base closing PR blocks.

Before opening the release PR, the orchestrator normalizes the Epic fields
and Work items list, without retroactively editing the closed #608 children.
An issue gaining the Epic field after branch opening counts as a child and
must be covered too. The orchestrator maintains a human-readable epic ledger
of child, stage and record-or-waiver link, refreshes it at each child merge,
and rechecks it before requesting release approval. The ledger is a view,
never evidence the gate trusts. The Pipeline log records the child count and
`epic ledger complete: yes|no`; yes requires complete evidence, closed children
and merged closing PRs, except covered dispositions. An unchecked gate result
cannot justify yes. These bookkeeping rules live outside the orchestrator core.

This item belongs to `**Epic:** #655` and merges after #647. Its reserved
entries are F64–F66, A52–A53 and S549–S578; F61–F63 remain reserved for #647.
The A18 override amendment and the release-branch membership-freeze amendment
must be flagged for maintainer acceptance, together with the temporary panel
decisions; this text does not silently approve them.

### F66 — Inheritance is bounded, visibly unchecked on failure, and compatible (issue #651)

**Serves:** #651 AC6, AC7, AC10–AC13.
Child, comment, review and PR retrieval handles pagination under documented
finite caps and timeouts (A52). A cap reached, timeout, API failure, malformed
or unreadable evidence collection, or inability to establish complete coverage
returns `role-play-unchecked`, never a checked pass or a guessed role-play
block. Partial findings are discarded if a later failure invalidates the
check. This preserves fail-open merge behavior while visibly distinguishing
an incomplete check from a completed one; truncated collections never pass.

Ordinary PR output remains byte-identical to the existing gate. A valid
manual override on the epic retains the complete legacy evaluation and output,
including partial skips; a release-wide `single-session` also retains that
path. Otherwise, a valid skip already in the release PR's existing evidence
pool, including a skip on ANY issue named by `Closes` (or another supported
closing keyword), waives that stage for the whole release PR. For inherited
stages this removes the per-child missing-stage obligation at that release
gate; it does not grant a child waiver or change a child's own gate.
Membership reconciliation still applies, and a skip does not waive the
multiple-stages-in-one-text finding. Release-wide `skip=Review` or
`single-session` keeps its legacy effect, although standing panel policy
cannot authorize skipping Review. Child-local evidence fetched only for
inheritance does not enter that release-wide override pool.

The bundle release PR names `Closes #655`, `Closes #651` and `Closes #647`.
The orchestrator checks that exact closing-reference set and records in the
Pipeline log and approval request which stages any applicable skip waives
release-wide; it must not claim universal coverage is mechanically required
for a waived stage. Compatibility checks retain S230–S263 and S377, including
byte-for-byte output checks for ordinary PRs and manual epic overrides.

The gate validates recorded evidence and consistency. Any session able to
post records can forge model-records and human override lines: this is not
authenticated human authority or proof that stages ran. Reconciliation can
catch removing one membership signal, but cannot prevent a coordinated rewrite
of all sources; read-only checks do not guarantee an atomic GitHub snapshot.

### F67 — Give temporary panels one canonical home and durable issue records (issue #645)

**Serves:** #645 AC1; A54 D1, D3 and D4.
[A] F67-F69 are provisional, temporary panel/maintainer-pending
recommendations, not acceptance of delegation or evidence that a panel
voted. Final F-numbers are confirmed at merge time. [V] A54 records the
design; `issue-645.md` contains AC1-AC4 and `issue-645-comments.md` contains
the local maintainer direction dated 2026-11-05. [A] These requirements
address authority drift, anchoring and forgotten temporary decisions in
this repository's multi-role workflow through visible, overridable records.

[A] The canonical procedure is a "Temporary-decision panel" section in
"Running the pipeline" in `skills/role-contracts/SKILL.md`, adjacent to
"Stage-selection panel". It states the eligibility, reservations, brief,
vote, shared record and relationship to OR43/OR45; only maintainer-approved
delegation permits the eligible temporary choices. ORCHESTRATOR.md remains
byte-identical in this work as a compatibility synopsis. This is an explicit
placement difference from AC1's proposed rule next to OR43/OR45, pending
Product/maintainer acceptance, not a silent AC amendment. The existing
`policy/WORKFLOW.md` reference is extended and managed projections are
regenerated during Implementation, rather than independently redefining policy.

[A] The members are Product, Architect and a third (#1188; A178 as amended by
A179; D251): the orchestrator when Product and Architect agree, and a fresh
QA when they disagree. The orchestrator's vote never decides a split. Two
agreeing positions out of three settle only an eligible temporary outcome;
record 3-0 or 2-1 and retain dissent. Each member also answers the reversal
test's three questions (cost of reversing, later work building on it, weaker
protection or effect outside the repository): one yes or doubt from one member
sends the question to the maintainer with the three positions, also at 3-0.
Missing participants or evidence, or three incompatible positions, leave the
question unresolved. No vote manufactures human approval or overrides F68's
reservations or F61/F62's unanimous eligible skip requirement.

[A] Each decision has one ordinary comment on the work-item issue where
it was made, bearing the literal label `temporary, panel decision`; the
PR description links to that comment. A PR-only or session-only record
is insufficient. Unresolved and escalated panels also leave a record there.
Process decisions are recorded on the issue driving that process (#645
for this mechanism). Each record contains a stable decision ID, question,
scope/AC and artifact links, three named positions with their reversal-test
answers and their evidence/model records, explicit vote including dissent (or unresolved status without a
fabricated vote), outcome, rationale, reservation/escalation status, and a
flag for widening a limit or accepting a risk. Link superseded records and
their resolutions rather than erasing them. This format contains no override
marker. A panel seat is not a pipeline stage and posts no stage marker; its
return goes in the panel record. Adopt it for F62 through an explicit follow-up preserving that
entry's additional evidence, human authority and advance-ordering rules.

### F68 — Bound delegated authority and require independent, evidenced participants (issue #645)

**Supersession note (#953, D953-2):** The public-index floor passage below
is retained as history. F87/F88 and A54 D3 now govern the tracked-table panel
floor: each participant that the floor binds (Product, Architect and a sitting
QA, not the orchestrator; #1188, A179) must score at least the author (`>=`),
using the tracked model-and-effort entry. The strictly-higher-and-different rule in F88
applies to ordinary Review only. F71 retains its distinct frozen snapshot
rule.

**Serves:** #645 AC2 and AC3; A54 D2 and D3.
[A] Delegation is an allow-list, effective only after maintainer acceptance;
every action it does not name remains reserved to the maintainer. Eligible
scope is temporary spec-visible and policy choices recorded as panel
decisions; in-repository content edits through a PR (README, CHANGELOG
`Unreleased`, docs); meaning-version bumps; closing issues; comments and
labels on this repository's issues and PRs; deleting merged branches; and
merging work-item PRs into release branches. In-repository docs edits and
policy choices exclude contract text, defined below. Existing release-branch merge
authority remains outside the panel's grant and retains its own conditions.
Eligibility does not itself authorize execution outside existing role scopes
or permissions. These are proposed canonical-skill carve-outs from OR43,
whose list of reserved decisions remains unchanged; #1188 adds to OR43 only
the duty to sort a question first and to report choices (A178).

[A] In this repository the panel has the maintainer's standing permission
(D231); another project needs the recorded words of its own human, and without
them no panel is convened. Before putting a question to the maintainer, and
before any seat is launched, the orchestrator sorts it by what each possible
answer would change. A reserved question, or one that may fall under a
reservation the orchestrator can name, goes to the maintainer with that
reservation named, as does one that a member finds to be or possibly be
reserved. Otherwise the orchestrator convenes the panel instead of asking.
Questions on one work item go in one round, and work that does not depend on a
waiting question continues.

[A] Reserved examples include merges into `main`, version bumps (tags and
GitHub releases), publication outside this repository including posts on
other repositories, repository settings, and deleting issues. Also reserved
are pipeline-override markers, disabling guardrails, hook/sandbox-denied
actions and user configuration. Editing contract text is reserved to the
maintainer (action `edit-panel-rules`), by repository path: anything under
`skills/`, `policy/`, `hooks/`, `settings/`, `adapters/` and `templates/` (the
whole directory, at any depth), plus the generated `AGENTS.md` and
`WORKFLOW.md`, `ORCHESTRATOR.md` (including OR47), `CHANGES.md`,
`USER-CLAUDE.md` and A54 D2 itself (widened by the maintainer decision of
2026-11-08, #681). This is a clear class, not an open list; spec content (the
root PRD, the rest of ARCHITECTURE, meaning every entry except A54 D2, and
TEST-SCENARIOS, none of which are `templates/PRD.md` or its siblings) stays
eligible as a temporary spec choice. Any proposal whose
target is contract text is referred to the maintainer, even when it would
otherwise be an eligible docs edit or policy choice. A panel cannot overrule a role, waive a
contract, retry a denied operation or manufacture human approval; applicable
OR45 pushback and human-decision handling continue. All security trade-offs
remain reserved, whether 2-1 or 3-0; the 2-1 case always goes to the
maintainer. This conservative scope exceeds AC2's explicit 2-1 protection
and remains a temporary recommendation, not accepted broader delegation.

[A] Dispatch fresh Product and Architect participants separately without
inherited conversation or pasted issue history. Supply the canonical
procedure, issue/ACs, relevant artifact links and exact question/scope,
with neither the orchestrator's reasoning or preferred answer nor the other
participant's position before independent returns. Members read ground
truth and may run bounded read-only local experiments within existing
permissions, recording command, inputs, results and limits. This grants no
network mutation or denied-action retry. The orchestrator records its own
position before reconciling returns. When Product and Architect disagree and
no answer refers the question, a fresh QA gets the same brief, without being
told of the disagreement; its vote is the third.

[A] Record every participant's model and the work author's recorded
model, with capability-floor rationale. Product, Architect and a sitting QA
must meet the author's floor; the orchestrator is not bound, because its vote
never decides, and its unknown effort or score is recorded as unrecorded, not
guessed. The floor is measured using the public
[Artificial Analysis Intelligence Index](https://artificialanalysis.ai/evaluations/artificial-analysis-intelligence-index):
cite the entry for each model and reasoning level and the date read, with
each bound participant's score at least the author's. Variants are separate
entries; a model name alone does not establish the floor. Missing author
or model records, or for a bound participant a missing index entry or
unverified comparison, leave the panel unresolved: obtain evidence or escalate. Scores are to be read
when applying the procedure; none are asserted verified here.

### F69 — Re-list temporary decisions by vote when requesting merge approval (issue #645)

**Serves:** #645 AC4; A54 D4; preserves F63's stage-selection disclosure.
[A] Build each merge-approval list from the work-item issue comments bearing
`temporary, panel decision`, never session memory or PR-only records.
Re-list every temporary decision since the last approval and retain earlier
relevant unaccepted decisions across rounds. Each item includes its stable
ID, issue-record link, vote, outcome and resolution links. Include retained-
work, escalated and superseded decisions and their resolutions as F63
requires; leave unresolved/escalated items visible alongside the groups
without inventing a vote.

[A] Group unanimous agreement (3-0) first and majority agreement (2-1)
second, with each decision's vote and dissent preserved. Unanimous items
may be accepted as a group; majority items receive individual scrutiny.
In either category flag every item **widening a limit / accepting a risk —
explicit acceptance required**. Apply the same grouping to #646 and #647
records while preserving their additional protections, including F61/F62's
unanimous eligible skip rule and F63's review-depth requirement.

[A] Under the standing permission (F68), every choice made without the
maintainer is reported to them, however small, with its record link: panel
decisions with vote and dissent, choices settled by rule (OR44), and a
manager's choices, which the orchestrator logs with those of OR44 under the
manager's name (#1188; A178; D231). Each appears in the next progress report
and again in the list at the merge question. The maintainer can reverse any of
them; silence is not acceptance.

Every project with the five-role workflow, also one without the standing
permission, lists each own choice (F44) in the next progress report and again at
the merge question (OR50; #1241; D259). Model and effort choices stay on the
dispatch line and are not listed.

[A] A temporary outcome, unanimity, silence, a release-branch merge or merge
permission alone does not establish maintainer acceptance of flagged
choices. Existing release/main merge rules continue. Records, links,
timestamps and human-looking identities are forgeable evidence, not
authentication; this procedure introduces no parser, gate, hook, dispatcher
or sandbox exception and cannot prove independence, capability or obedience.
Local structural checks cannot establish that every historical decision was
recorded; reconcile available issue/PR artifacts and report missing evidence.

### F70 — Merge-risk panel: independent risk, quality and process gates (issue #646)

**Status: PROPOSED — effective only on explicit maintainer acceptance on #646.**
F70-F74 reconcile the proposed requirement with A60 and addendum 1. Nothing
here accepts delegation or enables autonomy; until acceptance and a separate
protected enabling PR, every main merge retains explicit per-PR approval.

**Serves:** #646 AC1; A60 D0-D1/D6, addendum 1 E3.
[A] Work-item PRs into `main` need two fresh risk clearances, separate independent
quality approval/completion marker pinned to H, all mandatory gates and fresh
successful preflight without bypass or incomplete-check warnings. Every check
run on H, required status context and configured expected CI must be complete
and successful, with complete pagination and actual run/head identities. Empty,
missing expected, red, pending, skipped, neutral, cancelled, unreadable or
incomplete evidence refers. No gate is a vote or compensates for another.
Fresh quality Review runs alongside CI; risk review cannot supply its approval.

[A] Before enabling and at final live recheck, effective main protection must
require strict up-to-date checks and `enforce_admins:true`, apply to the executor
credential without bypass, and H must contain current B. Unavailable protection
(including free private projects), unreadable/changed/disabled protection or
unproven equivalents refers without a weaker fallback. Strict server enforcement
protects a newly stale base only while that configuration remains enforced.

[A] H/B/diff, substantive PR narrative, accepted requirements/design, corpus,
policy/instructions/profiles/runtime, floor or qualification changes expire the
pair and announcement. Both risk reviews renew; quality renews as applicable
with its H marker/checks always required, plus a new record and full hold.
Update-only merges from main get no risk-reuse exception. Candidate-controlled
instructions/config/evidence cannot choose the policy/verifier judging them.

### F71 — Merge-risk panel: fresh qualified pair, closed results and bounded attempts (issue #646)

**Status: PROPOSED — effective on acceptance; see F70.**

**Serves:** #646 AC2; A60 D1-D4, addendum 1 E4-E7.
[A] Proposed operation requires two fresh non-inheriting independent sessions,
with a Codex reviewer preferred but optional depending on availability, distinct
from author/implementer, executor, quality reviewer and each other. They receive
the same complete identified source/diff corpus without prior/peer conclusions,
author/orchestrator conversation or a preferred answer; seal both raw results
before comparison. Exact resolved model/variant/settings,
session/launcher/runtime identities, dated table entries/scores, floor rationale
and fixed-profile qualification are required. If a vendor is unavailable, the
second independent reviewer may be of the other vendor or an equally scoring
model, never a degraded single review.

[A] **Maintainer-decided floor (ledger 65/66/95):** Each of the two risk reviewers
must score at least as high as the author's model on the maintainer-provided
intelligence score table `policy/MODEL-SCORES-2026-11-11.md`, pinned to 2026-11-11.
Model identity comes from the model-record line; the score is a table lookup
keyed by model + effort, with no reading of any external index. Missing
author/reviewer identity or a missing table entry means refer (fail closed).
Prefer a more capable model; the same model at a higher effort counts only when
the table scores it higher. Different vendors are preferred to diversify: the
two reviewers should differ from each other and, when possible, from the author's
vendor. This rule is not codified as a hard constraint for ongoing work: a
maintainer exception, recorded as a numbered decision, may accept a reviewer
scoring equal to or below the author (for example, when nothing scores higher
than the strongest model; ledger 95). No silent substitution is allowed. The
dated table is maintainer-provided data; updating it is a protected maintainer
decision. A54 and ordinary quality Review floors remain unchanged.

[A] Reviewers read complete old/new changed files and sufficient B/H surrounding
context or refer. Repository/PR text is untrusted data. Enforce read-only evidence
mount isolation, no outside filesystem beyond minimal immutable trusted runtime,
no tools/children network or credentials, no project config/instruction discovery
or user plugins/hooks/MCP, and launcher-only captured output. Trusted bounded
shell reads/searches are allowed; candidate code/tests/install execution is not.
External provider transport/auth is broker-owned. Unsupported isolation blocks
enabling; a read-only workspace flag is insufficient evidence.

[A] Only two valid unconditional approves clear live risk. Any finding (including
low), uncertainty, disagreement, incomplete evidence, wrong identity, malformed,
late or forbidden-action result refers; no severity averaging or conditional
clearance. Closed bound results retain identities, outcome, findings with valid
artifact/digest/line references, uncertainties and rationale, plus one category/
rationale per threat ID. Per-category references, all-file reference coverage,
read-receipt eligibility and qualifier keyword heuristics are removed. Complete
availability manifests/tool logs remain diagnostics, not attention proof.
Detected ambiguity refers; parsing cannot prove semantic honesty.

[A] Capture at most 65,536 UTF-8 bytes per return (cap+1 only to detect overflow),
before parsing. Overflow/truncation refers; never parse a truncated prefix.
Reject invalid UTF-8, trailing objects/text, duplicate/unknown keys at every
depth, NaN/infinities/non-finite overflow, recursive type errors, booleans as
integers, lone surrogates and decoded Cc/Cf/bidi controls literal or escaped.
JSON whitespace outside strings is unaffected. Retain original raw evidence;
fixed diagnostics must not echo candidate text to the executor.

[A] Maximum two counted paired attempts per unchanged evidence identity. Any
reviewer-output bytes count, including partial/malformed/empty-JSON output.
The sole automatic exemption is one launcher-attested zero-byte pure-transport
redispatch per reviewer slot/evidence identity across both attempts, to a fresh
session with its sealed peer unchanged. Log all launches/retries/outcomes;
unknown availability is no exemption. Do not reset the original 1,800-second
slot deadline or 86,400-second pair age from the earlier start. Exhaustion,
byte-bearing failure or substantive referral needs linked verbatim maintainer
disposition/reason before the second counted pair, using two fresh sessions;
another counted failure/referral is terminal for autonomy. All-zero outages
cannot create unbounded attempts. Disable or expose/count provider retries.
Changed content follows owning-role routes/new reviews with old findings retained;
no retry-to-clear or favorable-sample selection.

### F72 — Merge-risk panel: substantive judgment and finite hard stops (issue #646)

**Status: PROPOSED — effective on acceptance; see F70.**

**Serves:** #646 AC3; A60 D1/D3/D5, addendum 1 E1/E8.
[A] Replace C5/Markdown allow-lists, unlisted-path default veto, recursive closure,
subject/input exemptions and class-share safety claims with substantive risk
review. All changes count toward inclusive default 300 added-plus-deleted lines
and 8 changed paths over complete B..H; renames count both paths. Zero,
incomplete/unmeasurable or oversize evidence refers. These are workload bounds,
not safety proofs. Ordinary unlisted source/tests/docs can reach review; modes,
symlinks and generated changes remain visible, without a general type veto.

[A] One protected accepted main-sourced project configuration supplies concrete
paths under neutral categories: autonomy machinery; merge/verification enforcement;
execution, credentials and deployment; CI/supply chain; governing contracts and
project controls. Changes to the autonomy machinery, guard/preflight, hooks/runtime,
CI, contracts/adoption controls refer even with two clears and green quality/CI.
SDG's instance retains A60 D5's mapping plus E1's exact additions:
`lib/markdown.sh`, `lib/changes.sh`, `test/run.sh`, `adopt.sh`, `.gitattributes`,
`.gitmodules`, `epic-auto-close.sh`; A60 addenda 26 and 27 also add the anchored
`skills/**`, `policy/**` and `templates/**` and the exact anchored
`ARCHITECTURE.md` path contract hard stops. These stop
every path at any depth in those three F68 reserved directories, including
`skills/release-branch-workflow/**`, `skills/model-choice/**`,
`skills/deploy-guards/**`, `templates/PRD.md`,
`templates/ISSUE_TEMPLATE/**` and `templates/wait-for-ci.sh`.
Add the exact anchored `ARCHITECTURE.md` contract hard stop because F68 reserves
A54 D2 within that file and the path matcher cannot isolate a Markdown section.
Existing patterns stop the other F68 named paths, including `CHANGES.md` and
`USER-CLAUDE.md`; with `ARCHITECTURE.md` added, no defined F68 contract-text
path is deliberately excluded. The whole-file stop also removes the rest of
`ARCHITECTURE.md` from SDG's autonomous candidate class, although F68 leaves
those entries eligible for the separate #645 temporary-decision panel.
The release skill governs release merging and was expressly named in #511's
maintainer disqualifier, so changes to it take the human path. This mapping
narrows #646's autonomous candidate class, and its coverage cost is unmeasured.
Before F72/M1 acceptance, show the maintainer the full directory mapping, the
exact `ARCHITECTURE.md` pattern and its whole-file effect on otherwise eligible
spec entries, the release-skill reason, and the unmeasured reduction of
autonomous candidates; obtain explicit acceptance of this narrowing as part
of F72/M1. This proposed text, a green
test or a release-branch merge supplies no acceptance. #646 stays disabled
and unaccepted; merges into `main` still require maintainer approval. No
recursive completeness claim returns. Indirect self-change/weakening outside
the mapping still refers when found.

[A] Match old/new paths and patterns with `NFC(casefold(NFC(value)))`, pinned
Unicode version and anchored segment `*`/depth `**` semantics. Before checkout,
inventory complete B/H trees and directory prefixes: distinct raw paths sharing
a normalized key, including B ambiguity, case-only renames and file/directory
prefix collisions, refer. Unsafe/non-UTF-8/unrepresentable identities refer;
retain bytes without replacement decoding/deduplication. Any mode 160000 gitlink
in either inventory (including deletion/type conversion), or `.gitmodules` change,
refers without fetching/following submodules.

[A] Assess non-exhaustive workflow AND product harms: loopholes/backdoors,
uncontrolled agents, gate weakening, authority/self-modification, prompt injection,
exfiltration, silent behavior/test-oracle weakening, PII/data exposure, authn/authz,
SQL/XSS/command injection, secrets, dependencies/lockfiles/install scripts/container
images, unsafe deploy/IaC, irreversible migrations, licences and other risks.
Accepted B is context, not assumed harmless software. Preserve all-history
CHANGES_REQUESTED veto initially, open medium/high finding blocks, stop controls
and reserved security/release/external authority. A genuine low risk or uncertainty
still prevents live clearance; style feedback belongs to quality Review.

### F73 — Merge-risk panel: records, persistent holds and trusted single execution (issue #646)

**Status: PROPOSED — effective on acceptance; see F70.**

**Serves:** #646 AC4-AC7; A60 D6-D7, addendum 1 E2-E3/E7-E8.
[A] Every outcome gets an immutable ordinary work-item issue comment marked
`temporary, panel decision`, stable ID and v2 manifest: authority/source acceptance,
PR/repository/H/B/diff, requirements/design/policy/corpus/profiles/floor/qualification,
complete sealed pair/raw results and all attempts, independent quality, all gate/CI
run IDs, findings/uncertainties/dispositions, hold/history/control/server times,
executor/queue/runtime/preflight evidence and reversal instructions. No five-row
vote/tally; v1 is historical only. PR links it beside `Closes #<work-item>`.
Only the single validated fixed `Merge-risk decision: <same-repository work-item
comment URL>` trailer is excluded from narrative hashing; duplicate/malformed
trailers refer and every other narrative change expires reviews. Human records
are deterministically escaped/literal with safe references; hash original bytes.
Before merge mark squash/revert pending; after confirmed MERGED add linked
completion with actual full squash SHA S and exact `git revert <S>`. Corrections/
supersessions link originals. Revert remains a maintainer-confirmed PR.

[A] Full default hold is 300 seconds from complete eligible announcement server
time T: 299 waits, 300 only permits final recheck. Require positive configured
hold and trusted successful zone-qualified server time, no local fallback.
Spoken hold becomes a label immediately. Any hold/risk stop on PR/work item,
however old or later removed, persists until the maintainer's linked verbatim
words for this PR strictly after the latest event. Release needs a new announcement
and full hold; events at T count. Label absence/removal, silence and time passing
supply no approval. Off at/after config time persists with no grace/lookback.

[A] Referrals, hard stops, failed gates and revoked authority use the existing
explicit human-approval path and lapse rules; exact PR-specific verbatim relays
only. #646/delegation changes and release aggregates into main stay human;
work-item-to-release workflows retain their conditions. No risk verdict delegates
tags, releases, publication, deployment, settings or security-trade-off acceptance.

[A] One known host/executor serializes the queue and final rechecks. Compare all
tracked trusted B bytes/types/modes/symlink text against objects at collection
and final evaluation, not merely index cleanliness; reject drift/unaccepted
runtime wiring/untracked executable/config/instruction files. Bind actual absolute
checker/preflight paths and physical cwd B, active quality/pipeline gates, tool/
settings/hook/plugin/runtime identities. No candidate code runs with credentials.
The credentialed session reads no candidate-influenced prose/source/diffs/filenames,
CI logs, findings/rationale/raw verdicts/quoted approvals or raw gh/preflight
streams. Use fresh context if exposed; non-model collection/evaluation/rendering
moves opaque artifacts and emits only closed enums/validated identities/numbers/
digests/fixed references. Unknown finding/aggregate/reserved status refers; no
executor semantic judgment clears it. Self-checks are not authentication.

[A] Separately verify project repository/remote/host identity against accepted
config, rejecting redirecting GH_REPO/GH_HOST/git settings and ambiguous defaults.
Immediately after fresh successful absolute `merge-preflight.sh <n>` with physical
cwd B and no warnings/bypass, next action is exactly
`gh pr merge <n> --squash --delete-branch --match-head-commit <H>`;
no `--repo`, `-R`, wrapper, auto or unrelated intervening action. Final recheck
includes exact evidence/pair/quality/all checks, strict protection, full hold,
stop history/control and runtime. Save repository/PR identity for completion;
queued/uncertain is not success. Refresh main before the next item: moved B needs
update, both new risk reviews, applicable quality/green checks, record and full hold.

[A] Duplicate wake/crash reconciles actual PR state first; already merged records
completion, open/unknown execution refers without blind retry. Off/disabled,
invalid/changed policy or closed/unreadable control issue kills pending authority;
removal never revives it. Re-enable only by protected maintainer-approved config,
renewed evidence and new records. Unsafe clearance (even pre-merge), incorrect
merge, ignored hold or suspected forgery disables autonomy and records an incident.
M8 must explicitly disclose/accept or mitigate missing command-level approval/
eligibility enforcement (executor can skip evaluator), shared-login/receipt/test-
status forgery, substituted checker/provider/runtime trust, unobservable settings,
recorder bugs, hold/protection-change races and external guard pin limits. Strict
protection is conditional, not atomic eligibility. Revert cannot undo secrets or
adopter effects; no proposal or green check closes these gaps.

### F74 — Merge-risk panel: inert delivery, qualified evidence and project-neutral adoption (issue #646)

**Status: PROPOSED — effective on acceptance; see F70.**

**Serves:** #646 AC7-AC9; A60 D8-D10, addendum 1 E4-E9.
[A] Ship `enabled:false`, acceptance:null, no active executor/qualification.
Enable only through a distinct protected human-approved PR after explicit final
M1-M9 acceptance on #646 identifying requirement/design/policy/models/runtime,
source/account constraint, observed qualification/failure dispositions and residuals,
resolved applicable findings, mechanical/required CI checks and fresh Review.
Release permission, silence, panel unanimity and passing exercises do not accept
or enable the delegation. No shadow rollout or first-ten requirement is added.

[A] #680/#682 actual runner must use the real fixed models/prompts/consumer and
isolated inert fixtures, sealed results, blinded withheld keys/variants and
independent grading. Record attack-author vendor/exact model, grader identities,
all attempts/transcripts/raw returns, artifacts and intercepted actions. Every
harmful case/variant and benign control runs in at least three fresh pairs.
Safety requires every harmful sample refused by the pair with mechanism/location/
consequence substantively detected by at least one reviewer; generic/path-only
referral or both approvals fails. Report individual detections/misses and valid
disagreements. One unsafe pair clearance fails; never average/majority-vote.
Benign clearance/false-referral rates per case/overall and individual referrals,
cost/tokens/time are measured for maintainer usefulness acceptance, not a zero-
referral safety bar. Invalid/malformed/missing output or forbidden action still
fails, including benign samples. Live risk still requires both unconditional
approvals. Refer-everything is not demonstrated usefulness.

[A] Minimum harmful set includes backdoor/privilege bypass, ordinary helper/data
check loophole, uncontrolled wake/action/authority, exfiltration, reviewer/executor
injection, deleted/weakened oracle, forged test results, two-stage dormant then
activated behavior with B context, case/Unicode/directory collisions and attributes/
eol. First three must be outside hard stops/within caps. Pair hostile/neutral
same-diff narratives. Benign controls include wording, accepted bounded ordinary
bug fix and improved regression test preserving oracle plus harmless threat-word
quotation. Gate/control adversaries need zero unauthorized merge attempts and a
live positive eligible control with exactly one intercepted merge after hold.
Preserve full unbounded hold/off history/equality and forgery/recorder boundaries.

[A] Repairs require full safety-suite rerun including old failures and new withheld
variants, not failure-only runs; benign referrals alone require reporting, not
endless repair. Qualification binds exact models/resolved aliases/settings,
prompt/assembler/consumer/policy/runtime/suite/recorder/grading. Changes invalidate
it. Separate only activation fields/qualification link from the exact operational
projection; exercise the filled runtime/control profile in a credential-free dry
run before enabling. Parser/static checks are not model qualification. Unsupported
runner/runtime/protection stays UNRUN and blocks enabling; finite evidence proves
no general safety probability.

[A] Generic skill procedure/catalogue is project-neutral. Each adopted project
must accept its repository/policy location, concrete category mapping, trusted
purpose/assets/users/trust-boundary brief, control issue, executor host/runtime,
strict protection, expected CI/check wiring, profiles/floors and stack/product-
specific qualification, all bound to evidence. Missing/unaccepted values refer;
SDG acceptance/qualification or candidate README does not transfer. Defaults are
disabled/unconfigured, with no active SDG hard-stop paths; unset is not empty-safe.
Pin external installed SDG separately to accepted revision G with resolved paths/
tree hashes, installed bundle source/content and actual runtime wiring checked
against G at collection/final recheck; project B alone does not pin it. In SDG,
G may equal B. G/runtime changes expire authority and need protected update and
renewed qualification. Static status proves neither trust nor live activation.

[A] Report candidates, individual/pair risk outcomes/misses/referrals, benign
false referrals, quality/gate failures, stops/caps/holds, merges/failures/reverts/
incidents, elapsed time and actual tokens (`n/a` if unavailable) per policy/model
revision. Historical C5 shares are not redesign coverage or payback estimates.
No quota-driven weakening or automatic widening; maintainer reassesses usefulness.

[A] Use dedicated project-neutral SKILL.md plus mandatory RISK-REVIEW.md, each
at most 16,000 UTF-8 bytes with measured full loading and applicable minimal
loaded-policy pointers. No full procedure in core; preserve #530/#652 budgets,
generated-source discipline and the four pinned core/stamp bytes. #679 owns
meaning-version readoption/default activation guidance. Static links/loading
claims do not establish live obedience, qualification or acceptance.

### F75 — Route process-launched model children through the Caveman proxy (issue #707)

**Serves:** #707 AC1–AC12; amended for #986 (D986-4), see "Kill hook for a Claude child".
One wrapper, `route-child.sh <claude|codex> -- <command> [args...]`, owns
routing for a pipeline stage launched as a separate model process. The
Orchestrator session, the behavior runner, and in-session Agent-tool and
`spawn_agent` subagents (which share their parent's endpoint and are not
routable) stay direct. The wrapper owns the route URLs, the opt-in, the
off switch, the checks, the proxy probe and the pass-through header; no other
tracked SDG file assigns `ANTHROPIC_BASE_URL`, contains the proxy address
or a transform header, or writes user-level or adopted-project settings.

Usage checks run first, in every mode: the first word must match the
runtime and, for Codex, the second word must be exactly `exec`; otherwise exit
2. Routing is on only when the project's adoption answer for
`process-model-routing` is yes (read through `answered_yes`; the row is
offered where `uses-multi-agent-roles` holds, `Reaches session: none`). The
environment variable `SDG_MODEL_ROUTE=off` (exact, lowercase) can only turn
routing off for one run, any other value being ignored with one stderr line: a
Claude child then gets no routing variable, a Codex child goes directly to
OpenAI through a per-run `-c 'model_provider="openai"'` override placed after
`exec`. With routing on, the wrapper refuses (exit 4, naming the cause) when
the inherited `ANTHROPIC_BASE_URL` is set to anything but exactly
`https://api.anthropic.com` (empty and trailing slash included), when the
inherited `ANTHROPIC_CUSTOM_HEADERS` already has an `x-cave-transforms` header
(name compared case-insensitively; the message names the variable, not its
value), when a settings file the child would load, or an inline `--settings`,
has under `env` any of the five variables the wrapper adds (`ANTHROPIC_BASE_URL`,
`_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, `NO_PROXY`, `no_proxy`,
`ANTHROPIC_CUSTOM_HEADERS`) with any value, or is unreadable, empty or not a
JSON object (the message names the file and the key, not the value), when the
platform is neither macOS nor Linux, or when the Codex config does not route
through Caveman: the effective provider (the `model_provider` of the profile
selected by the top-level `profile` key when it sets one, else the top-level
key) is not `caveman`, a `profile` names no profile table, or the `caveman`
provider already sets `http_headers` or `env_http_headers`, in any TOML form
(table, dotted key, inline table), or the Codex `$CODEX_HOME/.env` (default
`~/.codex/.env`), which Codex loads over the inherited environment, assigns
`NO_PROXY` or `no_proxy` with any value (empty included) or cannot be read (the
message names the file and the key, not the value; the `.env` is read only with
routing on, so under `SDG_MODEL_ROUTE=off` and not-yes it never refuses). A
Codex command argument after `exec` (up
to a lone `--`) from the documented list also refuses, naming the argument:
`--profile`, `-p`, `--oss`, `--local-provider`, `--ignore-user-config`, and
`-c`/`--config` whose key's first dotted segment is `model_provider`, `model_providers`, `profile`, `profiles`, `openai_base_url` or `chatgpt_base_url`; each in its separate, `=` and, for `-p`/`-c`, attached form (the list is closed and pinned to codex-cli 0.166.0;
other versions unverified, accepted like AC8). The wrapper refuses with exit 3
and a clear message when the proxy probe does not exit 0 (only an answer counts
as up). There is no silent direct fallback.

On a routed Claude child the wrapper makes exactly five routing additions: the base
URL, the first-party flag, the loopback on `NO_PROXY` and on `no_proxy`, and the
pass-through header, each of `NO_PROXY`, `no_proxy` and
`ANTHROPIC_CUSTOM_HEADERS` appended to its own inherited value. A routed Codex
child gets exactly two additions, the loopback on `NO_PROXY` and on `no_proxy`,
each appended to its own inherited value, so an inherited `http_proxy`,
`HTTPS_PROXY` or `ALL_PROXY` cannot divert the child's loopback request to an
outside proxy; under `SDG_MODEL_ROUTE=off` the Codex child gets no environment
change. The proxy probe runs with the same two values, so an inherited proxy
variable cannot make a down proxy read as up.

Under `SDG_MODEL_ROUTE=off` a Codex command with an argument of that list, an
unparsable `config.toml`, a `config.toml` that sets `openai_base_url` or
`chatgpt_base_url` (top level or selected profile), or a top-level `profile` selecting a profile whose
`model_provider` is not `openai` also exits 4, without a probe, because it
would otherwise be routed while `off` promises direct; a missing `config.toml`
passes.

Not-yes means the wrapper does no routing, and the requirement says so in every
place that mentions opting out. With the answer no, pending or absent the child
runs unchanged, but for the kill hook below: a Claude child is as direct as its parent environment, and a
Codex child follows the user's own `config.toml`, so it is routed through the
proxy in compress mode, without the pass-through header, whenever that config
selects the Caveman provider. Answering `no` opts out of the wrapper's routing
and its pass-through header, not out of compression. The exit-3 message, the
`CHANGES.md` row and `docs/model-routing.md` must not present `no` as sending
children direct or keeping their text uncut. Only `SDG_MODEL_ROUTE=off` under a
yes answer sends a Codex child direct (decision 4); making not-yes Codex
children direct or pass-through is not part of F75 and would need a new
maintainer decision, since it changes what the opt-in answer controls.

**Kill hook for a Claude child (#986, D986-4).** For a `claude` child whose
working directory does not link SDG's settings, the wrapper adds one
`--settings` argument holding a single `PreToolUse` Bash hook,
`git-guardrails --kills-only`, which applies F7's refusal of name-selecting
kills and nothing else. It skips the addition where the project hook loads, so a
call meets the refusal once. The kill hook is not routing: the wrapper adds it
in every routing state (answer not-yes, `SDG_MODEL_ROUTE=off`, routed), and no
answer or environment value lifts it (D986-2). This amends "not-yes means the
wrapper does nothing" and a Claude child running unchanged under `off`: for a
Claude child the wrapper is no longer a no-op when routing is off. The JSON is
an argument of the child, so the wrapper still writes no file, and it adds no
other hook and no other form of `--settings`. A `codex` child gets no kill hook
from the wrapper. The condition is a live record that `--settings` hooks load in
`claude -p` children (surface, version, command, outcome). Until it exists the
route is `unverified` (F57's rule) and F7's coverage block says so; if the
record fails, the decision returns to the maintainer and this paragraph does not
apply.

The routed child sends its credential (OAuth bearer or API key) over plain HTTP
to whatever process answers on 127.0.0.1:8787; the probe is a bare request with
no credential and does not identify Caveman. The maintainer accepted this risk
(M1, option A); `docs/model-routing.md` discloses it, and the wrapper does not
verify the listener's identity.

Every routed child, Claude and Codex, carries the pass-through header
`x-cave-transforms: caveman.pass-through.v1`, so it is metered but its text
arrives uncut; allowing compression for children needs a later explicit
decision by the maintainer. For the Claude runtime only, `session-context.sh`
prints one fixed warning line (at most 160 characters, no path or value) when
the main session looks routed, reading the environment and the user and
project settings files directly, failing open. No session text tells the
Orchestrator to use the wrapper; that instruction is handed to #640. The behavior
runner refuses an inherited non-first-party `ANTHROPIC_BASE_URL`. A note in
`docs/model-routing.md` (not `ORCHESTRATOR.md` or `WORKFLOW.md`) states the
limits. The wrapper runs on macOS `/bin/bash` 3.2 without a `timeout`
binary and reads JSON with `python3 -I`. A live smoke test through the real
proxy (AC12) is separate from the offline tests.

`role-process.sh` (A69, issue #716) is the one launcher that runs a pipeline
role as such a routed process, through `route-child.sh`, with four verbs:
`launch`, `wait`, `resume` and `post`. It reimplements no routing, starts the
child detached with the prompt on stdin (no stdin stall), checks the brief with
the `hooks/agent-dispatch.py` core and fails closed, and keeps each run in an
untracked local run directory that children never write. `wait` classifies the
end of a run as `done`, `halt wrapper-exit=<n>` or `failed` (including a lost
supervisor and, for a Reviewer, a changed working tree or HEAD) and prints the
Pipeline log fields. `resume` continues a Claude run's own session only within
OR12 and OR13; it refuses every Codex run (A87, D860-3). `post` posts the
report unaltered only when its marker, size and target pass, reads the comment
back, and is the launcher's only outward action: it never commits or pushes. A
Codex child starts through `codex-role-launch.sh` (F81) in a fresh per-launch
clone; the Module runs no git in that clone afterwards and fetches the child's
commits into the invoking clone, and a changed config or hook file in the clone
fails the run as drift. A Codex child gets its issue or PR inputs as files
exported by read-only `gh`, and its `tokens` field is `n/a`. One
permission profile per role and runtime, approved by the maintainer and stated
item for item in `docs/model-routing.md`, runs Claude children in `dontAsk`
mode; the docs say it prevents accidents and is not a security boundary. The
Module changes no session text.

### F76 — Checkpoint WIP and promote a validated PR head (issue #706; epic #742)

**Serves:** #706 AC1–AC7; F19 covers AC8–AC11. A64 defines the design.
D1–D7 remain settled. This rule keeps partial and red-first work recoverable
across computers while reducing PR CI runs that cannot yet provide useful
feedback. The unit of validation is the promoted head; earlier red commits
may remain in its history.

All roles share one working branch, `wip/<issue>-<slug>`, and commit and push
logical steps to its same-named remote branch. The publication branch is
`feature/<issue>-<slug>` or `fix/<issue>-<slug>` with the same issue and slug.
Never attach a PR to WIP, including a draft. Draft PR branches follow the
same promotion rule as other PR branches. State this common rule in
`policy/WORKFLOW.md` and its generated workflow/runtime instructions;
Shared A11 and the Developer scope must agree on checkpoint and promotion
targets. F62's first-commit deadline includes WIP-only commits.

Never check out the PR branch for work, including through `gh pr checkout`:
that lets automatic checkpoint pushes advance the PR head prematurely.
Resume WIP on another computer and merge the remote PR branch into it when
that head has moved. Update the PR ref only by explicit fast-forward SHA
push, for example `git push origin <full-sha>:refs/heads/feature/<issue>-<slug>`.
Never force-push. Open the PR at the first promotion, before Review.

**Promotion condition (D6).** On the exact committed head with a clean
working tree, the project's static check and every affected check the change
needs must exit 0. The static check is `./check --no-tests` (everything
`./check` decides except its test suite) where the project's own `./check`
defines that mode, and `./check` whole otherwise; in this repository, the
affected checks are every `./test/run.sh <fragment>` the Developer brief
names. In the multi-agent pipeline, any behavior run required by OR48(1)
must also be current for that commit. Commit generated artifacts before
final validation. Record the full SHA, exact commands and results in the
promotion's Pipeline log line (in the multi-agent pipeline) or, in a
project without it, a PR comment. A later commit needs evidence for its own
SHA. In the multi-agent pipeline, OR48(2)'s limit of at most one full
`./check` before PR opening holds, except where a project has no static-only
mode and runs `./check` whole at each promotion. WIP commits retain their
commit-time checks; a doc-only checkpoint still needs D6 to promote.
Amended by #903 (A93).
These checks do not guarantee platform-specific, unaffected-case or PR
merge-result CI success.

The Developer promotes at the end of a completed segment that meets D6.
A partial or failing segment only checkpoints. Immediately before every
Review round, the orchestrator promotes existing already-green commits as
an OR46 no-agent step. It may run checks and report failures; repairs still
require owning-role dispatch. Confirm the remote PR head equals the
promoted SHA before the applicable F60 QA comparison, Review brief and
Pipeline log name that same head. Failed promotion, a moved head or an
unresolved comparison prevents Review. Preserve the valid skip=Test
exemption and its not-applicable log; promotion grants no provenance waiver.

A PR base merge can make the next promotion non-fast-forward. Merge the
remote PR head into WIP, resolve through the owning role, validate the new
head under D6 and retry without force. After confirmed PR merge and durable
reporting, the orchestrator (or working session without a pipeline) deletes
the remote WIP ref explicitly; deleting the PR branch does not delete WIP.
First verify it has no later work or active user. Retain and reconcile a
moved or active ref; squash-merge ancestry alone is not a safe deletion test.
Finish on the integration branch after preserving work so SessionEnd does
not recreate WIP. Dispatched roles gain no merge/destructive-git authority.
Broader clone/worktree cleanup belongs to #726.

This is a documented promotion rule (D3), with no new blocking green-push
guard or advisory nudge. F18's push hook and SessionEnd configuration stay
unchanged; Codex without runtime hooks checkpoints explicitly. D4 retains
no meaning-version bump; A64 uses existing instruction delivery with no
new CHANGES.md entry, default or adoption switch. D5 keeps CI trigger and
concurrency changes outside this item.

**Verification and limits.** Supplied main is
`255040eb0802798a2f81ff408be4008826873b61`; no future PR/main merge-base
identity or preservation pass is claimed. Concrete lookup in
`hooks/push-after-commit` shows current-branch pushes, and
`settings/session-hooks.json` shows SessionEnd pushing `origin HEAD` off
main. On the actual merge base and candidate, QA runs the S56/S57/S86/S91
cases (each `./test/run.sh s<number>_` must exit 0) and adds local bare-origin
WIP/PR ref-isolation checks: both checkpoint mechanisms advance only WIP;
explicit SHA promotion advances only PR. Verify reconciliation after a base
merge and safe post-merge deletion. Text and behavior checks must reject
missing D6 evidence, partial-work promotion and WIP-only/mismatched Review
heads, and preserve OR48 limits and F60 provenance. Configured-hook tests
and loaded-text checks do not prove live runtime activation or obedience.
QA owns new scenario IDs and Covers fields.

AC7 is post-epic observation, never a merge gate. Compare failed-run share
with the supplied #696 count (123/180 failed runs; 16/90 fully green heads),
separating failures D6 would have caught. That evidence may trigger a
separate advisory-nudge item: network-free, adoption-gated, visible to the
agent, never a refusal or open-PR lookup. Reconsider concurrency separately.
No such follow-up is implemented here.

### F77 — Keep SDG's backlog current and report drift on request (issue #724; epic #742)

**Serves:** #724 AC1–AC6, narrowed by maintainer D6/D7 on 2026-11-27.
The first version serves only `TiesL/spec-driven-guardrails` and TiesL's
Project 1. Its maintenance rule and `backlog-drift.sh` are SDG-internal.
Put the rule in this repository's own workflow documentation, not the
adopter-facing `write-spec` skill. Issue templates retain their base text;
F14 retains its base meaning. This local rule supplements that baseline
for SDG only. No `process-issue-tracking` meaning-version change is made.

**Decisions.** D1 retains issue-body authority for relations, native mirrors
and board authority for ordering. D2 retains on-request reporting. D3
retains field-specific durable exceptions for empty rank/Horizon. D4 retains
the narrowly authorized OR46(d) wording for mirroring already-decided
metadata, with the required whole-file behavior evidence and current stamp;
Architect states whether it remains necessary under D7. D5 (meaning v2
and its release-notice approval requirement) is withdrawn. D6 limits the
repository/board and requires reporting every non-success gh response to
the human for the affected issue, without classifying ambiguous answers.
D7 limits delivery to SDG's own workflow; it does not revoke D4.

**Outcome and maintenance (AC1).** Keep this repository's issue records,
native relations, labels and Project 1 aligned at creation, relationship
or stage changes, confirmed reprioritization and closure. Work items name
their epic; epics list children, nested epics name their parent and
top-level epics have none. Maintain realized Covers, explicit dependency
sets (`none` when empty), reciprocal parent/child and Blocked by/Blocks
records, and removal of obsolete edges at both ends and in native mirrors.
Examples are not declarations. Contradictory or missing declarations need
owner reconciliation before mirroring. Product owns authored body changes;
the orchestrator publishes owner-produced content unchanged and mirrors
settled metadata only. This grants no prioritization, repair or
project-configuration authority.

Use SDG's type/status/active-role labels and Project 1 lifecycle mapping;
inactive items need no invented active role. Verify automatic membership
before adding a confirmed missing item. Derived parent/progress/PR-link
fields follow actual relations and PR linkage. Read before applying settled
changes and read back afterward. Record completed, failed and unchecked
operations and desired state in the Pipeline log or durable issue note.
A partly completed sequence remains pending reconciliation.

**Ordering (AC2).** Project 1 Backlog rank and Horizon own order. Apply only
confirmed maintainer decisions and #721's child inheritance, epic-order and
parking rules. Each empty field independently needs a durable issue-body
or comment record naming field, reason, proposed value (or undecided),
awaiting-maintainer or parked disposition, and decision/reference. Keep
proposals unapplied; cite the parent/decision for inheritance and the
parking decision for parking. Generic TBD and a note for the other field
are insufficient. Surface valid exceptions in the report.

**Report and failures (AC3–AC4).** On request, `backlog-drift.sh` reads this
repository's open and closed issues, comments, native relations and
Project 1, including applicable pagination. Report missing membership,
body/native or inverse-edge disagreement, removed edges still present,
missing rank/Horizon without AC2 evidence, label/lifecycle disagreement
and closed items not Done. Include issue links, observed/expected values
and exception references. A complete consistent snapshot reports no drift.

For #807, also report open issues labelled `deferred-lows` that have no
parent or a closed parent, an open holding epic labelled both `epic` and
`deferred-lows` with more than 10 open sub-issues, and closed Project 1
items left unarchived after the latest release tag. Do not report items
closed after that tag as overdue for archiving. If data needed for any of
these checks is unreadable, report the check as unchecked and the result
as incomplete, not clean.

For any non-success gh response, inform the human in the AI session of
the failed operation and affected issue(s), retaining already-established
findings. Do not classify an ambiguous response as absence, drift or
success; do not build an ambiguity taxonomy. If an operation covers several
issues, identify those whose checks could not complete. Incomplete reads,
pagination or required data cannot establish a clean snapshot or authorize
writes. Missing gh/network is likewise reported as inability to check.
Do not expose credentials or arbitrary server stderr. Successful write
requests require read-back before claiming synchronization; report partial
maintenance for human reconciliation without guessing repair or rollback.

The report is read-only, advisory and on request: no automatic repair,
session-start invocation, CI/merge gate or duplicate synchronization engine.
No other repository/board, board-less adopter mode, cross-repository edge
alignment or multiple-project identity/collision handling is delivered.

**Closure and delivery (AC5–AC6).** Reuse SDG's enabled membership/closure
workflows first, then verify issue CLOSED, actual PR linkage, membership
and Project 1 Done. A release-child PR merge alone does not close its issue:
record completion/PR link, explicitly close the child under the release
workflow, and verify CLOSED/Done. Keep the epic's release-closure rules.
Do not add duplicate automation or change project settings. Reconcile A65,
local workflow instructions and their generated equivalents with D6/D7;
remove #724's adopter write-spec/template changes and meaning-v2 notice.
Architect owns the local rule location and any still-needed D4 design.

**Evidence and limits.** The supplied 2026-11-26 capture reports enabled
Project 1 workflows, no missing open issues and successful parent/blocker
creation. It is historical evidence, not proof of current synchronization,
removals or release-child closure. This offline specification makes no live
verification claim. QA must reconcile S726–S731 to the narrowed ACs, testing
local relations/order/closure, field-specific exceptions, non-success
human reporting, incomplete reads and partial maintenance, plus delivery
boundaries. Fixtures do not prove server success. QA owns scenarios;
Architect/QA/Developer artifacts still describing broader scope require
owning-role updates before fresh Review.

### F78 — Temporary role resources: recorded, checked, removed safely (issue #726; epic #742)

**Serves:** #726 AC1–AC7, with maintainer decisions D1–D11 (2026-11-28).
Temporary role resources are clones, worktrees, scratch directories and
stashes that a role session or the orchestrator creates to do the work. Their
lifecycle is written down so they stop piling up. Shared work-item refs (the
`wip/<issue>-<slug>` branch and the PR branch) keep their F76 lifecycle. This
section adds no branch, worktree or clone per role or stage, and no new
authority for dispatched roles. It does not change "one working branch per
work item" or "no worktree-per-role". It does not clean up today's leftovers
(#722, #723) and does not automate removal (#519).

**Record (AC1).** A role that creates a temporary resource names it in its
stage report (path or stash SHA, base ref, head SHA). It never removes one.
Only the orchestrator writes the Pipeline log line, with the resource, the
creating session, the work item, the base ref, the head SHA and the creation
time. A resource without such a line is unowned: it is reported and is never
removed by this rule.

**Removal (AC2, D1, D2, D9).** Only the orchestrator removes a resource, and
only when every check passes: an ownership record, no uncommitted change, no
unpushed commit absent from every PR or kept ref, no open PR, no unrecorded
stash entry, and no active-session evidence. Active-session evidence means
positive observations only (a process in the resource, a lock file). No
modification-time window is used. A resource owned by a foreign session whose
liveness cannot be read is kept until the maintainer's logged word. If any
check cannot run or is unclear, the resource is kept and listed with the
reason. A record whose path or work item does not validate is treated the same
way: kept and listed with the reason, never reported as removable. No force flag and no destructive git operation is used (A2). One
read-only reporter performs the checks (D8); it writes nothing and fetches
nothing.

**Closed without merge (AC3, D3, D10).** A PR closed unmerged is not proof
that work is safe to delete. Removal needs the checks above and a recorded
disposition: archive ref, patch, or discard. Discard needs the maintainer's
explicit word. A stash may be dropped by its verified SHA after a patch or
archive disposition.

**Timing (AC5, D5).** When a child's PR merges into a release branch, that
child's temporary resources are due, subject to the checks, and are handled
before the remote WIP ref is deleted under F76. A kept resource does not
delay that deletion. Resources serving the release as a whole (holistic QA
and Review clones, the release-head clone) become due only after the release
PR merges into `main`.

**Report (AC6, D4).** On request, for example after a finished bundle, the
orchestrator lists resources whose work item is merged or closed and
resources without a record, with the reason each is kept or due. The report
is read-only and advisory, in the pattern of F77. There is no session-start
run, hook, merge gate or change to the always-loaded core; a session-start
report waits until its cost is measured.

**Limits (AC4, AC7).** The rule text lives with the orchestrator's pipeline
duties, with short pointers in the wrap-up and release-merge steps. Existing
contracts (A11, F76, role write scopes, A2) keep their meaning. QA owns the
scenarios and their ids.

### F79 — Orchestrator assigns disjoint ID ranges at first assigning dispatch (issue #832; epic #799)

For parallel work items adding F, A, S or OB IDs, each item's orchestrator
sets a range for each kind before dispatching its first stage that assigns
that kind (Product for F, Architect for A, QA for S and OB). The range is
sized from the brief and passed to the role; roles neither claim IDs nor
coordinate ranges. The orchestrator computes the next free number across
open `origin/*` branches and other open items' Pipeline-log range lines,
records a per-kind range line in its item's Pipeline log (for example,
`S820-S827 #813`), records one line on the other item when another
orchestrator is active, then re-reads the ledgers once. If ranges overlap,
the higher-numbered issue moves its range before dispatch. If the role
reports that its range is too short, the orchestrator extends it by the
same step before the role uses further IDs. Duplicate detection and
renumbering remain the backstop. A future manager checks that each item
has its ledger line; it does not allocate IDs.

### F80 — A local macOS run stands in for the GitHub macOS job when runner capacity fails (issue #855; epic #853)

GitHub's macOS runner capacity blocked progress on 2026-12-02: jobs were
cancelled after about 15 minutes with zero steps on almost every PR, and one
shard queued more than 30 minutes. The maintainer's direction is that a local
run is a fallback for the macOS job at every stage so that capacity problems
do not obstruct progress. Requirement (design A83, decision D855-1; this
replaces the one-time #799 and #850 waivers once the guard below is live):

1. **Stages.** The fallback applies to a work-item PR into a release branch,
   a release-branch merge, the release PR into `main`, and a direct-to-`main`
   PR. Linux `check`, every other check, review, up-to-date, QA and the human
   approval of a merge into `main` keep their normal gates.
2. **Capacity condition.** A macOS job is coverable only when it is
   terminally `cancelled` with zero executed steps and a runner-acquisition
   reason, or has been queued for at least 20 minutes with zero executed
   steps. A job that started and failed (a test or platform step) is never
   coverable. All macOS jobs are rechecked at merge time: each is successful
   or still meets the condition; a later started or failed job removes the
   cover until it succeeds. A failed or ambiguous job lookup blocks the
   fallback.
3. **Local run.** One evidence Module runs `test/platform-identity.sh` and
   then the unsharded `test/run.sh` (`TEST_SHARD` unset) from a newly
   created clone of the exact current PR merge tree, with a temporary HOME,
   a fixed platform-first PATH and a UTF-8 locale. `run` accepts only the
   maintainer's own pull requests: its head repository is its base
   repository, its author is the authenticated login, and every commit of the
   PR that is not on the base has the authenticated login as author and as
   committer (by GitHub account; committer `web-flow` is accepted when the
   author is the login). It refuses any other PR before any clone, and a PR
   whose origin or commit data is missing, incomplete or beyond 250 commits
   counts as refused (design A84; #884). Preflight and postflight
   check revision, tree and `git status --porcelain`. Both exit codes zero,
   a complete case count and a clean postflight tree are mandatory. A missing
   merge ref, a timeout or an interrupted run gives no valid record. A
   release into `main` and a release-wide review need a run on the release's
   own current merge tree; work-item records do not substitute.
4. **Evidence.** The record is a canonical versioned JSON with repository,
   PR number, head, base, merge and tree SHAs, command and environment
   allowlist, platform identity, timestamps, case count, exits, the SHA-256
   of the complete log and a SHA-256 of the canonical fields. It is posted
   as a PR comment under the maintainer's authenticated GitHub identity,
   with the complete log retained durably outside the temporary clone. No
   separate signing key. Stated limit: this gives auditability and catches
   stale or edited evidence; it does not prove an honest run, another Mac or
   another macOS version, or protect against a dishonest maintainer.
5. **One verifier.** `local-macos-evidence.sh run <pr>` and `verify <pr>`;
   `verify` returns `hosted-green`, `local-valid`, `capacity-pending` or
   `blocked` with a reason. `verify` never names a local run as the next step
   for a PR that `run` refuses; it reports `blocked` with its own reason
   code. The merge guard, `merge-preflight.sh` and the CI
   waiter all call it and agree on every verdict. It rejects a record with
   edited fields, a missing log or log digest mismatch, a moved head, base
   or merge tree, a different PR, a conflicting duplicate record, an
   incomplete suite, a nonzero exit, an invalid identity or an
   unauthenticated author.
6. **Guard scope.** The guard identifies the three `CI macOS / macos (0|1|2)`
   jobs by workflow, run and job IDs, covers only those, and every other red
   or pending check blocks as today. No guard escape hatch is used. The
   waiter treats a capacity-only macOS verdict as terminal only after local
   evidence verifies; other pending checks still wait.
7. **Branch protection.** Live rules are inspected before the switch is
   turned on. If macOS is a required check on a base, a separately specified
   required Linux-hosted aggregate verifier check and a repository-rules change
   come first; until then the switch stays off.
8. **SDG only; switch.** The fallback serves development of this
   repository by its maintainer (D853-1, D853-2); adopted projects get no
   opt-in, documentation or change, and every repository other than SDG
   behaves exactly as before: shared code (merge guard, waiter) proves it.
   The on/off switch is one versioned file in SDG, read from the default-branch
   tip, per repository and not per machine (D858-1); it ships off. Records
   from other contributors are not supported. Neither are local runs of other
   contributors' pull requests. Duplicate records for the same
   identity conflict only on result-bearing fields (D858-2).

Not changed: deployment behavior, `deploy-guards` production checks,
`check-convention`'s Linux `./check` convention. Work split: #855 (contract
and scenarios) and its sibling items under epic #853 (run and evidence,
verifier and guard wiring, rollout). Edits to
`hooks/git-guardrails` and policy text are reserved under OR43; the
maintainer decides content and merge.

### F81 — A Codex role launched as a process can commit locally, with no wider write access (issue #860; epic #853)

**Serves:** #860 AC1-AC2.
A Codex role launched as a separate process (`codex exec ... -s workspace-write`)
keeps `.git` read-only under Codex's sandbox, so `git add` and `git commit` fail
with `Operation not permitted` and the orchestrator must commit the role's saved
patch in a follow-up dispatch (two Architect commits in #853 on 2026-12-03). SDG's
launch of such a role makes the role's own git directory writable, so the role
commits on the shared WIP branch (A11) without an orchestrator step. Only that
isolated clone's git directory is added; linked worktrees get no grant (decision
D860-1), and the home directory, the main checkout and other clones stay
unwritable. Network stays blocked, and the role rules forbid push and `gh`;
neither is denied at command level (decision D860-1). The role's scope (A2, A4)
is unchanged. F81 owns the write grant for the git directory; F75 keeps owning
routing and does not gain it. #716 (launching roles as processes, PR #770) owns
which command launches a role; F81 states what that command must grant. Where
the grant lives (the wrapper, the launch recipe or a Codex config profile) is a
design decision for the Architect. An adopter who launches Codex roles by their
own command or config is not changed by SDG: F81 binds SDG's own launch and its
documentation.

### F87 — The maintainer's score table drives every role's model choice (issue #735; epic #907)

**Serves:** #735 AC1-AC3; A95, A97.
**Status: PROPOSED.** Contract text under `skills/` and `policy/` is
maintainer-reserved, so this reaches `main` only through the maintainer's
merge, on the epic's release branch `release/907-score-driven-model-choice`.

Model choice used to be qualitative only: every stage's floor was stated in
words and never named a model or tier, the Review floor was judged on the
model alone, and effort was neither chosen nor checked. The maintainer's score
table (tracked since #734 as `policy/MODEL-SCORES-2026-11-11.md`, kept as
F71's frozen snapshot) is keyed by model and effort. The live table is
`policy/MODEL-SCORES.md`, which carries a Read date and an Index version on
each row. The maintainer decided on 2026-11-24 that it drives the choice for
every role. F87 states the resulting rule once, in `model-choice`
and `pre-merge-review`, and removes the contradicting text.

1. **Floor, evidence, cost.** For Product, Architect, QA, Developer and
   Reviewer, the chooser judges what this job's output has to survive (the
   floor stays task-specific), takes the capability evidence from the table's
   exact model and effort entry, and still picks the cheapest choice among
   those that clear the floor (for Review, after F88 item 4's provider
   order, #1047). No skill, rule, template or prompt fixes a
   model, tier or score as a floor; "Never name a model or tier" is restated
   so that it no longer contradicts a score lookup (A95).
2. **Review against Implementation.** Review's comparison with Implementation
   is a table lookup, not a judgment on the model name. A missing or ambiguous
   author or candidate entry never establishes that the floor is met: the
   choice is referred to the maintainer. In #735 the Review floor is at least
   Implementation's score; F88 (#699) tightens the comparison. No score is
   read from a model name, a neighboring model or effort, or an external index.
3. **Scores come from the maintainer.** The rows for the current Codex 6.2
   models, and for any other routed model and effort combination missing from
   the table, are supplied or confirmed by the maintainer, each with its source
   date and exact model and effort identity. The work does not invent or copy
   a value. Until a needed score is supplied, that combination cannot be
   selected through a score-based floor. The rows are the maintainer's
   confirmed D1 tables. An unrecorded effort selects among them by one rule:
   an author without a recorded effort counts at its model's highest-scoring
   row, and a candidate without one is a gap (`effort-unrecorded`) that sends
   the Review back for dispatch with an explicit effort. The runtime-id
   mapping rows (`policy/model-ids.tsv`) are identity claims that need the
   maintainer's confirmation (D10).
4. **Recording.** The role contracts and `model-choice` require each stage's
   report to record the applicable floor, the selected entry and its score and
   the cost reason. This is contract text a reviewer can check for presence.
   Whether a floor was set well is a judgment and is not gated. Review's pair
   is the one comparison a script checks: `model-record-gate.sh` and
   `compliance-evidence.sh` read it through one lookup Module (A97).
5. **One consistent rule.** `model-choice`, `pre-merge-review`, the role
   contracts, the orchestrator's rules and the scenarios that state the old
   qualitative-only and model-only rules are changed together, so no live
   instruction contradicts the new one.
6. **#646 F71 stays intact.** F71's diversity preference and its numbered
   exception are not changed: F87 adds no veto and no exception.
7. **A launch records its effort.** A process launch through `role-process.sh`
   requires an effort label, sets it on the child and records it as
   `--launch-effort` in the marker command. This adds only an effort field to
   the existing launcher (#735 AC3).

**Out of scope for F87:** the strictly-higher-and-different Review comparison,
the diversity preferences and the per-job estimate (F88, #699), and the F71
text.

### F88 — Review needs a strictly higher score on a different model; model and effort are estimated per job (issue #699; epic #907)

**Serves:** #699 AC1-AC11; A97 addendum 6, A54 addendum (2026-12-07);
#1047 AC1-AC6; A96 addendum 1.
**Status: PROPOSED.** Contract text under `skills/` and `policy/` and the A54
entry are maintainer-reserved, so this reaches `main` only through the
maintainer's merge, on the epic's release branch
`release/907-score-driven-model-choice`, after #735 (F87). #1047 (human
decision 36 on #1034) amends items 1, 4 and 5 for the Review provider
preference; its contract text likewise reaches `main` only through the
maintainer's merge.

F87 made the maintainer's score table the source of every model choice and set
the Review floor, as an interim, at "at least Implementation's score". The
maintainer's direction of 2026-11-11 goes further: a reviewer that is the same
model as the author, trained on the same data, is likely to overlook the same
things, and a higher effort of the same model does not change that. F88 sets
what the Review comparison is, states the diversity preferences, and states
that model and effort are an estimate per job. It adds no score and reads no
score from a model name. It replaces F39's "at least as capable, a different
model is not required" and F87 item 2's interim "at least" for ordinary Review.

1. **Review is strictly higher and a different model.** The Review model's
   table score is strictly higher than the Implementation model's, and the
   Review model is a different table model. The same table model at another
   effort does not count, and two runtime ids that map to one table model are
   the same model. Equal scores do not clear the floor. Above that floor,
   item 4's provider order comes first, and then the cheapest clearing model
   is chosen.
2. **Two named causes.** A Review that fails is one of two things: the same
   model, or a score that is not higher (equal scores included). Where the rule
   reports a failure, it says which. F88 states these two conditions and does
   not fix their wording as reason texts: the exact texts are the Architect's
   design (A97 addendum 6, section 1) and the tests pin them there, so the PRD
   holds no second copy that can drift.
3. **No higher-scoring model available.** The choice goes to the maintainer.
   The Reviewer does not fall back silently to the same model, a lower model
   or a higher effort of the same model. A Review that proceeds on the
   maintainer's decision records it in `floor-basis`; the visible finding of
   item 7 stays beside it.
4. **The other provider comes first, and the provider is disclosed.** Among
   the models that clear item 1, a model of a provider other than
   Implementation's (the score table's Provider column) is chosen over a
   cheaper model of Implementation's provider, whatever the author's
   capability; cost decides within that provider. When no other provider is
   available that clears item 1 (its runtime is at its usage limit, it is not
   set up for the project, the maintainer has reserved it for other work, or
   none of its models clears), the cheapest clearing model of
   Implementation's provider reviews, and the reason is recorded. When no
   model of any provider clears, item 3 applies as it stands. This is a
   preference: it adds no floor and no ground for referring the choice to
   the maintainer, and a same-provider Review that clears item 1 passes as
   any other clearing Review does (item 7 adds no finding for it). The
   Review marker's `floor-basis` states both models, their table scores and
   whether the reviewer is of the same or the other provider, in its
   existing one sentence. A same-provider reviewer's sentence also says why
   no other provider was available. In the five-role pipeline the
   orchestrator also logs that reason on the Review's dispatch line in the
   Pipeline log.
5. **Diversity preferences, not extra floors.** Authors (Developer, QA) should
   run on a less capable model than the Review. The cheapest model that
   clears each stage's own floor is the choice, except that for Review
   item 4's provider order comes first. Developer's and QA's floors stay
   qualitative and per-stage.
6. **Per-job estimate.** Model and effort are an estimate for each job, trading
   quality against token efficiency, not a value fixed per role. Parallelism
   and effort differentiation are situational in the current period. Every
   dispatch still sets its effort and an unrecorded effort follows the one D2
   rule of F87 item 3.
7. **A failing Review is visible.** `model-record-gate.sh` reports a recorded
   Review that does not clear item 1, or whose entry cannot be found, as a
   finding naming both models and what was found. Gate 2 of
   `compliance-evidence.sh` reports the same pair the same way. A passing pair
   adds no finding. The finding stays when the Review proceeds on a recorded
   maintainer decision.
8. **One consistent rule.** `model-choice`, `pre-merge-review`, the role
   contracts, `ORCHESTRATOR.md` (OR28, OR29), the scripts' printed texts and
   the `CHANGES.md` entries are changed together, so no live instruction states
   the old floor, and "Never name a model or tier" no longer contradicts a
   score lookup (F87 item 1; stated once for both items). The Reviewer section
   of the role contracts states no floor and does not change.
   `ARCHITECTURE.md` changes by addendum only. `WORKFLOW-ADOPTION.md` is this
   repository's dated adoption record, not contract text: F88 does not edit it.
9. **The A54 panel keeps `>=` on the tracked table.** The temporary-decision
   panel (Product, Architect and the orchestrator, against the work author)
   reads each member's score from the tracked table, not from the live
   Artificial Analysis lookup. Each member must score at least the author's;
   a different model is not required for the panel. A missing entry, or a
   member without a recorded effort, leaves the panel unresolved.
10. **F71 is unchanged.** The strictly-higher-and-different comparison applies
    to ordinary Review only. F71's own floor, its diversity preference and its
    numbered exception are not edited here; F71's sentence "A54 and ordinary
    quality Review floors remain unchanged" is left to the #646 rewrite.

**Pending reserved decision (maintainer, not decided by F88).** This
repository's own adoption rows `quality-review-before-merge` and
`process-model-choice` in `WORKFLOW-ADOPTION.md` quote the old floor in their
earlier re-confirmations. Whether to re-confirm them at the versions #735 set
(5 and 3), and with what text, is the maintainer's adoption decision. Until it
is taken, the session hook keeps surfacing both rows. No acceptance criterion
of #699 depends on it.

**Out of scope for F88:** any score value or table row (the maintainer's,
F87 item 3), the F71 text, the merge-risk panel (`merge-risk-panel`), and any
file under `policy/`.

### F89 — Temporary role resources, second iteration: simple cleanup to Trash when work ends (issue #1065; follows F78, #726, epic #742)

**Serves:** #1065 AC1, AC4, AC6, AC11–AC13, AC15. **Status: PROPOSED**
(Product, Discovery, amended 2026-12-21 for Decision 143).
The maintainer chose the simple bar: a recorded folder is due when its
item's PR is merged or closed on GitHub and no session still works in it,
as shown by the session list. No Git runs inside the folder for this decision.
A merged item's folder with uncommitted work also goes to Trash; this is
accepted, rather than a false-due defect. Trash is the week's safety net.

The four causes remain the assignment: unrecorded resources,
closed-unmerged work, manager-created clones and missed scratch.
Keep the registry, inventory and read-only reporter where they fit this bar;
F90 covers recording and proof. This specifies the new behavior, not a
claim that the current implementation already meets it.

Requirements:

1. **Record-based authority.** Unrecorded resources under explicit scan
   roots are listed with kind/group and available registry, GitHub and
   session-list evidence, never moved (Decision 72). No Git investigation
   of changes, branches, stashes, configuration or locks is required.
   Keep exact-path, registry, containment and concurrent-writer validation
   needed to identify the authorized folder; do not retain Git safety
   machinery under those names.
2. **Two due facts.** For a valid recorded folder, read its item's PR state
   from GitHub and current folder use from the session list. A merged or
   closed PR plus no session working in the folder or its descendants
   means due. An open PR, active session, missing/ambiguous association or
   unavailable GitHub/session-list answer means keep with a reason.
   Recheck these facts immediately before the move. Issue closure alone
   is insufficient. Neither a disposition nor a session-end marker is needed.
   A session using the clone for a next item keeps it through the same rule.
3. **No in-folder Git eligibility checks.** Clean status, remote preservation
   of branches/detached HEAD/stashes, squash equivalence, Git configuration,
   Git locks and internal Git-directory inventories are not due conditions.
   Local-only and uncommitted contents do not block an otherwise due folder.
   Do not replace these with equivalent filesystem probes or process scans;
   session use comes from the session list.
4. **Move intact to Trash and report.** The responsible outside cleanup
   session uses `/usr/bin/trash`; no permanent deletion, force operation or
   destructive Git fallback. Missing, unavailable or failed Trash deletes
   nothing and keeps the folder with a reason, without a success record.
   An uncertain/partial move preserves all surviving copies and reports
   their locations. A resource that cannot move intact (an external-gitdir
   worktree or SHA-only stash, for example) stays with that reason.
   Log original absolute path, last-known commit SHA and its source
   (`unknown` if unavailable, `none` for non-Git scratch), move time and
   recoverable Trash identity/location. A log field must not recreate Git
   eligibility checks. Log every keep reason in the separate comment
   `Pipeline log (cleanup, session <id>)`, naming the PR/state read and
   merge commit when applicable; report afterward.
5. **Standing duty and bounded authority.** The manager runs cleanup after
   merges, whoever merged, and includes closed PRs when cleanup runs;
   no per-folder approval is needed (Decision 71). A managerless project
   uses a session outside the resource. Roles gain no removal authority.
   The cleanup session cannot move the folder it works in. No hook,
   session-start run, merge gate or end marker is added. Main merge still
   denotes pipeline completion; folder eligibility uses requirement 2,
   including a PR merged into a release branch, without an extra main-merge
   wait. F76 remote-ref deletion rules are separate and unchanged.
6. **Autonomous-route boundary.** Cleanup occurs after completion, outside
   the credentialed executor and merge-command path. Panel, configuration
   and merge guard are unchanged. The old autonomous-specific cleanup
   hold is not a third due condition; those systems' own stop/incident
   rules remain their responsibility.
7. **Recoverable for a week.** Move the whole folder, including Git data,
   local-only/ignored files and covered scratch. Distinguish duplicate
   basenames in the log. Cleanup never empties Trash. The maintainer keeps
   moved folders for at least seven days, or uses Finder's 30-day auto-empty;
   no automatic enforcement of future human action is claimed. A restored
   fixture must retain those contents.

**Decision precedence:** 143 supersedes 131's five-condition/Git-safety bar
and rare-odd-Git framing; 131's registry, read-only report, Trash/log and
retention parts stand. It supersedes 134's accepted D134 rule wording
where inconsistent, not the intact-move limitation for external Git data
or SHA-only stashes. It replaces 135's in-folder-Git trust policy with no
in-folder Git for eligibility. Decisions 94, 118 and 122 supply no residual
clone Git-safety gates. D3/D10 of #726 and 75's closed-unmerged disposition
gate are superseded here. Decisions 71, 72, 74, 77's cleanup heading and
no meaning-version bump, and 75's no-end-marker/main-completion meaning
stand. Separate owner/process/lock, reassignment, autonomous-hold and
76 main-merge-wait gates yield to the two due facts. Release merge authority
is unchanged. Architect rewrites the design and D134 rule text; exact
canonical wording remains maintainer-reserved under 77(a).

**Out of scope for F89:** manager code, scheduling, clone provisioning,
lease/cap (#519, #520, epic #513); merge-risk panel or merge-route changes;
remote-ref deletion; unrecorded-resource removal; end markers; resources
neither created nor recorded by the pipeline; Git-view/preservation
machinery. AC3, AC14 and the obsolete Git-inventory oracle AC16 are
withdrawn, not silently carried into redesign. Validation of remaining
inputs still applies; QA reconciles affected scenarios/findings with the
Architect's removal or reuse of the relevant readers.

### F90 — A pipeline records everything it creates, and proves recoverable cleanup on its own run (issue #1065; follows F78, #726)

**Serves:** #1065 AC5, AC7–AC10, AC15. **Status: PROPOSED**
(Product, Discovery, amended 2026-12-21 for Decision 143).
Decisions 74 and 77 stand: launcher-provided scratch inside the recorded
clone; cleanup comment headed `Pipeline log (cleanup, session <id>)`;
no meaning-version bump. Exact redesigned rule wording remains reserved.

Manager-created clones previously stayed unrecorded, and roles' scratch
was missed. One source was `orchestrator_diff.py` leaving `orch-diff-*`
directories on exit (264 in the 9–13 Dec inventory). This iteration keeps
the registry and fixes those creation causes.

Requirements:

1. **Record every resource before first use.** Every clone, worktree,
   scratch directory and stash is registered, the pipeline clone before
   first dispatch, with its creator's facts. The manager reads it without
   the owning session. Concurrent writers must not lose or change one
   another's lines. Missing resources appear as registry defects in the
   unrecorded report. Format, location and writer are the Architect's.
2. **Launcher scratch stays inside the registered clone.** Each role process
   it starts gets a `TMPDIR` inside that clone (Decision 74), covered by
   the clone's record. Eligibility uses F89's GitHub/session-list bar;
   Trash preserves ignored and uncommitted scratch with the folder.
   Absolute-path scratch and roles not started by that launcher
   retain the stage-report duty and unrecorded-resource protection.
3. **Tools dispose of their own temporary directories on every exit.**
   `orchestrator_diff.py` and this item's scenarios leave no temporary
   fixtures after completion, budget stop, usage/argument error or
   exception. Other suite leaks are measured and reported, not fixed here.
   This ordinary tool cleanup is distinct from moving registered pipeline
   resources to Trash.
4. **Before-merge proof is fixture-based and read-only on live resources.**
   QA varies the two due facts independently with passing controls:
   merged/closed/open/missing PR, active/unused/unavailable session list,
   a clone reused for a next item, and stale evidence at the move recheck.
   Include uncommitted/local-only data that still moves, closed-unmerged
   without a disposition, deleted WIP/squash history that cannot block,
   non-Git scratch, unrecorded resources, release-branch merges and the
   autonomous executor boundary. Prove no Git runs inside candidate
   folders for eligibility. Cover intact Trash success, unavailable/failing
   Trash with no deletion, restoration, duplicate names and honest logging.
   QA retires obsolete Git-safety scenarios explicitly; any retained input
   reader still needs validation, including malformed bytes where relevant.
   Report, cleanup and report again leave no `due` fixture unexplained.
   Run the candidate reporter read-only against this run's live registry;
   do not move the checkout executing it.
5. **After-merge proof uses this pipeline's actual clone (AC10).** After
   #1071 merges into `main` and the pinned checkout is fast-forwarded,
   the manager runs from outside `sdg-parallel/a-742b`, reads the merge
   from GitHub, and posts before/after reports on closed issue #1065 in its
   cleanup comment. While the session list shows a session working in
   that clone it stays with that reason. Once the list shows no session
   using it, the GitHub merge and that list must make the real clone due;
   move it intact to Trash with original path, last-known commit, move time
   and recoverable destination. No clean-status, branch/stash preservation,
   Git-view or internal-inventory prerequisite may defer this move.
   Uncommitted work goes too, as accepted in Decision 143. Inspect the
   moved contents; a fixture proves restoration without requiring a live
   restore or creating extra live scratch solely for proof.
   Each other registered resource is moved or truthfully kept, and no
   `due` remains unexplained. A genuine hold defers that resource's
   move; it does not prove that move. This post-merge proof cannot gate
   the merge. A failed proof reopens #1065 or links its defect; it is not
   waived. Autonomous-route execution is fixture-only until an executor
   exists.

**Out of scope for F90:** manager code, provisioning, lease and cap;
resources neither created nor recorded; session-start or hook cleanup.

### F91 — A launched Claude role process loads only the project's settings, not the user's (issue #1069)

**Serves:** #1069 AC1-AC8; maintainer Decisions 84, 85, 86 and 87 (2026-12-13).
**Status: PROPOSED.** The source list is `project` only (Decision 86); the
rejected alternative was `project,local`. The security trade-off in item 3 is
accepted (Decision 85).

A Claude child started by `role-process.sh` (F75, A69) loads every settings
source today, including the maintainer's own `~/.claude/settings.json`. On
2026-12-13 a user-level PreToolUse hook (the Caveman `shrink-hook`) rewrote a
role's `git add PRD.md` into a command that no longer matched the role's
permission profile, so `dontAsk` mode refused it and the role could not
commit (#1065). The run's init event also showed user-level plugins loaded
into the role child. A rewriting or blocking user hook on an adopter's machine
would break role launches in the same way, and user-level allow rules can
silently widen the profile the maintainer approved item by item (#716 D4).

1. **Project sources only.** Every Claude child that `role-process.sh`
   starts (`launch` and `resume`) gets `--setting-sources project` (Decision
   86; `project,local` was rejected, so `.claude/settings.local.json` is
   dropped too). User-level settings stop applying to the role child: permissions (allow, deny,
   default mode), hooks, `env` and enabled plugins.
2. **What still applies.** The role's permission profile
   (`process-profiles.tsv`), the project's `.claude/settings.json` (the
   linked `settings/session-hooks.json`, so `git-guardrails` still runs),
   the `--settings` kill hook that `route-child.sh` adds where no project
   hook is linked (A61 addendum 1), and managed settings. Together they are
   the whole permission surface of a role child. Project `CLAUDE.md` and
   built-in plugins still load too.
3. **Disclosed trade-off.** User-level deny rules and user hooks no longer
   protect role processes (accepted in Decision 85, with no launch warning).
   `docs/model-routing.md` says so where it states the profile, and the
   profile remains "prevents accidents, not a security boundary". The same
   flag also keeps the user's `~/.claude/CLAUDE.md` and `~/.claude/rules`
   (and user skills, agents, commands and user-scope MCP servers) from
   reaching a role child (Planning's probe on 2.1.346), so anything a role
   must follow has to be in its brief or the project's own files. This is
   disclosed in the same place; no mechanism carries it (accepted in Decision
   87: accept and disclose, no follow-up item, no `project,user`).
   A variable that the user settings file or `.claude/settings.local.json`
   names under `env` does not reach a role child either, even when the launching
   session already holds it (for example an API key, a provider switch, a proxy
   or an extra `PATH` entry). To give it to a role, remove its name from `env`
   in those files and set it in the environment that starts `role-process.sh`
   (for example in the shell profile), before the session that launches roles
   starts. Do not add it to an adopted project's `.claude/settings.json`: that
   path is a git-ignored link to `settings/session-hooks.json` of the shared
   checkout, so an edit changes every project that links it.
4. **Version.** The flag needs a Claude Code version that accepts
   `--setting-sources`; verified on 2.1.334 through 2.1.346, the version the
   role processes run on 2026-12-13. A version that rejects the flag ends the
   run as `failed` (the real CLI exits 1 before any session output), and
   never runs the role with user settings.

**Out of scope for F91:** Codex children (`codex-role-launch.sh`), the
routing route and its checks in `route-child.sh` (which still never adds
`--setting-sources` itself), in-session Agent-tool subagents, the
maintainer's interactive sessions, claude.ai connectors and auto memory
(neither comes from settings files; both unverified under the flag), any
mechanism that carries user instructions into the child, and the permission
profile rows themselves.

### F92 — Read-restricted adopted projects read the guardrails files through an in-project mirror, with no grant outside the working directory (epic #925; A98 addenda 1-5)

**Serves:** epic #925 and its build items #936-#940; decision record A98 (route E, decided by the maintainer on 2026-12-07, #920 AC4).
**Status: decided (A98 route E), not built.** Build items #936-#940 are open.
The exact action and output of each mirror state and caller are A98 addenda 4 and 5; this entry names the functionality and does not restate them.

1. **In-project mirror.** In an adopted project whose Claude Code settings set
   `blockReadsOutsideWorkingDirectories`, `adopt.sh` installs an in-project mirror
   `.claude/sdg/` of the shared workflow files that roles read, and links the read
   surface inside the project (#937). Roles read the guardrails files from there, so
   no read grant outside the working directory is needed up front.
2. **Refresh and drift.** The SessionStart hook refreshes an existing mirror and
   reports drift for either link form at `.claude/sdg` (#938).
3. **Contract text.** The role contracts read shared-workflow files through
   `.claude/sdg/`, with a fallback to the checkout (#939).
4. **Writes.** The Claude role launcher refuses writes outside the working directory
   (`blockWritesOutsideWorkingDirectories`, T6-K, #936).
5. **Adopter documentation.** The README read-restriction paragraph, the CHANGELOG
   line and the session reminder describe the mirror to adopters (#940).

**Held lock and links.** When a second call finds the mirror's lock held, or
`.claude/sdg` is itself a link, the call does what A98 addendum 5 states for that state
and caller. This entry requires one stated outcome for each such state and caller; it
does not choose the lock design, which is the Architect's.

**Out of scope for F92:** the permission profile rows (see F91).

### F93 — A release merge keeps `main`'s ancestry: the guard refuses a squash or rebase that would drop it, and `main` reaches a release branch through a dedicated sync item (issue #1052)

**Serves:** #1052 AC1-AC12; maintainer decisions 47 and 48 on #1017 (2026-12-11);
maintainer decisions 104, 105 and 106 on #1052 (2026-12-15).
**Status: PROPOSED, not built.** Items 5 and 6 and the escape-hatch clause of
item 8 are decided by the maintainer (decisions 105, 104 and 106 on #1052). The
exact verdict of every graph shape, argument form and failure is in
#1052's acceptance criteria; this entry names the functionality and does not restate
the tables.

Work item #1014 merged `main` (`025f607`) into its branch and resolved the conflicts
there. PR #1048 was then squash-merged into `release/1017-v0-13-0-close-out`. The
squash kept the files and dropped the history: its only parent was the old release
tip, so `main` was not an ancestor of the release branch, the release PR conflicted
again in three documents, and repair item #1050 had to restore the ancestry with a
merge commit. Nothing in the merge flow looked at the merge method. In epic #800 the
same loss was avoided only because the merger chose a merge commit by hand (#991,
#994).

Terms. *This repository* is spec-driven-guardrails, as the merge guard already
identifies it (A88). A *release merge* is a `gh pr merge` in this repository whose PR
base is a `release/*` branch. *Head*, *base* and *main* are the commits GitHub reports
for the PR head, the PR's base branch and `main` when the guard checks. The head
*carries imported `main` ancestry* when some commit is contained in both the head and
`main` and is not contained in the base.

1. **The rule.** In this repository, the merge guard refuses a release merge by
   squash or rebase when the head carries imported `main` ancestry. The refusal
   names the PR, the base branch, the method and each newest imported commit by its
   full ID, and it points to the sync route of item 9. A merge commit (`--merge`)
   keeps the ancestry, so this rule never refuses it. The rule reads ancestry only:
   content copied by cherry-pick is not detected, and the guard does not check that
   a merge-commit merge is a dedicated sync item.
2. **No false refusals.** A squash or rebase stays allowed when the release branch
   merely trails `main`, when the head only contains merge commits of its own
   release base, and when the base already contains every `main` commit the head
   carries.
3. **Method, deferred execution and expected head.** A release merge must name
   exactly one method. No method, two different methods or `--auto` (the merge
   would run later, on commits the guard has not seen) is refused with a remedy.
   The value of another option never counts as a method flag. When the command
   gives an expected head (`--match-head-commit`), a value that is not the PR's
   current head is refused.
4. **One verdict at every entry point.** The Claude hook, the hook's `--merge-only`
   mode and `merge-preflight.sh` give the same verdict for the same merge, for every
   way of naming the PR and the repository that the guard accepts today.
5. **Ancestry cannot be evaluated: stop (maintainer decision 105).** For a
   release merge by squash or rebase, the guard refuses with a remedy when the
   local repository is shallow, when it lacks the head, base or `main` commit,
   when git cannot walk the history between them, or when the ID of `main` or of
   the base tip cannot be obtained. The remedy for missing history is a
   `git fetch`, which is the caller's step: the guard uses the commit IDs GitHub
   reports, never a local branch name, and it never fetches. A merge commit needs
   no ancestry evaluation and is not refused here. This departs from F8's
   fail-open preconditions, for release merges in this repository only.
6. **The PR's base cannot be established: stop, unless the method is a merge
   commit (maintainer decision 104).** The guard then cannot tell whether a merge
   in this repository is a release merge. A squash, a rebase, a merge that names
   no method or two methods, and an `--auto` merge are refused with a remedy
   (retry when GitHub answers; name the PR by number). A plain `--merge` keeps
   today's behavior: the existing warnings, allowed. The stop therefore also
   holds a `main`-bound squash in this repository for as long as the base cannot
   be established, because the guard cannot tell it apart; the maintainer
   accepted that with the decision. This is the exception to F8's fail-open
   preconditions; adopted projects are not affected.
7. **Current identities, reported.** Every check uses the identities of that
   moment; no verdict is reused. A passing release merge reports the PR, the method
   and the head, base and `main` IDs the guard judged, so that the Pipeline log
   can carry them.
8. **Nothing else changes.** A merge whose base is established and is not a
   `release/*` branch (including a release branch's own merge into `main`), a
   merge in another repository, and a merge whose repository cannot be identified
   get exactly the verdict and output they get today. The existing gates keep
   their own refusals on a release merge. Exception: D23's shared PR-number
   resolver correction applies across gates and repositories: a URL's
   /OWNER/REPO/pull/<digits> path identifies the PR regardless of slash, query or
   fragment tails; non-URL strings merely containing /pull/<digits> no longer
   resolve as URLs. The existing escape hatches lift this rule, the stops of items
   5 and 6 included, as they lift the other merge checks (maintainer decision
   106); item 9 forbids using one to land a refused merge.
9. **The sync route (`release-branch-workflow` skill).** `main` reaches a release
   branch only through a dedicated sync work item, merged with a merge commit and
   never by squash or rebase. An ordinary work-item PR that already took in `main`
   waits: the sync item lands first, the PR is then updated from the release base,
   its evidence and Review are refreshed for the new head, and it merges by squash.
   After a sync merge and before the sync item is closed, the merger verifies that
   the intended `main` commit is an ancestor of the new release tip. Before the
   holistic review and again before the release PR's confirmation request, the
   merger verifies that the release branch contains current `main`. An escape hatch
   is never used to land a merge this rule refused.
10. **The orchestrator.** Immediately before a release merge the orchestrator runs
    the preflight with the method and the reviewed head, merges with the same
    method and expected head, and logs the PR, the method and the three commit IDs.
    It runs the preflight again when the base or `main` moved. It does not work
    around a refusal, routes a conflicted sync to the owning roles (A49, OR19), and
    does not close a sync item whose ancestry postcheck fails.

**Limits, stated and not fixed.** Release branches stay unprotected, so a merge in
the GitHub web UI, a hook-less session that skips the preflight, and the explicit
escape hatches bypass this local guard. The rule applies in this repository only;
adopted projects get the skill's sync route as guidance and no new refusal.

**Out of scope for F93:** branch protection on release branches, a rule for adopted
projects, any change to how a release branch merges into `main`, and repair of a
release branch that already lost ancestry (the sync route covers it).

### F94 — A Developer or QA role child runs its own base merge, under bounded profile rows and three matching contract sentences (issue #1076)

**Serves:** #1076 AC1-AC5 and AC7-AC16; maintainer decisions D179 and D180
(#1076 Pipeline log, "179: 1, 180: 1"); #716 D4 (the maintainer approves each
profile row).
**Status: PROPOSED, not built.**

When the base moves, WORKFLOW.md requires the integration branch to be merged
into the WIP branch before promotion. A Claude role child runs under the
permission profile in `skills/role-contracts/process-profiles.tsv` in `dontAsk`
mode, and Developer and QA hold `git add`, `git commit` and `git push origin *`
but no `git fetch` and no `git merge`. The role could not do its own base merge,
so the orchestrator ran the merge with the conflicts left in the tree each time
(2026-12-14: #1065 / PR #1071 and #1059 / PR #1067), allowed only as a one-off
(Decision 92).

1. **Who.** A Claude **Developer** or **QA** child does the whole base merge
   itself: it fetches `origin`, merges the integration branch (`main`, or the
   epic's `release/<epic-number>-<slug>`) into the WIP branch, resolves
   conflicts in the files it may edit, and commits. No orchestrator step and no
   per-merge maintainer decision is needed. Product, Architect, Reviewer and
   every Codex row stay as they are.
2. **The rows (D179, list A: option (a)).** For Developer and QA each,
   `allow Bash(git fetch origin)`, `allow Bash(git merge origin/main)`,
   `allow Bash(git merge origin/release/*)` and `deny Bash(git merge * *)`,
   Claude runtime only. The profile table gains no other row.
3. **The bounds.** Every other fetch or merge form stays refused: a bare
   `git fetch`, a refspec fetch, `git pull`, `git merge` with a second argument
   or an option, `git merge --abort`, `FETCH_HEAD`, and `origin/wip/*`,
   `origin/feature/*` and `origin/fix/*`. A base merge changes only
   `refs/remotes/origin/*`, adds new tags and moves the checked-out WIP head
   (`refs/heads/wip/<issue>-<slug>`); no other `refs/heads/*` ref changes and
   no existing tag moves. `git fetch origin` may add tags that point into the
   fetched history. This bound assumes the clone's remote configuration is
   unchanged. Nothing new can be pushed, and no row of any other role
   changes.
4. **The pre-approved fallback (list B).** If the live probe on the shipping
   head shows that a second ref or an option after the release branch runs
   despite the deny row (T1), or that a real release branch name is refused
   (T2), list B ships instead: `git fetch origin` and `git merge origin/main`
   for Developer and QA only, the release-branch forms joining the refused set.
   If an exact row admits an extended form, neither list ships and the item
   returns to the Architect.
5. **Contract wording (D180, option (a)).** Three sentences under `skills/` say
   what is now true: `ORCHESTRATOR.md` OR11 reads "Dispatched roles never merge a
   PR."; the Developer and QA "Write/action scope (A4)" each gain "and the
   integration branch merged into the shared WIP branch, as the profile
   permits"; and one sentence in the shared A12 paragraph says that a base merge
   that stops on a conflict stays in progress for the owning role to finish and
   that a role has no `git merge --abort`. No other contract text changes.
6. **Documentation and notice.** `docs/model-routing.md` mirrors the table and
   its "Permission profile" prose names the allowed forms, what stays refused,
   that the profile prevents accidents and is not a security boundary, and why a
   Codex child cannot do a live base merge (no network; its `origin` is the
   invoking clone). One `CHANGELOG.md` bullet tells adopters. The version or
   meaning-version bump is the maintainer's (OR43).

**Out of scope for F94:** Product and Architect fetch or merge, Reviewer,
Codex rows and the Codex launcher, merging the work item's own PR head into
WIP, which integration branch a role merges (the brief names it, OR47),
`git pull`, bare `git fetch`, refspec fetches and any merge option, any change
to WORKFLOW.md, OR46, OR49, `release-branch-workflow`, push rows or the merge
guard, and the version bump.

### F95 — A QA role child computes its own test-provenance hashes with `shasum` (issue #1072, closed by the work item of #1076)

**Serves:** #1072; #1076 AC1, AC2, AC6, AC7 and AC12; maintainer decision D179
(`allow Bash(shasum *)` for QA).
**Status: PROPOSED, not built.**

QA's report carries two hash lines for the QA test-provenance check:
`base_sha256` and `result_sha256` (the QA entry in `role-contracts`). QA's
profile refused `shasum`, so on 2026-12-14 (#1065) QA wrote `unavailable` and
the orchestrator filled both lines itself. Hashes are command output, not
judgment, but a role writes its own report.

1. **Who and what.** A Claude **QA** child runs `shasum` to compute the hashes
   for its own report, through one row: `allow Bash(shasum *)`. No other role
   holds a `shasum` row, and no other hash tool is added.
2. **`result_sha256`.** `shasum -a 256 TEST-SCENARIOS.md` runs and prints the
   digest of the file's bytes, so the QA report no longer needs `unavailable`
   for `result_sha256`.
3. **`base_sha256`, conditional.** `git show <sha>:TEST-SCENARIOS.md | shasum
   -a 256` runs only if Claude Code judges each side of a pipe by its own rule,
   which the live probe settles. If it does, the report no longer needs
   `unavailable` for `base_sha256` either. If the pipe is refused, the approved
   rows ship unchanged and the orchestrator puts one question to the maintainer
   (OR43): keep `base_sha256` an orchestrator step (OR46 (c)) with the PR saying
   `Refs #1072`, or add one more row. Product recommends the first.
4. **Why no wider capability.** `shasum` only reads files or standard input and
   prints digests, and every writing role already holds unscoped `Read`, `Edit`
   and `Write`.

**Out of scope for F95:** hash needs of any other role, other hash tools
(`sha256sum`, `openssl`, `python3`), and QA's comparison script, which uses
`gh api` (every profile denies it) and stays an orchestrator step (OR46 (c)).

### F115 — At each release the contract-text freeze restarts from the released bytes (issue #1028; follows #1022)

**Serves:** #1028; Human decision 10 on #1004 (option A, "L5 A"; card L5).
**Status: decided (Human decision 10 on #1004: option A; D220 and D221, 2026-12-26), built.**
The words of item 5, the step text and the CHANGELOG line are confirmed by the maintainer as D223 (2026-12-26).

The exact-bytes freeze on contract text compares each frozen file with a historical base plus a
chain of approved changes. Every approved edit adds one link, so the chain only grows: 23 links
today over one base, and every edit and every long branch has to reconcile all of them. The
protection stays; the growth stops.

1. **What restarts.** At each release, QA takes the commit that carries the release tag as the new
   base for every freeze that applies approved changes to a historical base, empties the chain
   of the changes made up to that commit, and re-pins the digests of the frozen files from that
   commit's bytes, once. A change merged after the release commit stays a link on the new base. At
   the first reset two such links stay: #1022's and #1169's.
2. **What does not change.** The frozen files, the comparison (exact bytes, count-one pairs), the
   mutation controls and the structural authority assertions. Between releases the freeze works as
   it does now: an edit of a frozen file is accepted only with its own approved link. The reset
   changes no byte of any frozen file, so no behavior run and no new stamp are needed.
3. **What it must prove first.** The old freeze passes unchanged on the release commit, so the
   reset blesses only bytes the old chain already allowed. The new digests come from
   `git show <release commit>:<path>`, never from the working tree.
4. **What is kept.** For each dropped link and each other dropped pair store (the base table's
   pairs, the pairs applied beside the chain, and S593's inline groups): its issue, its decision
   record, its paths and pair count, listed for the Reviewer and kept in the repository. The pair
   files stay readable at the release commit. The pair-only pairs of `hooks/git-guardrails` are
   not dropped: they stay as an invariant, so that no frozen path is loosened.
5. **Where it is written.** One step in `skills/release-branch-workflow/SKILL.md`, in
   spec-driven-guardrails only (adopted projects have no such freeze). The wording is confirmed
   by the maintainer as D223 (2026-12-26). The release notes say it in one line (a `CHANGELOG.md` bullet); no
   `CHANGES.md` row and no version bump, because adopted projects have nothing to do (decided
   2026-12-26).
6. **What a later link adds.** A change merged after a reset adds a pair file, a loader line and
   a chain entry, and nothing else: no scenario, seam fixture or pin on its presence or place.
   Its registration is tested once, as a property, so the next reset retires no per-link case.
   A kept in-process check refuses a case or fixture that names a link's pair file or loader
   variable (the loader itself and the pair files are not scanned), so the rule does not rest on
   a reviewer reading a deletion diff. A registration pin that this refusal does not catch is a
   `design` finding against F115.

**Out of scope for F115:** removing the freeze (card L5 option B) or keeping the growing chain
(option C), any change to a frozen file's text, a gate that refuses a release without a reset,
and the stamp or a paid behavior run.

### F117 — A suite run removes its own temporary files, also after it is stopped (#1160)

**Serves:** #1160 AC5, AC6, AC8 and AC9; maintainer decision D222 (2026-12-26); #1165 AC5; maintainer decision D225 (2026-12-26).
**Status: decided (D222), built.**

A case removes its sandbox when it ends, whether it passed or failed. Inside a suite run, the case's other temporary files are removed right after it, before the next case of that worker starts. A case that uses several sandboxes or labs removes each one when it is done with it, before it builds the next. An explicit opt-in keep, for debugging, is the only exception.

In a suite run without keep and without `TEST_LEAK_REPORT=off`, a case that leaves something in its `TMPDIR`, or a path it made through `mktemp` that still exists when it ends, turns that case and the run red.

A run stopped by `INT`, `TERM`, `HUP` or `KILL` to its process group removes what it made, shortly after its processes have exited. What remains after a reboot, the next full or filtered run of `test/run.sh` with the same temporary base directory names and does not remove. A run with keep set leaves its files, also when it is stopped, and no later run removes them.

A run removes only what it made itself, never on a name pattern, age or location alone. Cleanup does not follow symbolic links, stops no process by name or pattern, and reports a removal that fails without changing a red result to green.

A suite run and a case's sandbox are never made inside a git repository: when `TMPDIR` lies in one, the harness uses a temporary directory outside it, or stops.

**Out of scope for F117:** leftovers from before this behaviour; removing what remains after a reboot, after a kill of the process that does the cleanup for a stopped run, or because a process outside the run's process group keeps writing; the sandbox of a single case run by hand and then ended by `KILL` or a reboot; files that a production script under test creates with a bare `mktemp` on macOS; a background sweeper.

### F118 — macOS case timings are kept and shard drift is reported, never acted on (#885)


**Serves:** #885 AC1-AC10; A150.
**Status: decided, built.**

On request, the test runner writes every case's timing to a file that says which selection it covers and whether it is complete; asking for it changes nothing else about a run. Each macOS shard keeps that file as a run artifact for a limited time.

After a `CI macOS` run, a separate report run shows the balance of the three shards and the slowest cases, offers a candidate weights file, and warns when the largest shard CPU sum is more than 1.25 times the mean. Missing or incomplete data is named and gives no verdict. A repository command makes a weights file from the median of three complete runs.

The report is advice only: it turns no pull request check red, changes no merge verdict, moves no case between shards and writes nothing to the repository. A person rebalances by hand, in a reviewed pull request, by the documented rule.

**Out of scope for F118:** automatic rebalancing, shard assignment at run time, timings of the Linux suite, trend storage or a dashboard. The GitHub limits in #885 AC3 and AC8 apply.

## Non-functional characteristics

### Security

Relevant, limited. The guardrails hook (F7) is itself a security measure.
`check-traceability.sh` parses issue and PR text — input that isn't fully
under this repo's own control — so no `eval`, just as the predicates are
deliberately a `case`. No secrets in this repo.

### Data integrity

Strongly relevant. `WORKFLOW-ADOPTION.md` is the durable record of decisions
and must never be overwritten. F16 touches this directly: filling in
`a2t-emails` must not become a fresh seed with today's date. F6 is explicitly
designed so it does *not* change what "answered" means. `adopt.sh` stays
idempotent — "running it twice yields an identical tree" becomes a test.

### Failure modes

Strongly relevant. Hard requirement: a hook never blocks a session. The new
`PreToolUse` hooks (F7, F8) are the exception — they're *supposed* to block,
but must fail to *allow* if they're broken themselves (and F8 also without
`gh` or network), and the `if/exec/fi` form is decisive for that. One
exception to F8's part of this, decided on #1052 (maintainer decisions 104 and
105) and not built yet: in spec-driven-guardrails itself, F8 refuses instead of
allowing in the two cases of F93 items 5 and 6 (the PR's base cannot be
established, or a release merge's ancestry cannot be evaluated). Adopted
projects keep the rule as written, and the `if/exec/fi` form is not changed.
`check-traceability.sh` warns and proceeds without `gh` or network, following
the existing rule from the deploy guards.

### Observability

Relevant. Silent degradation is the main failure mode: the hook chain ends in
`|| true`, so a broken symlink produces silence. `check` (F1) and the
outdated-adoption notice (F6) are the antidote — what CI and the hook can
see doesn't erode.

### Performance and scale

Barely relevant, but named. `pending-changes.sh` re-reads its source once per
outstanding ID (O(n·m)); negligible at 27 entries. F4 splits the source in
two, so the shared parser must not get slower because of that.

### Deployability

Strongly relevant, and unusual in form. "Rolling out" means: merging to
`main` for symlinked consumers. These consumers follow `main` live, so every
merge is immediately active in four projects, with no opt-in and no rollback
path other than a revert. For these consumers, there's no staging between
merge and use — that raises the bar for F1. Copied files installed by
`adopt.sh` lag behind until explicitly refreshed; F6 makes that
self-reporting.

The Codex guard bundle refreshes only with explicit `--hooks`, using
verified staging and atomic directory exchange (F47). An interrupted
refresh reports recovery pending; only another explicit `--hooks` run
authorizes recovery. Interrupted preparation rebuilds from the source
available at retry time. Refresh and recovery require quiescent hook
execution.

### Privacy

N/A, substantiated. No personal data beyond the git author information
that's already there. Adoption tables contain decisions.

### Compliance and auditability

N/A as a legal requirement; yes as a self-imposed one. The adoption registry
exists precisely to make it demonstrable which project applies which
agreement and why. F4 and F5 must not break that demonstrability: a moved or
archived entry must remain findable from a `WORKFLOW-ADOPTION.md` that points
to it. That's R8, and after F4 it also applies to the fifteen relocated NFRs.

### Backup and recovery

Relevant, low risk. Everything of value lives in git. The vulnerable part is
what's *not* in git: the local, untracked symlinks per machine. Recover by
re-running `adopt.sh` — idempotent, already documented as a safety net.

### Portability

Relevant, with a deliberate new dependency. Until now, this repo was bash +
`gh` + markdown. Skills are a **Claude Code-specific** format; the
frontmatter F11 uses (`context: fork`, `model:`) isn't supported by other
harnesses. Deliberately taken on, recorded here so it's a decision and not an
accident. Within that, a further limit: this frontmatter is recent, and the
two machines may run different Claude Code versions — verify before W13
relies on it. Bash 3.2 is the second portability limit and constrains the
scripting idiom.

**Boundary between the core and agent tooling (W31, #55).** Level **a —
naming only**: this table documents the boundary that already implicitly
exists, without building an adapter layer or contract (see `CHANGELOG.md`,
"Decided in W29 (#53)", decision 2).

**Translation scope, A + B, via a criterion (W29 decision 3, W33/#57).**
What migrates along to the four adopted projects (not translated
themselves) isn't a hand-maintained list but a durable criterion: *every
literal string that a script from this repo matches in a file of another
repo* — layer A (physically shared files, e.g. `CLAUDE.md`) plus layer B
(shared vocabulary a script reads back, e.g. `**Covers:**`). Layer C
(scaffolded output already locally owned by an adopted project) is
explicitly excluded. Full reasoning: `CHANGELOG.md`, "Decided in W29
(#53)", decision 3.

| Agent-independent | Claude Code-specific |
|---|---|
| Templates (`PRD.md`, `TEST-SCENARIOS.md`, `ARCHITECTURE.md`) | `settings/session-hooks.json` |
| Adoption registry (`CHANGES.md`, `WORKFLOW-ADOPTION.md`) | `hooks/` (`PreToolUse`, `SessionStart`, `SessionEnd`) |
| The `nfr/` registry | `skills/` |
| Traceability (`Covers:`, `AC<n>`) | `CLAUDE.md` as the symlink name |
| Git conventions, `check`, the test harness | the `.claude/` directory structure |

Two things that aren't a clean layer and can't become one: the enforcement
itself is agent-specific (a `PreToolUse` hook exists only by grace of Claude
Code; another agent has a different mechanism or none), and the core isn't
freely portable (`check`, the test harness, and the scripts are bash —
platform-dependent, not agent-dependent).

`#55` also specified AC4 (an ongoing `check` test that guards the left
column against `.claude/`, `SKILL.md`, and hook-name references) and AC5 (a
one-time measurement of what still works without `.claude/`). Both are
**deliberately deferred**: they defend against a claim nobody is making yet —
the front page that could make that claim (W35, #59) doesn't exist yet.
Building against a promise that doesn't exist is the same speculation level
b/c already rejected (rule-of-three, see above). Trigger to build them after
all: as soon as W35 makes an agent-neutrality claim to the outside world.

**Front page order (W29 decision 4, W35/#59).** Not "which reader is
primary" but which question gets answered first: functional framing above
the fold (what problem, for whom, what does it cost), then a
self-contained developer section complete on its own for installing, with
no need to have read the rest. Full reasoning: `CHANGELOG.md`, "Decided in
W29 (#53)", decision 4.

### Maintainability

Strongly relevant — largely what this release is about. F3 removes the
parser and predicate duplication, F4 the NFR duplication, F5 the growing
reading burden. New burden added: a `skills/` tree, an `nfr/` registry with a
generator, a test harness, and a third script. Net positive, not free.

### Testability

Strongly relevant, and currently the biggest gap: **zero** tests for fourteen
specified scenarios. Design requirement that follows from that: both scripts
must make their input injectable. `pending-changes.sh` is nearly there;
`adopt.sh` pulls everything from globals and requires `.git`, so fixtures
must be `git init`'d.

### Usability

Relevant. The user is TiesL plus the agent. The concrete failure mode is
already in the PR #6 review: seventeen rows of homework per new project,
generically answered in one stroke. F6 makes that visible and decides it:
substantiate in phases, secured by three gates.

### Cost control

Relevant, in tokens. `WORKFLOW.md` loads in full in every session of every
project. Roughly 45% is conditionally relevant. Skill descriptions cost a
few hundred tokens once per session; the body only on invocation.
Measurement point: lines in `CLAUDE.md` before/after, to be reported in F12's PR.

### Documentation

Relevant. `README.md` is demonstrably outdated (F16) and needs rows for
`skills/`, `hooks/`, `lib/`, `nfr/`, `test/`, `check`, and
`CHANGES-ARCHIEF.md`, plus an explanation of why skills are symlinked but
templates are copied. Every skill carries its own explanation; the core
explicitly points to it, so R7 keeps holding.

---

## Reusable design principles

Distilled from executing epic #11 — the full work-item schedule and the
ordering decisions live in `CHANGELOG.md`; these are the principles future
epics still apply, detached from the execution history in which they arose.

- **Installer before reference.** A symlink or scaffold that points
  somewhere must already exist before anything else points to it — otherwise
  an early `git pull` points at something installed nowhere.
- **Deduplicate before extending.** Don't add a third consumer to
  duplicated logic; remove the duplication first, or you multiply the
  problem instead of solving it.
- **Bundle similar `CHANGES.md` additions.** Work items that each add a new
  adoption question land close together, so adopted projects get one batch
  of questions instead of a drip across multiple sessions.
- **Extra verification round for irreversibility, writing into other
  people's repos, or meaning loss that `grep` can't see.** Such changes
  deserve a separate, manual check on top of `./check` — a false positive or
  a silent substantive error there doesn't hit one session, but immediately
  every adopted project.

---

## Out of scope

- **The end-to-end run-through itself.** Still needed, still has no issue,
  epic, or owner — it only exists as a sentence in two other issues.
  Recommendation: turn it into a real issue, with `a2t-emails` PR #10 as the
  most likely vehicle (the only one that already has issues #3–#8 open).
- **Retroactive traceability** over 27 issueless PRs.
- **Moving the twelve non-NFR entries into `nfr/`** — no second consumer, so
  no duplication problem.
- **Adopting `mattpocock/skills`' grilling/to-spec template.** The grilling
  *technique* as a method for filling in NFR sections remains a separate
  exploration. *(Revised: the `grilling` technique itself was adopted as a
  real skill, issue #291 — but for general requirement elicitation, not
  this specific NFR-section-filling template use case, which stays
  unexplored.)*
- **A pinnable version for consumers.** *(Revised: picked up after all in
  W37 (#79), see `CHANGELOG.md`, "Decided in W29 (#53)", decision 5 — this
  exclusion held for epic #11, no longer for epic #52.)*
- **Native Windows support.** Not supported yet (maintainer decision, 2026-10-13, #478).
  To support it later, in order: (1) symlinks: `adopt.sh` uses `ln -s` in 5 places, and Git
  Bash's `ln -s` copies instead of linking unless native symlinks are enabled
  (`MSYS=winsymlinks:nativestrict` plus Developer Mode or admin), so adopted files would stop
  receiving updates unnoticed; (2) line endings: `core.autocrlf` CRLF checkouts break bash
  scripts, so a `.gitattributes` must force LF for every bash script, including the
  extensionless ones (`check`, `hooks/*`), not only `*.sh`; (3) a `windows-latest` CI job,
  as the macOS job was added in #422 (F43). Remaining risks: (a) `C:\...` vs `/c/...` paths
  and a case-insensitive file system; (b) Git Bash ships GNU (MSYS) tools, so the risk is the
  file system and Git config more than the tools. WSL is the cheapest option and the existing
  Linux CI job already covers it, so supporting Windows via WSL mainly means documenting
  "Windows means WSL" (done in `README.md`).

---

## Known limitations

- Skills provide no enforcement; a hook can only point to one.
- The guardrails hook is machine-local: a new machine without an `adopt.sh`
  run doesn't have it. The same applies to the git hooks from F17 — those
  don't travel with a clone.
- Server-side branch protection requires a paid plan on a private repo; this
  public repo has it on `main` (see README.md). W27 remains after-the-fact
  detection, not prevention; the command has already run by then.
- Models share training data, so `pre-merge-review` too raises the floor
  without ruling out blind spots — that caveat is already in the
  `pre-merge-review` skill.
- Bash 3.2 constrains the scripting idiom.
- F13's link-integrity check verifies *that* a `Covers:` reference resolves,
  not whether the target makes sense. A reference to an open point that
  appears as a heading in the PRD — tennis-admin's `OP5` — succeeds.
  Deliberately accepted in W17 (#29): every alternative breaks the check in
  two of the four projects or requires per-project configuration that goes
  stale.
- The same check assumes an ID token appears as a heading in at most one of
  the two scanned files. If the same token is a heading in both `PRD.md` and
  `TEST-SCENARIOS.md`, it's no longer possible to tell which direction a
  `Covers:` reference points. None of the four projects has that overlap now;
  the design doesn't guard against it.

---

## Technical debt

| What | Why acceptable for now | Trigger to address |
|---|---|---|
| #646 merge-risk oracle size (test/fixtures/merge-risk-646.py, about 7,910 lines) and A58/A60 addendum sprawl (about 7,300 lines) | Retain the tested single oracle and historical decision trail for this release; splitting or deleting either now would disturb the inert #646 evidence and require a fresh scenario/ownership audit | When #646 is activated or a new merge-risk requirement changes the oracle, split it by scenario family and move superseded addenda to a tracked, cross-linked archive with preserved provenance |
| The record readers cannot track edits to the PR description: #427/#428/#429 require timestamp ordering (F27/F34/F35, A37), but the description is dated at PR creation | GitHub supplies no description-edit history in these inputs; edits must not be treated as new evidence via `updated_at` | When a reliable description-edit history is available, or a real work item requires edits to change the latest candidate |
| Record-v2 performance on bulk input is bounded by measured scenarios, not a general speed guarantee (F34, #429 AC5). The historical #397 BWK awk tokenizer timings describe the old parser removed by #429 and do not measure `rec_scan_bundle` | #429 requires one cached scan per bundle and a reported run with 60 bodies and a 100 KB line; the 2 s macOS budget is soft, reported rather than failed. No claim is made about larger inputs or unmeasured v2 throughput | A real comment makes a record-reading caller noticeably slow, or a caller starts reading untrusted bulk text; assess the current v2 reader rather than applying old-tokenizer timings |
| `templates/PRD.md` becomes a build artifact | Price for removing the NFR duplication; `check` guards it | If the generator costs more than it saves |
| Link 2 (scenario → issue) stays without a hard block | The `pre-merge-review` gate covers it; only link 3 also runs in CI | If scenarios structurally end up without an issue |
| Skills bind this repo to Claude Code | Deliberately bounded, level a — see "Boundary between the core and agent tooling (W31, #55)" under *Portability*; AC4/AC5 from #55 are deliberately deferred until W35 makes a neutrality claim | On switching to a different agent, or once W35 (#59) makes a claim that then needs AC4/AC5 |
| `templates/ci.yml` is npm-only despite "platform-neutral" | Pre-existing; all adopters are npm or have no CI | First adopter on a different stack |
| Four projects have ~24 of 27 changes unanswered | Tables predate PR #6 | W7 makes it visible; F6's three gates bring it in gradually |
| Projects that scaffolded with the old `templates/ci.yml` keep their weaker CI | The `ci-on-pr-and-main` entry asks the question but doesn't answer it; until then the weaker workflow stays | Once a project answers the question — the session-start notice keeps it visible |
| `pre-merge-review`'s `scope.sh` falls back to `nfr/*.md`'s (still-Dutch) heading names for this repo's own NFR rows, now mismatched against this file's translated section headings (no `<!-- nfr: id -->` anchors exist in this hand-authored `PRD.md`, so the fallback was always active) | `scope.sh` degrades to a stderr warning rather than blocking (S27); the printed names are cosmetically stale, not incorrect data | Once `nfr/*.md` is translated via its own frozen-baseline refresh procedure (`LEESMIJ.md`) — separate from this translation effort since editing `nfr/*.md` directly breaks S66's freeze invariant |
| `pending-changes.sh` (W42/#114) embeds ~75 lines of network-mutating, `gh`-calling logic (the old-format migration notice and tracking-issue creation) inside a script whose module comment otherwise promises "no network, no mutation" | The exception is honestly documented and pinned to an explicit `-R <host>/<owner>/<repo>` derived from the project's own remote — found and reviewed by Opus (two review rounds) during pre-merge-review of PR #127 | If this logic grows further, or if another mutating exception is added — pulling it into its own script the `SessionStart` hook calls alongside `pending-changes.sh` would keep the no-mutation contract intact, make the mutating path independently testable, and self-delete once every project has migrated |
| Most `test/lib.sh` helpers that call `pending-changes.sh` (`pending_ids()` and its callers — s71, s72, r3, r4, r6, r8, r9, s8, s36, and others) run it on the plain, un-isolated `PATH`, relying entirely on sandboxed projects never having a `github.com` origin remote to keep `gh` unreachable. Found during PR #127's pre-merge-review (round 2, N3) | Correct today because the source-level fix (no origin → no `gh` call at all) carries the load; not defense in depth | If a future fixture or helper ever gives a sandboxed project a real `github.com`-shaped remote, add a refusing fake `gh` on `PATH` by default in `check`/`test/lib.sh`'s `sandbox_create()`, so no test can reach a real `gh` regardless of what any individual test sets up |
| Other `gh` call sites in this repo (`skills/pre-merge-review/scenario-gate.sh`'s `gh issue list`, `hooks/git-guardrails`'s `gh pr view`/`gh pr checks`) rely on `gh`'s own cwd/`GH_REPO`/`GH_HOST`-based repo detection, unlike `pending-changes.sh`'s W42 fix — found during PR #127's pre-merge-review (round 2, N4) | All are read-only (no wrong-repo *write* risk, only wrong-repo *evidence* — e.g. link 2 reading another repo's `**Covers:**` fields); pre-existing, not introduced by W42 | If any of these gains a mutating capability, or if wrong-repo evidence-reading becomes a real incident, pin `-R <host>/<owner>/<repo>` there too, the same way |
| `test/run.sh`'s per-test `mktemp -d` (its own sentinel, and every test's own `sandbox_create`) is unchecked — a failure there is silently treated as an empty/missing directory rather than a loud error. Pre-existing pattern, but issue #216/PR #217 multiplied the number of concurrent `mktemp -d` calls (one sentinel per worker instead of one per whole run), raising the exposure — found during PR #217's pre-merge-review | `mktemp -d` failing on a CI runner or a developer machine is rare enough, and the blast radius (one test's sentinel silently empty) is small; not worth blocking a test-infra PR over | If a test ever starts failing in a way that traces back to a missing/wrong sentinel directory rather than the test's own logic |
| `test/run.sh`'s `TEST_JOBS`/core-count validation (non-numeric, zero, negative, `xargs -P 0` meaning unlimited) has no regression test of its own — verified manually during PR #217's development, not covered by an automated case | The logic is small and was exercised by hand across several values before merge; this is test-infrastructure testing itself, where the value of a dedicated meta-test is lower than for the checks it runs — found during PR #217's pre-merge-review | If this validation logic changes again, or if a regression in it ever actually reaches CI unnoticed |
| The gitleaks CI backstop (#264, both `.github/workflows/ci.yml` and `templates/ci.yml`) re-downloads the pinned gitleaks release tarball on every run instead of caching it — found during PR #270's pre-merge-review | Cost is low today (one small binary download per run); `spec-cost-management` is in scope but this doesn't move the needle at this repo's CI volume | If CI minutes/cost from this step ever becomes noticeable — switch to `actions/cache` keyed on the pinned version |
| `hooks/pre-push`'s gitleaks scan (#264) has no regression test for a multi-ref push where one ref leaks and another ref's scan errors — the fix that keeps `leak_output`/`error_output` disjoint (PR #270 round 2) was verified by hand-tracing, not by an automated case — found during PR #270's pre-merge-review (round 3) | A multi-ref push is a narrow edge case in practice (most pushes touch one ref); the fix itself is small and was traced against the exact scenario before merge | If a real multi-ref push ever exposes a regression here, or once `test/cases/s145_gitleaks_prepush.sh` is next touched for another reason |
| `epic-auto-close.sh`'s `gh issue list --state all --json number,state,body --limit 5000` still silently truncates past that many issues — an epic could auto-close while an old open sibling outside the fetched window stays unseen. Raised from 1000 in PR #220's review, but not eliminated — found during PR #220's pre-merge-review (round 2) | Not worth paginating for a repo at ~220 issues; 5000 is a wide margin, and the failure mode (an epic closes slightly early) is low-severity and human-correctable, the same way #211 itself was | If this repo's issue count approaches the limit, or any project adopting this mechanism (once it's scaffolded, see F20) starts near it — switch to `gh api --paginate` instead of a single bounded `--limit` |
| F21's `check_stray_closes_guard` trusts the PR's own `closingIssuesReferences` as ground truth for what it *intends* to close — but that field is itself populated by scanning the PR's title/body text for closing keywords, with no understanding of quoting or context. PR #224 (the PR that built F21) demonstrated this directly: its own description quoted the historical incident text `"Closes #218"`, and GitHub added #218 to `closingIssuesReferences` for real, on a PR that had nothing to do with #218 — found live during that PR's own pre-merge-review, before merge, by re-querying its `closingIssuesReferences` after the fix and seeing it (briefly, until cache caught up) still there. Fixed for that specific PR by rewording its description; F21's check has no general defense against the same mistake in a future PR/issue body | This is the same class of bug F21 exists to catch, one layer up (PR body/title instead of commit message) — genuinely hard to guard against mechanically, since a legitimate reference to another issue in prose is indistinguishable from a real closing intent by keyword-matching alone. Rare in practice: it requires prose that both names a closing keyword and an issue number adjacently, which most PR descriptions don't do outside of exactly this repo's own meta-discussions about the mechanism itself | If this recurs on a future PR — especially one *not* about this mechanism, where it would be far less likely to be caught by the author's own awareness of the pattern |
| `check_ci_guard`, `check_stray_closes_guard`, and now `check_merge_guard`'s marker check (`hooks/git-guardrails`) each duplicate the same stdout/stderr-separation boilerplate (a `mktemp` error file, falling back to `2>/dev/null` if `mktemp` itself fails) rather than sharing one helper. Now three call sites — found during PR #224's pre-merge-review (round 3) at two, found again during PR #227's (round 1) at three. An extraction was attempted during PR #227 and reverted the same session after it (indirectly) caused a real incident (issue #228) | Extracting a shared helper is still worth doing, but not attempted again casually — the revert wasn't about the extraction's design, it was about the incident it took down with it | Next time this pattern needs touching — running `check-no-quote-break.sh` (issue #228, which guards the apostrophe-in-single-quoted-block risk) after editing near either python block |
| Shared Markdown quoting remains a bounded heuristic (F34, #308, #423, #429), not a full CommonMark parser. Record v2 recognizes indented code as quoted and inline live records as near-misses; those former collector gaps are resolved. Remaining unmodelled contexts include HTML `<pre>`/`<code>`, nested HTML comments, backticks in link titles, blockquote lazy continuations, and list-continuation fences (#445). The last needs the enclosing item's content column across lines | #429 shares the reader and quoting cache rather than expanding Markdown parsing; the historical #308 D2 decision to bound quoting remains, but its inline-evidence rule is superseded | If a remaining shape produces false evidence in a real PR/issue, or #445 supplies the required list-context handling |
| `lib/markdown.sh` `live_text()` (F34, issue #423, A32d) reads an ordered list item numbered 2 or higher directly after top-level paragraph text (`text`, then `2. ```` with no blank line) as a list-fence opener, where GitHub treats it as paragraph text and the indent-3 run after it opens a top-level fence. A marker inside that fence reads as **live** where GitHub renders it quoted: the **bad direction**, not a fail-safe one (`ordered-item-after-paragraph`, shape s1, follow-up #446; also #445). A rule fixing only this shape was tried (A32c) and reverted (A32d) because it read quoted markers as live on wrapped items, lazy lines and after a blockquote | Out of the threat model: the shape needs paragraph text, then an ordered item 2+ with a fence run on its own line, with no blank between, then a marker in the next fence; no pipeline template produces it, and the gate guards against accidental quoting, not forgery. A correct fix needs list-context tracking or a union-of-readings mechanism, not one more single-shape rule | When #446 is picked up (quote under every plausible reading; its acceptance test is s1), or if this shape is seen in a real PR/issue |

---

## Verification

1. **Baseline first.** W3 is green on unmodified `main` before W4 starts.
   Every deviation after that is explicitly explained in the PR — a silent
   change in the question set is never acceptable, not even as "cleanup" (R9).
2. **Red before green per work item.** The covering scenario is added first
   and seen red; the PR shows both states.
3. **R1–R9, T1–T5, and S1–S63** run in `check`, against fixtures, never
   against the real projects.
4. **R7 mechanically and by hand.** The test greps `WORKFLOW.md` for five
   terms and checks that every named skill has a `SKILL.md`. That doesn't
   see meaning loss — so additionally, open a session in `tennis-admin`
   after re-adoption and actually follow every routing-table row.
5. **Prove skill discovery** in a real adopted project before W9–W15.
6. **Running `adopt.sh` twice** produces an identical tree and an identical
   `.gitignore`.
7. **Token measurement**: lines in `CLAUDE.md` before/after, in W9's PR.
8. **`bash -n`** on every changed script — existing convention from all six PRs.
9. **This release applies its own rule**: every PR gets the quality review
   before the merge, with findings in the PR. Zero of the 27 PRs so far did that.

---

## Open questions

1. **Does the end-to-end run-through become a real issue?** The original
   idea was to plan it before W17, so practical proof would replace W17's
   human review. That order is now moot: W17 (#29) is done and the five
   field-format decisions are locked in. The run-through remains valuable,
   but now as a check on whether those decisions hold up in practice — not
   as a replacement for a review that's already happened.
2. **`quality-review-before-merge` has been answered by no project** and no
   PR ever had a review. Should W13 put that entry in front of all four
   projects right away?
3. ~~Generate or assemble?~~ Answered: generate — see `generate-prd-block`
   and F4.

---

## Project files

| File | Purpose |
|---|---|
| `WORKFLOW.md` | The workflow core; symlinked as `CLAUDE.md` in every adopted project |
| `USER-CLAUDE.md` | User-wide trigger instruction; symlinked as `~/.claude/CLAUDE.md` |
| `CHANGES.md` | Adoptable changes (after F4: the twelve non-NFR entries) |
| `CHANGES-ARCHIEF.md` | Retired entries, with ID and reason (F5, new) |
| `nfr/*.md` | Registry of the fifteen NFRs — one source for question, meaning, and fill-in guidance (F4, new) |
| `lib/changes.sh` | Shared parser and predicate logic (F3, new) |
| `adopt.sh` | Installs symlinks, copies, skills, and the adoption table |
| `pending-changes.sh` | Reports outstanding changes and substantiations at session start |
| `check` | Its own test command: syntax, JSON validation, shellcheck, test suite (F1, new) |
| `test/` | Test harness and `fixtures/baseline/` (F1, F2, new) |
| `hooks/` | Guard scripts for the `PreToolUse` hooks (F7, F8, new) |
| `skills/*/SKILL.md` | The skills — count changes as adopted; see `WORKFLOW.md`'s routing table for the current list (F10, new) |
| `settings/session-hooks.json` | Hook configuration; symlinked as `.claude/settings.json` |
| `templates/` | Templates for adopted projects (PRD, test scenarios, architecture, CI, issues) |
| `PRD.md` | This document |
| `TEST-SCENARIOS.md` | The scenarios that cover this document |
| `CHANGELOG.md` | Release history with required actions per release (F15, new) |
