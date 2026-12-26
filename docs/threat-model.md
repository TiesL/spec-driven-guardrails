# Threat model

What this project protects against, which check exists for each threat, where
that check runs and what it does not cover (#748). It is about this repository
and, where said, about projects that adopt it. Nothing here is a guarantee.

The checks named as in place were read from the repository at commit
`0ada4de`, plus the check that #748 adds and the Reviewer security checklist
that #1169 adds. The GitHub settings and the maintainer's own settings were
recorded on 2026-12-26 and were not re-read for this document.

"Where it runs" means: pre-push, GitHub on push, CI, per Review, per release,
or nowhere.

Vulnerable packages in an adopter's application are left to that project's own
`./check`: this repository ships no packages.

## Threats

### T1: A password, key or token leaves the machine in a push

- **Who is hurt:** this repository and adopters.
- **Check:** Gitleaks scans what is pushed (`hooks/pre-push`, which blocks on a
  finding) and, in CI, the full history (`.github/workflows/secret-scan.yml`).
  GitHub secret scanning and push protection are switched on for this
  repository.
- **Where it runs:** pre-push; GitHub on push; CI.
- **Not covered:** the pre-push scan can be skipped, and when Gitleaks is
  missing or fails to run it lets the push through with a warning, unless
  `CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED` is set. CI scans after the push, so the
  secret is then already on GitHub. An adopter has the CI step only if the CI
  template was scaffolded. GitHub's secret scanning and push protection are not
  set for adopters.

### T2: Personal or local details become public

A home path, a working directory or an e-mail address, through files, commit
data or comments that agents post.

- **Who is hurt:** the person at the machine; anyone whose address is in the
  data.
- **Check:** written rules; evaluation runs strip these details (evaluation
  runs only); the report on home paths and e-mail addresses, described below.
  For e-mail addresses only, the settings under Decision 219 below.
- **Where it runs:** the report runs in CI, on pull requests and on pushes to
  `main`, in this repository only. No check runs on commit data or comments.
- **Not covered:** the report blocks nothing and runs after the push. It does
  not read comments, commit data or history. Adopters do not have it.

### T3: Text an agent reads talks it into doing harm

An issue, a comment, a diff, or a third-party or project skill.

- **Who is hurt:** the user's machine and accounts; this repository.
- **Check:** role permission profiles (accident prevention, not a security
  boundary), a fresh Reviewer each round, and a human approval before a merge
  into `main`. The Reviewer security checklist (#1169), on Claude and on Codex,
  in each Review round. A Claude Reviewer may also call the `security-review`
  skill (#1129); that is optional and Claude only.
- **Where it runs:** per Review, and in each agent role session.
- **Not covered:** no automated check looks in incoming text for injected
  instructions. The checklist is a judgment by a model that reads the same text
  and can itself be misled, and nothing enforces that it was done. It reads the
  change under review, not issues or comments that other roles read, nor
  third-party skills that no pull request adds. Planned, not in place: the
  SkillSpector trial on the skills we ship (#1171), planned to narrow part of
  this.

### T4: A harmful or careless change to a hook, skill, setting or script runs on every adopter's machine

A change to a hook, a skill, a setting or a script that ships from here: others
run it, through links into a checkout of this repository or through a copied
file.

- **Who is hurt:** adopters and the maintainer's machine.
- **Check:** pull requests, branch protection on `main`, Review with its
  security triggers, the Reviewer security checklist (#1169), on Claude and on
  Codex, in each Review round, and merge approval. An adopter can pin a release.
- **Where it runs:** per Review; GitHub, on a push to `main`; per release, for
  an adopter who pins one.
- **Not covered:** no scanner analyses the change, and Review, the checklist
  included, is a judgment by a model that reads the same text and can itself be
  misled. Nothing enforces that the checklist was done. An adopter who follows
  `main` gets a change as soon as they update their checkout. Planned, not in
  place: #1171.

### T5: Text from outside is run as a command by one of our scripts

A branch name, a file name, issue text or a command line.

- **Who is hurt:** the user's machine and adopters.
- **Check:** a written rule against `eval` on untrusted input, the test suite,
  and ShellCheck, whose findings are warnings only.
- **Where it runs:** CI, through `./check`; per Review.
- **Not covered:** a ShellCheck finding never fails a run, there is no check
  made for command injection, and the tests cover only the cases they name.

### T6: A GitHub workflow gives away more than it must

A broad token, a moving action version, or event text in a script.

- **Who is hurt:** this repository, and adopters who copy the CI template.
- **Check:** explicit narrow permissions, a Gitleaks download pinned by
  checksum, and no `pull_request_target` trigger.
- **Where it runs:** per Review; no automated check reads the workflows for
  this.
- **Not covered:** actions are pinned by tag only. Planned, not in place: the
  report-only zizmor trial (#1170).

### T7: Code run during tests or agent work reaches the maintainer's own keys and files

- **Who is hurt:** the maintainer.
- **Check:** role permission profiles; Codex roles run in a sandbox without
  network access.
- **Where it runs:** on the maintainer's machine, in agent role sessions,
  including per Review. It runs nowhere else.
- **Not covered:** the Claude profile is not a security boundary, and the tests
  run with the user's own rights. Planned, not in place: #887, which is planned
  to isolate one kind of run.

## Protections set outside the repository (Decision 219)

- GitHub secret scanning and push protection are switched on for this
  repository only, not for adopters. A made-up or unrecognised key form is not
  a test of what they catch.
- The maintainer's anonymous GitHub address is the default for new commits on
  the maintainer's Mac only. Existing commits and tags stay as they are.
- The maintainer switches on the e-mail privacy options in their own account;
  that they are on is not confirmed. The account's e-mail block looks only at
  the author address of the most recent commit in a push, and GitHub's page
  says nothing about tags.
- Neither e-mail protection covers home paths, file content or comments.

## The report on home paths and e-mail addresses

`.github/personal-data/report.py` reports a macOS or Linux home path, its
dash-encoded form as temporary directory names use it, and an e-mail address.
It prints file, line and kind, never the matched text. It is report-only: a
finding does not change the result of the CI job. A run ends in a `done` line
with counts, or says `did not run` and shows no count. It installs nothing,
needs no account and sends nothing anywhere.

What it lets through is listed, with a reason per row, in
`.github/personal-data/allow.tsv`.

Its limits:

- It reads the added lines of a change in CI only, so it reports after the
  push.
- It does not read comments, commit data, history or binary files (it counts
  the binary files).
- It does not see a line that is added and removed again in the same change.
- It does not know Windows paths, or a path or address that is escaped or
  split.
- It helps against accidents, not against someone who hides data.
- A pull request can change the script or the list itself; Review has to catch
  that.

## When the report may block

After the report has reported on at least 20 merged pull requests, with at most
1 false alarm among them, and with the planted samples still caught, the
maintainer may decide to make it block. The planted samples are a macOS home
path, a Linux home path, the dash-encoded form and an e-mail address outside
the allowed forms, all made up by the tests. A run on `main` repeats the lines
of a pull request and is not counted again. The decision is recorded and built
as its own work item. Nothing turns blocking on by itself.

## Dependency risk: Gitleaks

Gitleaks is feature complete and gets security patches only; its author has
moved to a successor, Betterleaks (the Gitleaks README, checked 2026-12-26).
Betterleaks was not examined. This is a risk to watch, not an urgent one.

## Known and accepted: home paths already in tracked files

Two places in tracked files held a home path at commit `0ada4de`. They are
known and accepted, and the text is not repeated here:

- `ARCHITECTURE.md`, line 12512;
- `docs/completion-live-evidence.json`, from line 29.

Why they stay: `docs/completion-live-evidence.json` is recorded evidence, which
should not be edited afterwards, and both places show only a user name in a
path that the public history keeps anyway. This is a recorded default, which
holds unless the maintainer says otherwise.

The report reads added lines only, so it stays silent about these two places
until such a line itself is added or changed.
