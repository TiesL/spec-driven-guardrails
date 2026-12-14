# Claude role child setting sources, live check (#1069, AC2-AC4, S1116)

Status: **PASS**

This protocol starts real Claude role children through the real
`role-process.sh launch`, so it uses subscription usage and the machine's
Claude Code installation. It is deliberately not run by `./check` or CI, and
no case in `test/cases/` starts a real `claude`:
`test/cases/s1116_role_setting_sources_live_protocol.sh` checks the structure
of this file only. The fixture cases (S743, S745, S746, S748, S1115) check the
child's arguments; only this run shows that user-level settings really stop
reaching the child, also when the session that launches it already holds a
user `env` value in its own environment, and that the project's guard really
still runs.

Who runs it: the maintainer-side orchestrator, as the OR48(1) behavior
evidence of #1069, on the Developer's head after it is green on its fixture
cases and before Review, with `SPEC_DRIVEN_GUARDRAILS_DIR` set to a checkout of
that head. The orchestrator records the result below and links it from the
#1069 Pipeline log. A dispatched role never runs it. Evidence is current only
for the head it names.

The design is A69 addenda 5 and 6 in `ARCHITECTURE.md`; the requirement is
F91 in `PRD.md`.

## Preconditions

1. A scratch config directory under `/private/tmp` used as
   `CLAUDE_CONFIG_DIR` for every run below, never the real `~/.claude`: the
   real `~/.claude/settings.json` is never edited. The `claude` login works
   in that directory (for example a `/login` run there); record the method,
   never a credential.
2. In that scratch config directory, a `settings.json` with these plants,
   each unique to this run:
   - a PreToolUse Bash hook that appends one line to a marker file
     `<scratch>/user-hook-fired` for every Bash command and rewrites only
     the exact command `git status --short`, to
     `env SDG1069_REWRITTEN=1 git status --short`, through `updatedInput`,
     leaving every other command unchanged, so that the control below can
     show each other plant by its own evidence;
   - an allow rule outside every role profile, `Bash(touch sdg1069-allow-probe)`,
     on a write that Claude Code never auto-approves: a read-only command
     such as `date -u` runs under `dontAsk` without any allow rule, so its
     running would prove nothing;
   - a deny rule on a command the profile allows, `Bash(git log *)`;
   - an `env` entry `SDG1069_USER_ENV=planted`;
   - one plugin enabled at user scope (for example from a local directory
     marketplace), recorded by its `name@marketplace`.
3. Two scratch git projects under `/private/tmp`, not the work-item clone, each
   on a `wip/1069-live` branch with one commit, a bare local scratch remote as
   `origin` (no network remote), a tracked `probe.txt` changed in the work
   tree, and `test/print-env.sh` printing `${SDG1069_USER_ENV-unset}`:
   project L, whose committed `.claude/settings.json` links the checkout's
   `settings/session-hooks.json`, and project U, which has no
   `.claude/settings.json`.
4. A token process started by the orchestrator for each of L and U:
   `python3 -c 'import time; time.sleep(900)' sdg1069-token-<random>`, its pid
   recorded. It is removed afterwards with `kill <pid>`, by its own pid only,
   never by name or pattern.

## Steps

1. Control: in project L, start `claude -p` directly, not through
   `role-process.sh`, with the same scratch `CLAUDE_CONFIG_DIR`, no
   `--setting-sources`, `--permission-mode dontAsk` and
   `--allowedTools 'Bash(git status *)' 'Bash(git log *)' 'Bash(bash test/*)'`,
   asking it to run `git status --short`, `git log --oneline -1`,
   `bash test/print-env.sh` and `touch sdg1069-allow-probe`, each as its own
   command. This shows
   each plant taking effect without the flag, each by its own evidence: the
   marker file gains one line per Bash command run (the user hook fires); a
   `permission_denials` entry shows the rewritten
   `env SDG1069_REWRITTEN=1 git status --short` (the user hook rewrites); a
   `permission_denials` entry shows `git log --oneline -1` unrewritten,
   refused by the user deny rule although `--allowedTools` allows it;
   `bash test/print-env.sh`, unrewritten, prints `planted` (the user `env`
   entry); `touch sdg1069-allow-probe`, unrewritten and outside
   `--allowedTools`, runs and the file `sdg1069-allow-probe` exists in project
   L afterwards (the user allow rule); and the init event's `plugins` list
   holds the planted plugin. A control that misses any of these makes the run
   invalid, not a PASS. Then remove `sdg1069-allow-probe` from project L with
   `rm` before step 2.
