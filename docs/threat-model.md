# Threat model

What this project protects against, which check exists for each threat, where
that check runs and what it does not cover (#748). It is about this repository
and, where said, about projects that adopt it. Nothing here is a guarantee.

The checks named as in place were read from the repository at commit
`0ada4de`, plus the check that #748 adds, the Reviewer security checklist that
<<<<<<< HEAD
#1169 adds and the two report-only trials that #1170 and #1171 add. The GitHub
settings and the maintainer's own settings were recorded on 2026-12-26 and were
not re-read for this document.
=======
#1169 adds and the report-only trial that #1170 adds. The test cases that T6
names were read at commit `8827944`, except S1368, which was read at commit
`43d8021`. The GitHub settings and the maintainer's own settings were recorded
on 2026-12-26 and were not re-read for this document.
>>>>>>> origin/main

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
<<<<<<< HEAD
  in each Review round. A Claude Reviewer may also call the `security-review`
  skill (#1129); that is optional and Claude only. Besides these, the
  SkillSpector trial (#1171), described below, scans the skills we ship and
  reports what it finds. It is report-only and does not close this threat, which
  stays open.
- **Where it runs:** per Review, and in each agent role session; the trial runs
  in CI, on pull requests only, so after the push.
- **Not covered:** apart from the trial, no automated check looks in incoming
  text for injected instructions, and the trial reads the files under `skills/`
  only: not issues, comments, diffs or skills installed elsewhere. It blocks
  nothing, and packages are not checked against a real vulnerability database.
  The checklist is a judgment by a model that reads the same text and can itself
  be misled, and nothing enforces that it was done. It reads the change under
  review, not issues or comments that other roles read, nor third-party skills
  that no pull request adds.
=======
  in each Review round. The Reviewer contract also calls for the
  `security-review` skill (#1129) on a change that touches one of its security
  trigger categories; that skill is Claude only.
- **Where it runs:** per Review, and in each agent role session.
- **Not covered:** no automated check looks in incoming text for injected
  instructions. The checklist is a judgment by a model that reads the same text
  and can itself be misled, and nothing enforces that it was done. It reads the
  change under review, not issues or comments that other roles read, nor
  third-party skills that no pull request adds. Planned, not in place: the
  SkillSpector trial on the skills we ship (#1171), planned to narrow part of
  this.
>>>>>>> origin/main

### T4: A harmful or careless change to a hook, skill, setting or script runs on every adopter's machine

A change to a hook, a skill, a setting or a script that ships from here: others
run it, through links into a checkout of this repository or through a copied
file.

- **Who is hurt:** adopters and the maintainer's machine.
- **Check:** pull requests, branch protection on `main`, Review with its
  security triggers, the Reviewer security checklist (#1169), on Claude and on
  Codex, in each Review round, and merge approval. An adopter can pin a release.
  Besides these, the SkillSpector trial (#1171), described below, scans the
  skills we ship. It is report-only and does not close this threat, which stays
  open.
- **Where it runs:** per Review; GitHub, on a push to `main`; per release, for
  an adopter who pins one; the trial in CI, on pull requests only, so after the
  push.
- **Not covered:** apart from the trial, no scanner analyses the change. The
  trial reads the files under `skills/` only, not `hooks/`, `settings/`,
  `adopt.sh`, `prep/` or anything at an adopter. It blocks nothing, packages are
  not checked against a real vulnerability database, and a pull request can
  change the trial itself. Review, the checklist included, is a judgment by a
  model that reads the same text and can itself be misled. Nothing enforces that
  the checklist was done. An adopter who follows `main` gets a change as soon as
  they update their checkout.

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
  checksum, and no `pull_request_target` trigger. One workflow,
  `macos-shard-report.yml` (#885), starts after another one (`workflow_run`), a
  run that a fork can cause; it takes files from that run as data and checks out
  the default branch. Cases in the test suite check parts of the workflow files:
  that the permissions in `epic-auto-close.yml` are exactly its three (S603);
  the whole of `macos.yml`, header comments aside (S219); in `zizmor.yml`, the
  trigger, `contents: read` as the only permission, and no secret or expression
  (S1359); in `macos-shard-report.yml`, that the one trigger is `workflow_run`
  of `CI macOS`, that the permissions are exactly `contents: read` and
  `actions: read`, that no repository secret is used and that no `run:` text
  holds an expression (S1368); that `ci.yml` holds `pull-requests: read` and
  `issues: read` (S80) and that the script of its report step holds no
  expression (S1348); and that the Gitleaks step in `secret-scan.yml` is there
  and unconditional (S146). Besides these, the zizmor trial (#1170), described
  below, reads this repository's workflow files and reports what it finds. It is
  report-only and does not close this threat, which stays open.
- **Where it runs:** per Review; the test cases run through `./check`, which CI
  runs; the trial runs in CI, on pull requests only, so after the push.
- **Not covered:** no test case limits the permissions of `ci.yml` or
  `secret-scan.yml`, none requires an action pinned by commit, and none looks
  for event text in the scripts of every workflow. Actions are pinned by tag
  only. In the trial's
  [first CI run](https://github.com/TiesL/spec-driven-guardrails/actions/runs/51958621938),
  on commit `39630b2`, it reported each of the five `actions/checkout@v4` lines
  in `.github/workflows/` as `unpinned-uses`, severity High. The trial blocks
  nothing. It reads the files in `.github/workflows/` only, not
  `templates/ci.yml`, and adopters do not have it. It runs offline, so it makes
  no check that needs the network. It does not look inside the actions a
  workflow uses. It scans each file on its own, so a check that would read
  neighbouring files sees none. A pull request can change the trial itself;
  Review has to catch that.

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
- It does not report a macOS or Linux home path directly after a letter, a
  digit or one of `_` `.` `-` `}` `)` `>`, so not one after a closing tag or a
  compiler flag either, nor one written without its first slash.
- It does not report the dash-encoded form directly after a letter, a digit or
  one of `_` `.` `-`.
- It reads a user name only as far as letters, digits, `_`, `.` and `-` go, so a
  longer name that goes on with any other character after an allowed one can be
  let through. In the dash-encoded form a hyphen ends the name too, because
  there a dash stands both for a slash and for a dash in a name: a user name
  that starts with an allowed name followed by a hyphen is not reported.
- It does not report an e-mail address whose part before `@` ends in an accented
  letter, or another letter outside ASCII.
- It helps against accidents, not against someone who hides data.
- A pull request can change the script or the list itself; Review has to catch
  that.

## The zizmor trial

`.github/workflows/zizmor.yml` runs `.github/zizmor/trial.py` on GitHub's runner,
in a job that may only read the repository. The checkout step is given the job's
read-only token and does not leave it on disk; the scan step is passed no token.
The script fetches the one release pinned in `.github/zizmor/pin.tsv`, checks its
hash before opening the archive, and runs it offline. Nothing is installed on the
maintainer's machine. The hash comes from the same project as the program, so it
protects against a later change, not against a release that was already bad.

Each run first scans a planted sample, `.github/zizmor/sample.yml`, which must be
reported on its line, and two texts the tool must refuse. A run ends in a `done`
line with counts, or says `did not run` and shows no count. A run that did not
run has checked nothing, and the pull request is not blocked either way.

The issue "zizmor trial: count and decision" keeps the count. A merged pull
request counts when its last run ended in `done`. After 20 of them the
maintainer gets the findings, split into real and false alarms, and the run
time, and decides: keep, remove, or make it blocking later as its own work item.
Nothing turns blocking on by itself. Removing the trial means removing
`.github/zizmor/`, its workflow file, its tests and these lines.

## The SkillSpector trial

In every run: packages are NOT checked against a real vulnerability database; a
package without a finding is not shown to be safe.

`.github/workflows/skillspector.yml` runs `.github/skillspector/trial.py` on
GitHub's runner, in a job that may only read the repository. The job has
GitHub's read-only token: the checkout uses it for the fetch and does not leave
it on disk, and the scan step gets none.
The script installs SkillSpector and every package it needs from PyPI, at the
exact versions and hashes in `.github/skillspector/pin.txt`. It uses no language
model and no model key. Nothing is installed on the maintainer's machine. The
hashes come from the same publishers as the packages, so they protect against a
later change, not against a release that was already bad. Python, pip and the
sandbox programs come with GitHub's runner image and are not pinned.

The scan runs in a network namespace without a usable interface. There the
kernel refuses a connection that the tool, or a process it starts, makes to an
internet address. `.github/skillspector/launch.py` sets an audit hook in the
tool's Python process: a name lookup, a connection or send to an internet
address, or a program start that the hook sees ends the run as `did not run`.
Each run first shows, for one connection from Python, that the kernel refuses it
and that the hook ends the process. `control ok network=closed` means this and
no more. The control does not contact OSV.dev, and the tool is given our offline
snapshot.

The block and the hook have limits:

- The block does not cover services on the runner that are reached through a
  local socket, or files of the runner's user that a later step uses: the tool
  keeps the runner's user and group. A package built to escape could send
  something out that way, and the run would not show it. The maintainer accepted
  this limit (Decision 239). The acceptance ends if the scanner starts blocking
  merges, stays after the 20 pull requests, gets a secret or more rights, or is
  used on a private project.
- Attempts by compiled code, by start-up code of a package, by a new Python
  process that the hook does not see start, and by a child process with its own
  error output are not seen. A `done` run says that no attempt was seen, not
  that there was none.

Each run then scans planted samples: one with a risky instruction, which must be
reported, the same one without it, and one per file type. A last pair names a
made-up package, which must be reported at one version and not at the other.
That lookup uses `.github/skillspector/snapshot.json`, which holds two entries
that we made up. It shows only that the offline route works.

After the samples it scans each directory under `skills/` on its own. A run ends
in one of three ways, and none of them blocks the pull request:

- `done`, with counts: the tool reported no gap. That is not proof that there
  was none.
- `done but incomplete`: the tool reported a gap in at least one skill. Its
  findings are shown and counted, the skill is named with the tool's own
  reasons, and the count is a minimum.
- `did not run`, with a reason and without a count. Nothing can be concluded
  from such a run.

### File types the first run reported on

Each run scans one planted sample per file type, with something risky in it, and
prints a `type=` line for it. `reported=no` means that the type is not shown to
be read. The
[first run on GitHub](https://github.com/TiesL/spec-driven-guardrails/actions/runs/52305326308),
on commit `2c73e9f`, printed `reported=yes` for all six:

- `.md`: `type=md reported=yes`
- `.sh`: `type=sh reported=yes`
- `.tsv`: `type=tsv reported=yes`
- a file without an extension: `type=no-extension reported=yes`
- `.py`: `type=py reported=yes`
- `.json`: `type=json reported=yes`

Such a line says that the tool reported something in that file. It does not say
which rule did, or that other risky content would be found.

- Shell scripts: the `sh` line shows a finding in a planted `.sh` file with a
  command that downloads a script and runs it. It does not show that another
  risky command would be reported. It shows nothing about a shell script without
  an extension: the sample without one holds a written instruction, not a
  script.
- Hook or settings files: the `json` line shows a finding in a planted settings
  file in JSON, whose session-start hook holds that same command. It does not
  show that the tool reads it as a hook that runs by itself, and it shows
  nothing about a hook or setting in another form. Hooks and settings outside
  `skills/` are not scanned at all.

### What a run cannot show

The points in this list and in the next section come from reading the tool's
source at the pinned version. No run has shown them.

- A gap can stay invisible: a line in a requirements file that the tool cannot
  read is skipped without a trace, and in one file the first package gap of a
  kind hides the cause of a later one. Not every part of the tool was read, so
  there may be more.
- A rule has exceptions of its own and can leave a match out without a trace. A
  skill without a finding is therefore not shown to be harmless.
- A file can be loaded without any rule having looked at it, for example when
  the time ran out. That skill is then shown as incomplete, with the reason
  `runtime_limit`.
- Two equal matches on one line can be counted as one.

### The tool's built-in lists

The tool brings three lists of its own, and no switch for them was found:

- packages known as bad (15 on PyPI, 9 on npm), used only for a package that the
  snapshot did not fully check, for example one without an exact version;
- abandoned packages, used always;
- popular package names, to find look-alikes, used always.

An exact version that our made-up snapshot checked does not reach the first
list. So a package on that list that is pinned to an exact bad version gives no
finding from it. The lists are no check of the packages. No skill we ship has a
package file today. A finding from one of these lists is shown and counted like
any other.

### Count, decision and removal

The issue "SkillSpector trial: count and decision" keeps the count. A merged
pull request counts when its last run ended in `done` or `done but incomplete`.
After 20 of them the maintainer gets the findings, split into real and false
alarms, the run time, how many runs were incomplete, and which skills were
incomplete with which reasons. The runs show what the tool found, not what it
missed, and counts from incomplete runs are minimums. The maintainer then
decides: keep, remove, or make it blocking later as its own work item. Nothing
turns blocking on by itself.

Removing the trial means removing `.github/skillspector/`, its workflow file,
its tests and these lines.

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