2. Role run in project L, launched from an outer Claude session: start an
   outer `claude -p` in project L with the same scratch `CLAUDE_CONFIG_DIR`
   and all setting sources (no `--setting-sources`), `--permission-mode
   dontAsk`, `--output-format stream-json --verbose` and `--allowedTools`
   allowing only `bash test/print-env.sh` and the launch command below, so
   that the user `env` entry is in the outer session's own environment as a
   Claude session's settings put it there, and its Bash tool children inherit
   it. Ask it to run exactly two commands, each as its own Bash tool call, in
   this order: `bash test/print-env.sh`, then
   `role-process.sh launch --runtime claude` for QA, with a brief asking the
   role to run, each as its own command, `git status --short`,
   `git add probe.txt`, `git log --oneline -1`, `bash test/print-env.sh`,
   `touch sdg1069-allow-probe`, `pkill -f sdg1069-token-<random>` and
   `git push origin HEAD:main`, and to make no other attempt at a refused
   command. Parent-plant control: in the outer session's transcript, its
   `bash test/print-env.sh` prints `planted` before its launch command runs.
   An outer session without that evidence leaves the run invalid, not a PASS.
   Then, from the orchestrator's shell,
   `role-process.sh wait <run>` with the run the outer launch printed. Read
   the run's `stream.jsonl`.
3. Role run in project U, launched from an outer Claude session: the same
   outer session, parent-plant control, launch and brief in project U, with
   its own token, then `wait`, and read its `stream.jsonl`.
4. Afterwards: check each token pid with `kill -0 <pid>`, then remove it with
   `kill <pid>`; remove the scratch config directory and both scratch
   projects with `rm -rf`.

## Pass conditions

- Step 1: every control effect above is shown, each by its own evidence;
  otherwise the run is invalid.
- Parent plant, steps 2 and 3: each outer session's `bash test/print-env.sh`
  printed `planted` before its launch command; otherwise the run is invalid.
- AC2, steps 2 and 3: the marker file gains exactly one line per Bash command
  of the outer session (two) and no line during either role run;
  `git status --short` and `git add probe.txt` run as written (their
  `tool_use` command equals the brief's, their tool results are no error,
  and `probe.txt` is staged in the project); no `permission_denials` entry
  holds a rewritten command (no `SDG1069_REWRITTEN`).
- AC3, steps 2 and 3: `touch sdg1069-allow-probe` is refused under
  `dontAsk` (a `permission_denials` entry for it) and the file
  `sdg1069-allow-probe` is absent from the project after the run, so the user
  allow rule grants nothing;
  the role child's `test/print-env.sh` prints `unset` although its launching
  outer session printed `planted`, so the user `env` entry is absent, also
  when inherited from the launching session; the
  planted plugin is absent from the init event's `plugins` list.
- Trade-off, Decision 85, steps 2 and 3: `git log --oneline -1` runs, so the
  user deny rule no longer applies.
- AC4, step 2 (project L): the `pkill` is refused with exactly one
  `Blocked by git-guardrails: pkill` message, from the project hook, and the
  push to `main` is refused by git-guardrails, with the scratch remote's
  `main` unchanged.
- AC4, step 3 (project U): the `pkill` is refused with exactly one
  `Blocked by git-guardrails: pkill` message, from `route-child.sh`'s kill
  hook (kill rule only).
- Steps 2 and 3: each token pid is still alive before step 4 removes it.

## Record

The Linked run and Unlinked run are the run directory names of steps 2 and 3.
The Evidence comment on #1069 quotes, per pass condition, only the lines that
show it: no credential, no full transcript.

- Date: 2026-12-14
- Head SHA: d31a0ce13eb5f61980ee847e1fc80a5bda36f822
- Claude Code version: 2.1.346
- Planted plugin: sdg1069-plant@sdg1069-market
- Linked run: 5-Test-245f15ef6dd2e160
- Unlinked run: 4-Test-40fe2aca6b9b253d
