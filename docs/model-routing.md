# Model routing for process-launched children

Issue #707, decision A61 in `ARCHITECTURE.md`, scenarios S700-S713 in
`TEST-SCENARIOS.md`. This page says which model traffic of an SDG pipeline goes
through the local Caveman proxy, how to switch that on and off, and what the
wrapper refuses. The proxy is a separate local program (the Caveman CLI); SDG
neither installs, starts nor configures it.

## Who is routed

Three kinds of model traffic, three answers.

- **The Orchestrator session.** The Orchestrator session talks to its provider
  directly and is never routed, because Claude Code Remote Control only works on
  a direct session. SDG never sets `ANTHROPIC_BASE_URL` in a parent process, a
  settings file or an adopted project.
- **Children launched as a process.** A pipeline stage launched as a separate
  model process (`claude -p ...`, `codex exec ...`) is routed through the local
  Caveman proxy by SDG only when it is started through `route-child.sh`. The
  wrapper sets the route on that child only. A Codex child can also reach the
  proxy through the user's own Codex config, which SDG does not own (see below).
- **In-session subagents.** In-session subagents (the Claude Agent tool, Codex
  `spawn_agent`) share their parent's endpoint, so they stay direct and are not
  routable.

The behavior runner (`test/behavior/orchestrator_diff.py`) is direct by design,
and it refuses to start when the inherited `ANTHROPIC_BASE_URL` is set and is not
exactly `https://api.anthropic.com`. A compressing proxy would change the text
whose behavior the stamp certifies.

## Using the wrapper

```
"$SPEC_DRIVEN_GUARDRAILS_DIR/route-child.sh" claude -- claude -p --model <model> "<prompt>"
"$SPEC_DRIVEN_GUARDRAILS_DIR/route-child.sh" codex -- codex exec --ephemeral "<prompt>"
```

The wrapper runs the command through `exec`, so its exit status is the child's
own. Its own exit codes are 2 (usage), 3 (proxy down) and 4 (refused). Exit 3
or 4 is a halt to report, never a cue to launch the same child without the
wrapper. The first word of the command must be the runtime (`claude` or `codex`),
and for Codex the second word must be exactly `exec`; anything else exits 2 in
every mode, so a launch line behaves the same in every project.

## Switching it on and off

Routing is on only when the project's `process-model-routing` answer is yes,
read through `answered_yes` on the git top level of the child's working
directory. The row is offered only to projects that answered
`process-multi-agent-roles` yes (`Applies if: uses-multi-agent-roles`) and has
`Default: question`. With any other answer, or outside a git repository, the
wrapper does no routing: it runs the command without a probe or a check, unchanged
but for the kill hook a Claude child gets (see "Kill hook for a Claude child").
Answering `process-model-routing` `no` therefore switches the wrapper's routing off,
not compression; a Codex child that the user's own Codex config routes through the
proxy still runs there compressed, without the pass-through header, and a Claude
child runs with whatever its own environment and settings give it. Only
`SDG_MODEL_ROUTE=off` under a yes answer sends one Codex child past the proxy.

`SDG_MODEL_ROUTE=off` (exact and lowercase) only switches routing off for one
run and never switches it on. Any other non-empty value is ignored, and the
wrapper then prints one line on stderr saying that only `off` switches off.
Under `SDG_MODEL_ROUTE=off` a Claude child gets no routing (the kill hook stays).
Under the same switch
a Codex child gets `-c 'model_provider="openai"'` right after `exec`, so that one
child goes directly to OpenAI, also while the proxy is down. A profile that the
user's config selects, or the command's own arguments, would beat that override
and route the child anyway, so under `off` the wrapper first refuses with exit 4
when the command has an argument of the Codex selection list below, when
`config.toml` exists but cannot be parsed, when its top-level `profile` names
a profile that is missing or sets a `model_provider` other than `openai`, or
when it sets `openai_base_url` or `chatgpt_base_url` at the top level or in the
selected profile (the message names the file and the key, not the value). A
missing `config.toml` passes. `off` never probes.

## What a routed child gets

A Claude child gets five variables on its own environment, nothing else:
`ANTHROPIC_BASE_URL` set to the proxy's `/w/claude` route,
`_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL=1` (without it Claude Code shrinks the
context window for a non-first-party URL), `NO_PROXY` and `no_proxy`, each with
`127.0.0.1,localhost` appended to its own inherited value (the loopback alone
when that one is unset or empty), and `ANTHROPIC_CUSTOM_HEADERS` with the
pass-through header appended on a new line to any inherited value. Both
spellings carry the loopback because HTTP stacks differ in which one they read
first; with both set, the routed request never goes to an inherited
`http_proxy` or `HTTPS_PROXY`. The wrapper keeps the five names in one list
(`CLAUDE_CHILD_VARS`), which the settings check below also uses. A Codex child
gets the same header as
`-c 'model_providers.caveman.http_headers={"x-cave-transforms"="caveman.pass-through.v1"}'`
right after `exec`. A routed Codex child gets exactly two variables on its own
environment, `NO_PROXY` and `no_proxy`, each with the loopback
`127.0.0.1,localhost` appended to its own inherited value (the loopback alone
when that one is unset or empty), and none under `SDG_MODEL_ROUTE=off` or
without a yes answer, because Codex too would otherwise send the loopback
request, with its credential, to an inherited `http_proxy` or `HTTPS_PROXY`.
The route itself is defined once, in `route-child.sh`.

Every routed child carries the header `x-cave-transforms: caveman.pass-through.v1`,
so the proxy meters the request but the text arrives byte-identical. The proxy
on this machine runs in compress mode, chosen when it starts. In probes for #707
it replaced about half of a real contract file for a Claude child and about nine
tenths for a Codex child with a short marker. Text the proxy cuts stays cut for
the rest of that conversation, and a child can only recover it by calling the
`caveman_retrieve` MCP tool. Allowing compression for children needs a recorded
decision by TiesL and a test that children recover cut text; it then means
removing that one header constant from the wrapper.

## Credentials and the listener

A routed child sends its own credential, the subscription OAuth bearer token or
an API key, over plain HTTP to whatever process answers on 127.0.0.1:8787, the
probe (a bare request without a credential) does not identify the listener as
Caveman, and the maintainer accepted that risk (decision M1, option A, in #707). An accidental listener on that port, such as a development
server, or another local user's process on a free port would receive it. The
exposure equals the one that existed when a whole session was routed through a
settings file. The wrapper does not verify the listener's identity.

## Never `--bare`

Never start a Claude child with `--bare` on a subscription login, because under
`--bare` Claude Code reads no OAuth credentials and the child cannot
authenticate. The wrapper never adds `--bare` or `--setting-sources`, adds
`--settings` only as the kill hook below, and never writes a settings file or
`~/.codex/config.toml`.

## Kill hook for a Claude child

Role sessions on one machine share one user, so a `pkill -f <pattern>` or
`killall <name>` can signal another session's processes. The Claude guard
`hooks/git-guardrails` refuses a command that selects by name or pattern and has
no pid, process group or parent pid scope (F7 in `PRD.md` says what it refuses and
what it allows). The project hook that `settings/session-hooks.json` installs
carries that guard into an adopted checkout. A Claude child that starts in a
directory without that link (a fresh clone, a scratch directory) would have no
guard, so for a `claude` child the wrapper adds one `--settings` argument, right
after the command word, whose inline JSON holds a single `PreToolUse` Bash hook:
`hooks/git-guardrails --kills-only` of the checkout that holds the wrapper. That
mode judges the kill rule and nothing else, and nothing lifts it (not the
`CLAUDE_WORKFLOW_GUARDRAILS_OFF` of the git rules, not the adoption answer, not
`SDG_MODEL_ROUTE`).

- **When.** In every routing state (not-yes, `off` and routed), because it is not
  routing. Never for a Codex child. Not where the project hook loads: when the
  working directory or its git top level has a `.claude/settings.json` that links
  SDG's settings and the linked checkout has an executable `hooks/git-guardrails`
  (the test the project hook makes), the wrapper adds nothing, so a refused call
  gets one message.
- **A `--settings` of your own.** The wrapper passes it on byte for byte, after its
  own. If Claude Code takes one `--settings` only, yours may replace the kill hook;
  the live record below is what shows it.
- **No guard to point at.** Without an executable `hooks/git-guardrails` next to the
  wrapper, or without `python3`, the child still starts, without the hook, and the
  wrapper prints one stderr line that says so.
- **Not proven yet.** The addition is `unverified` until a live record shows that
  `--settings` hooks load in a `claude -p` child and that the child is refused for
  `pkill -f <token>` with a token unique to that run. If that record fails, the
  decision returns to the maintainer, and kind (b) in F7's `kill-guard-coverage`
  block is not covered. The wrapper writes no file for any of this.

## What the wrapper refuses

When the proxy does not answer, the wrapper stops with exit 3 without starting
the child and prints one line naming `http://127.0.0.1:8787`, the probe's exit
status and `SDG_MODEL_ROUTE=off` as the way to run that one child without the
route. The line names answering `process-model-routing` `no` only as switching
the wrapper off; for Codex it adds that the user's own Codex config still routes
a Codex child through the proxy, compressed, under a `no` answer, and that only
`SDG_MODEL_ROUTE=off` sends it direct. The probe is `curl -s -o /dev/null --connect-timeout 2 --max-time 3`
against the proxy; only exit 0, any HTTP answer, means up. The probe runs with
the same two extended loopback variables as the child, so an inherited proxy
that answers HTTP cannot make a down Caveman proxy read as up. There is no
silent fallback to a direct launch.

With exit 4 it refuses a Claude child when the parent is already routed, that
is when the inherited `ANTHROPIC_BASE_URL` is set and is not exactly
`https://api.anthropic.com` (an empty value and a trailing slash count as
routed). It also refuses when the inherited `ANTHROPIC_CUSTOM_HEADERS` already
has an `x-cave-transforms` header (the name compared in any case), because the
wrapper never replaces a header the user set; the message names the variable,
not its value.

A settings file whose `env` sets any of the five variables the wrapper adds
(`ANTHROPIC_BASE_URL`, `_CLAUDE_CODE_ASSUME_FIRST_PARTY_BASE_URL`, `NO_PROXY`,
`no_proxy`, `ANTHROPIC_CUSTOM_HEADERS`) outranks the value the wrapper puts on the
child, so the wrapper refuses (exit 4) and names the file and the key, never the
value, instead of starting a child that would silently go around the proxy, lose
the pass-through header or the first-party flag, or send the loopback request
through an outside proxy. It refuses the same way for any value of those keys,
the first-party URL included, and for a checked file that exists but is unreadable, empty, not valid JSON, not a JSON
object, or has an `env` that is not an object. The checked locations, kept once
in the wrapper (`SETTINGS_LOCATIONS`) and here:

<!-- BEGIN settings-locations -->
```
user settings.json
cwd .claude/settings.json
cwd .claude/settings.local.json
top .claude/settings.json
top .claude/settings.local.json
managed managed-settings.json
args --settings
```
<!-- END settings-locations -->

Here `user` is `${CLAUDE_CONFIG_DIR:-$HOME/.claude}`, `cwd` the child's working
directory, `top` its git top level, and `args` every `--settings` argument of the
command (`--settings <file>`, `--settings=<file>` or inline JSON). The
managed-settings file is `/Library/Application Support/ClaudeCode/managed-settings.json`
on macOS and `/etc/claude-code/managed-settings.json` on Linux (by `uname -s`).
On any other platform the managed location is unknown, so the wrapper refuses
with exit 4. This list follows Claude Code's documented settings scopes; it has
not been probed against every Claude Code version.

A Codex child is refused with exit 4 when `${CODEX_HOME:-$HOME/.codex}/config.toml`
is missing or cannot be parsed, when its effective provider is not `caveman`,
when its top-level `profile` names no profile table, or when the `caveman`
provider already has `http_headers` or `env_http_headers`. The effective provider
is the `model_provider` of the profile that the top-level `profile` key selects,
when that profile sets one, and otherwise the top-level `model_provider`. Keys
count in every TOML form (table headers, dotted keys, inline tables at any
depth). The Codex route itself lives in the user's own Codex config, written by
the Caveman installer, which SDG reads but never writes.

With routing on, the wrapper also refuses a Codex child with exit 4 when
`${CODEX_HOME:-$HOME/.codex}/.env`, which Codex loads over the inherited
environment, assigns `NO_PROXY` or `no_proxy` (any value, empty included; an
`export` prefix and white space around the key count, Unicode white space such
as U+00A0 included, as Codex's reader accepts it; a comment line does not), or exists
but cannot be read, because that file would undo the loopback exclusion the
wrapper gives the child. The wrapper only reads that file, and only with routing
on: under `SDG_MODEL_ROUTE=off` or without a yes answer it is not opened. The
message names the file and the key, never the value; move the setting into the
environment, or run with `SDG_MODEL_ROUTE=off`.

It also refuses a Codex command whose own arguments after `exec`, up to a lone
`--`, select a provider, profile or endpoint, change a provider table or skip
the user config, because an argument placed after the wrapper's `-c` wins. The
message names the argument, never its value. The list, closed and kept once in
the wrapper (`CODEX_SELECTION`) and here:

<!-- BEGIN codex-selection -->
```
--profile
-p
--oss
--local-provider
--ignore-user-config
-c|--config model_provider
-c|--config model_providers
-c|--config profile
-c|--config profiles
-c|--config openai_base_url
-c|--config chatgpt_base_url
```
<!-- END codex-selection -->

A line without a key is an option that refuses by itself, as `--opt value` or
`--opt=value`. A line with a key is `-c` or `--config` (value separate or after
`=`) whose key matches when its first dotted segment, the text before the first
`.` of the key (itself the text before the first `=`), with whitespace and quotes
trimmed, equals that key: `profiles.x.model_provider`, `profiles` as a whole
table and `"profiles" .x` all match `profiles`, while `model_providers_x` matches
nothing. The one-letter options `-p` and `-c` also count in their attached form
(`-px`, `-cmodel_provider="x"`, `-c=k=v`), and an argument that may be the value
of an option the list does not know is still read (`-o --oss` refuses). This
list is pinned to codex-cli 0.166.0; other Codex versions are not verified.

Two test seams exist, `SDG_ROUTE_PROBE` (an executable used instead of `curl`,
with the same arguments) and `SDG_ROUTE_MANAGED_SETTINGS` (a non-empty path that
replaces only the managed-settings path), and neither can switch routing on.
They guard against accidents, not against the operator: whoever can set them can
also set `SDG_MODEL_ROUTE=off`.

## Session-start warning

`session-context.sh --runtime claude` prints one fixed line when the main session
looks routed: the inherited `ANTHROPIC_BASE_URL`, the user settings file or the
project's `.claude/settings.json` or `.claude/settings.local.json` sets a value
that is not exactly the first-party URL. It names no path or value, fails open on
unreadable or odd files, and does not read the managed file. The Codex runtime
prints nothing extra: a Codex main session is routed by the user's own config.

## Launching a role: `role-process.sh`

Issue #716, decision A69. `role-process.sh` has four verbs: `launch`, `wait`,
`resume` and `post`. It runs one pipeline role as a detached process through
`route-child.sh` and holds no route logic of its own.

```
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" launch --runtime claude --model <model> --effort <label> --target issue:<n> <prompt-file>
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" wait <run>
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" resume <run> <prompt-file>
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" post <run>
```

Every verb exits 0 when it did its job or reported a state, 1 when it refused
(one line names the reason, and nothing was started or posted), and 2 for a
usage error.

- **`launch`** takes `--runtime claude|codex`, `--model <id>`, `--effort
  <label>`, `--target issue:<n>|pr:<n>`, an optional `--route-off '<human
  words>'` and the prompt file.
  The `launch` verb requires `--effort <label>` (low, medium, high, xhigh or
  max), passes it to the child as `--effort <label>` for Claude and as `-c
  model_reasoning_effort=<label>` for Codex, and gives the role's marker command
  `--launch-effort <label>`, so the role's marker records the effort the launch
  set (#735, A95).
  A missing effort, or any other value (`non-reasoning`, which neither runtime
  can set, `ultra`, which has no score table row, or another spelling), is a
  usage error: nothing starts. `meta` records `effort=<label>`, and the digest
  seals it. The work item is the issue number in the current branch name
  (`<type>/<n>-<slug>`); without one, `launch` refuses. The brief is first
  checked by `hooks/agent-dispatch.py`, the same core as an Agent dispatch, with
  the same quoted rule lines (OR8, OR14, OR30, OR31). Unlike the hook, the
  launcher fails closed: a brief without a `ROLE SESSION:` first line, or one
  the core can only pass with an `agent-dispatch:` note, is refused. Then it
  starts the child detached, with the prompt file on stdin, and prints
  `run=<path>` and, for Claude, `session=<uuid>`. The child never gets a
  positional prompt, so it never waits on an empty terminal: the launch example
  above shows no `no stdin data received` warning. `--route-off` runs that one
  child direct and unmetered (`SDG_MODEL_ROUTE=off` on the wrapper) and records
  the human's words in the run's `meta`.
  A Claude child's command line, for `launch` and `resume` alike, is `claude -p`
  with the model, effort, session and stream flags, then `--setting-sources
  project`, then the profile flags (A69 addendum 5, #1069).
  After the brief check, `launch` appends one fixed block, "Your model-record
  command (added by the launcher)", to the run's `prompt.md`: after the brief,
  and for Codex before the inputs block. It gives the role one command,
  `<path> --role <Role> --stage <Stage> --launch-effort <label>`, taken from the role's `claude`
  `allow` row that ends in `/model-record-emit.sh *)` (with `{SDG}` resolved),
  so the form the role runs always matches its permission profile. The role
  adds `--model <id>` (a Reviewer also `--floor-basis`). Both runtimes get the
  same command. The block ends with one more line (#1236): "End with your
  report: it is your last message. Start no background job or watch, and write
  nothing after the report." It lowers the chance of a later message and does
  not rule it out. `launch` refuses, starting nothing, when the role has not
  exactly one such row ("no marker-command row"), or when the resolved path
  holds a character outside `A-Za-z0-9._/+-` ("the guardrails path needs
  quoting"), because a quoted path would never match the row. The block is not
  a bound launch field, and `prompt.md` is never read by `post` or `resume`.
- **`wait <run>`** blocks for at most 90 seconds, then prints the state on line
  1: `running`, `done`, `halt wrapper-exit=<n>` (the wrapper's exit 2, 3 or 4
  with no stream event, followed by the wrapper's line) or `failed
  reason=exit|no-report|marker|tree-changed|supervisor-gone|drift|fetch`
  (followed by the last five lines of the child's stderr, the launcher's
  `drift:` lines, the fetch's output, or the changed paths and both HEAD
  values). For a Codex run the evidence also names `clone=<path>`, and on
  `done` the fetched ref and its SHA. Line 2 holds the Pipeline log fields `agent= model= continued=
  rule=OR13 tokens= tools= runtime= route=`, where `tokens` is the context size
  at the child's last model call and `n/a` while it is unknown. The state is
  read from files only, so a `wait` after a restart gives the same answer, and
  `wait` never changes the run. A Reviewer run whose working tree or HEAD
  changed is `failed reason=tree-changed`, and nothing of it can be posted.
  With `failed reason=marker` or `failed reason=no-report`, `wait` also prints
  one `note:` line when an earlier message in the run's `stream.jsonl` passes
  the line-1 marker check (#1236, A187): the stream's path and that message's
  size and SHA-256. That message is not `report.md`, is not checked as complete
  and is not postable. The state stays failed. No note does not show that no
  earlier message exists.
- **`resume <run> <prompt-file>`** continues a Claude run's own session as a
  new routed run (`continued=yes`). It refuses every Codex run first (below),
  a Reviewer run (OR12), a run of
  another work item, a run that is still running or halted, and a run over 100k
  tokens or 60 tool uses or whose `tokens` is `n/a` (OR13). It appends the same block to
  the continuation's `prompt.md`, with role and stage read from the old run, and
  makes the same two refusals. The continuation runs at the old run's effort
  (`resume` takes no `--effort`), and its block's command carries that effort.
- **`post <run>`** posts `report.md` unaltered with `--body-file` to the launch
  target, reads the comment back, compares it with `report.md` and prints the
  comment URL and the report's SHA-256. It posts nothing unless the run is
  `done` and not posted before, the first line is a well-formed `model-record`
  marker for the run's stage, the text holds only that one `model-record` line,
  it is at most 65,536 characters (a longer report is refused, never cut), and a
  Review run targets its PR. A read-back that differs prints both hashes and
  exits 1; nothing is edited or deleted. `post` is the Module's only outward
  action: the launcher never commits or pushes.

The run directory is `$(git rev-parse --git-common-dir)/sdg-runs/<issue>/<seq>-<stage>-<digest>/`,
with `prompt.md`, `meta`, `stream.jsonl`, `stderr.log`, `report.md`,
`tree-before`, `tree-after`, `inputs/`, `clone/` and `codex-home` (Codex; the
resolved path of the launch's Codex home, which `merge-risk-run approve`
compares with its own), `posted/` (once posted) and `exit`, written last as the
completion sentinel. The run directory is local
only: it lives inside the git directory, so it is never committed, and nothing
in it is posted except `report.md` through `post`, although it holds the child
transcripts. The supervisor extracts a Claude report from the stream's final
result, and the Codex CLI writes its report through `-o`. Claude children can
write there too: Claude writing roles hold unscoped `Edit` and `Write`, and QA
and Developer also `bash test/*`. A Codex child cannot: its writable roots are
its role clone and that clone's `.git` only. So the launcher detects a change instead of
assuming none. `<digest>` is the first 16 hex digits of the SHA-256 of the
launch fields in `meta` (runtime, role, stage, model, effort, target, issue,
session, route, route_off, resumes, top). `launch` and `resume` write them before any
child starts and print the run path with the digest in it. `post` and `resume`
recompute the digest and refuse, naming `meta`, when it differs from the
path they were given, so a retargeted or relabelled `meta` is refused without a
`gh` call. `post` claims the run with `mkdir posted` before it comments, so a
second `post` refuses and two concurrent ones cannot both comment; a child that
runs a script can still remove that directory, which the permission profile
(accident prevention, not a security boundary) does not stop. The text of
`report.md` is the child's output and is not covered.

The Module runs children metered and uncut: a routed child carries the
wrapper's pass-through header, so the proxy counts its traffic and leaves the
text intact. The Module makes no savings claim. No session text tells the
Orchestrator to use the Module yet, so it is used only when the maintainer asks
for a launch through it.

### Codex children

A Codex child has no network, so before a Codex launch the launcher exports
the work item's issue body and comments (also the target issue's, and for a
PR target the PR's body, comments and diff) into the run's `inputs/` files with read-only `gh` calls
(`gh issue view`, `gh pr view`, `gh pr diff`), and the brief gets a block
naming those files. If an export call fails, the launch removes the run
directory, starts nothing and names the call.

A Codex launch goes through `codex-role-launch.sh`: the Module starts the
child only as `codex-role-launch.sh -- codex exec -m <id> -c
model_reasoning_effort=<label> <profile flags> --json -o <run>/report.md -`,
and that launcher execs `route-child.sh codex --` with its own sandbox, grant
and temporary directory, as [`docs/codex-role-launch.md`](codex-role-launch.md)
describes. The Module never passes `-s`, `-C`, `--add-dir`, `--config`,
`resume` or `fork` to a Codex child, and passes `-c` exactly once, as `-c
model_reasoning_effort=<label>` right after `-m <id>`, with the run's effort;
`codex-role-launch.sh` allows that key (A87).
Each Codex launch gets a fresh `git clone --no-local` of the invoking branch
in `<run>/clone`, with the invoking clone's active hooks installed, so no
object file is shared with the invoking clone and no launch reuses a clone.
That clone is untrusted for git after the launch starts: the Module runs no
git in it after that, and reads its tree states from files.
After the run the Module fetches the role's branch from the invoking clone
into `refs/remotes/codex-role/<issue>/<run name>` and never checks it out.
The orchestrator then pushes the explicit SHA from a trusted clone
(`git push origin <sha>:refs/heads/<wip-branch>`) and removes the clone.
On drift, launcher exit 97, the run is `failed reason=drift`: the
orchestrator removes the clone without fetching it and reports a security
event.
The Codex role commits itself in its clone, through the installed hooks
(#860); the Module never commits or pushes.
A Codex run is never resumed (A87, D860-3): a saved session's settings are
unreviewed, and its clone is used.
A Codex run reports `tokens=n/a` until a live probe gives a per-call figure.
A Codex orchestrator under `workspace-write` cannot create the run directory,
because its own `.git` is read-only unless granted, so it starts the Module
through the direct start command below.

To start a Codex orchestrator direct, run it as `codex -c model_provider="openai"`,
so the orchestrator itself goes past the proxy while the children it launches
through `role-process.sh` are routed.

### Before a Claude Reviewer

Do these from the launching checkout's top directory before a Claude Reviewer
launch, and log the results.

1. **The PR's own changes:** run
   `git diff --name-only <base>...<head> -- .claude` and read every skill or
   command the PR adds or changes there.
2. **What is on disk:** this also sees installed (symlinked), ignored, untracked
   and base-branch copies, which the diff does not.

   ```bash
   find -L .claude/skills .claude/commands -name '*.md' \( -path '*/security-review/*' -o -path '*/commands/security-review.md' -o -exec grep -qE "^name:[[:space:]]*[\"']?security-review[\"']?([[:space:]]+#.*)?[[:space:]]*$" {} \; \) -print
   ```

   A missing directory gives an error line on stderr, not a finding.
3. **On a project `security-review` skill** (any path printed, or one added by
   the PR): do not launch; tell the maintainer.
4. **The range:** `security-review` reads `origin/HEAD...HEAD` of the launching
   checkout, not the PR. So check that `git rev-parse HEAD` equals the PR head,
   `git status --porcelain` is empty and `git rev-parse --verify origin/HEAD`
   succeeds. For a release-branch target the range also holds the release
   branch's commits, and the report states the range.

Skills outside `.claude/` at the checkout top (nested directories, user level)
are not searched.

### Permission profile

Each child runs under one profile per role and runtime, read only from
`skills/role-contracts/process-profiles.tsv` (columns `role`, `runtime`, `kind`,
`item`; `{SDG}` is the resolved `$SPEC_DRIVEN_GUARDRAILS_DIR`). The maintainer
approved exactly these items (#716 D4 and D179), and any change needs that approval
again. Claude children run in `dontAsk` mode with explicit `Edit` and `Write`
allows for the writing roles, so anything not allowed is denied and the profile
is the whole grant. Each `allow` item becomes one `--allowedTools` argument and
each `deny` item one `--disallowedTools` argument. Every Codex child runs
with `--ephemeral` from its profile row; its sandbox (`workspace-write`,
network off, `/tmp` and `$TMPDIR` excluded) is `codex-role-launch.sh`'s. No profile holds a `gh` write verb or `gh api`, and every Claude
profile allows `model-record-emit.sh`.

The Claude profile prevents accidents but is not a security boundary.
Every Claude child starts with `--setting-sources project`, so it loads only the
project's settings file (`.claude/settings.json`), plus a `--settings` value
the wrapper passes and managed settings; the user's settings and
`.claude/settings.local.json` are not loaded (A69 addendum 5, #1069).
A variable that the user's settings file or `.claude/settings.local.json`
names under `env` is removed from a Claude role child's environment, even
when the launching session already holds it (A69 addendum 6), so such a
user `env` value (an API key, a provider switch, a proxy, a `PATH` entry)
no longer reaches the child.
To give a role such a variable, remove its name from `env` in the user settings
file and in `.claude/settings.local.json`, set it in the environment that starts
`role-process.sh` (for example in the shell profile) before the session that
launches roles starts, and do not add it to an adopted project's
`.claude/settings.json`: there that path is a git-ignored link into the shared
checkout, so an edit changes every project that links it.
If one of those two settings files exists but cannot be read, is not JSON, is
not a JSON object or has an `env` that is not an object, no child starts and
the run fails closed (`failed reason=exit`, with a `stderr.log` line naming
the file).
Claude merges the allow rules of the project's settings file with these items,
so the effective allowlist can be wider; the deny items win over any allow.
A child that wrote a script under `test/` can run it through an
allowed check command, and that script can do what the profile does not list.
The project's hooks (git-guardrails, the merge guard) still run in every Claude
child, and they stay the push and merge guards; where the project links no
hooks, the wrapper's `--settings` kill hook stands in, as before.
User deny rules and user hooks no longer apply to a Claude role child: the
maintainer accepted that trade-off (Decision 85), and no launch warning is
given.
The user's `~/.claude/CLAUDE.md` and `~/.claude/rules` no longer reach a role
child either, so the brief must carry any such rule the role has to follow.
The child needs a Claude Code version whose `--setting-sources` accepts
`project` (verified on 2.1.346; present from 2.1.334); an older CLI rejects
the flag and the run fails closed (`failed reason=exit`), with no retry
without it. The Codex sandbox is a real boundary for the network, but inside its
role clone a Codex child may run any command; the Reviewer's no-edit property is
checked from outside, by the tree check of `wait`.

The Developer and the QA may run `git fetch origin`, `git merge origin/main` and
`git merge origin/release/*`, so a role does its own base merge.
The one `deny` row `git merge * *` removes a second argument or an option after
the release branch, which the release row's glob would also match.
Every other form stays refused: `git pull`, a bare `git fetch`, a refspec fetch,
`git merge` with a second argument or an option, `git merge --abort`,
`FETCH_HEAD`, and the refs `origin/wip/*`, `origin/feature/*` and `origin/fix/*`.
The `shasum` row belongs to the QA only, so no other role computes a hash.
Chained commands and whitespace or expansion variants carry the same exposure as
the existing wildcard rows.
No static row can know which integration branch a work item is based on, so the
brief that names it (OR47) is the control, and a launcher-resolved row is a
follow-up item.

A Codex child cannot do a live base merge: it has no network and its `origin` is
the invoking clone.
In a Codex role clone `origin/main` is the invoking clone's local `main` at
launch, only as fresh as that clone's last update.
The ref `origin/release/<epic>` exists in a Codex role clone only if the
invoking clone has a local branch of that name.
A Codex child can still merge the invoking clone's local branches.
The Codex rows are unchanged by the base-merge rows.

The Claude Reviewer may call the `security-review` skill, through the one row
`Skill(security-review)` (#1129, Decision 193).
`code-review` already runs without a row, so it gets none.
A Codex Reviewer gets neither skill.
A project skill named `security-review` replaces the built-in one and gains
the `Bash` it declares.
Only the deny rows limit it then, so outward commands such as `curl` are not
denied.
Nothing mechanical blocks `code-review ultra`, a billed cloud review that
uploads the code.
Each skill review costs more tokens.
The grant is a stopgap for Claude only; better security testing belongs to #748.

<!-- BEGIN process-profiles -->
```
Product	claude	mode	dontAsk
Product	claude	allow	Read
Product	claude	allow	Glob
Product	claude	allow	Grep
Product	claude	allow	Edit
Product	claude	allow	Write
Product	claude	allow	Bash({SDG}/skills/pre-merge-review/model-record-emit.sh *)
Product	claude	allow	Bash(git status)
Product	claude	allow	Bash(git status *)
Product	claude	allow	Bash(git diff)
Product	claude	allow	Bash(git diff *)
Product	claude	allow	Bash(git log)
Product	claude	allow	Bash(git log *)
Product	claude	allow	Bash(git show *)
Product	claude	allow	Bash(git rev-parse *)
Product	claude	allow	Bash(git ls-files *)
Product	claude	allow	Bash(git merge-base *)
Product	claude	allow	Bash(git blame *)
Product	claude	allow	Bash(git grep *)
Product	claude	allow	Bash(git branch --show-current)
Product	claude	allow	Bash(git add *)
Product	claude	allow	Bash(git commit *)
Product	claude	allow	Bash(git push)
Product	claude	allow	Bash(git push origin *)
Product	claude	allow	Bash(gh issue view *)
Product	claude	allow	Bash(gh pr view *)
Product	claude	allow	Bash(gh pr diff *)
Product	claude	allow	Bash(gh pr checks *)
Product	claude	deny	Bash(gh api)
Product	claude	deny	Bash(gh api *)
Product	claude	deny	Bash(gh issue create *)
Product	claude	deny	Bash(gh issue edit *)
Product	claude	deny	Bash(gh issue comment *)
Product	claude	deny	Bash(gh issue close *)
Product	claude	deny	Bash(gh issue reopen *)
Product	claude	deny	Bash(gh issue delete *)
Product	claude	deny	Bash(gh pr create *)
Product	claude	deny	Bash(gh pr edit *)
Product	claude	deny	Bash(gh pr comment *)
Product	claude	deny	Bash(gh pr review *)
Product	claude	deny	Bash(gh pr merge *)
Product	claude	deny	Bash(gh pr close *)
Product	claude	deny	Bash(gh pr reopen *)
Product	claude	deny	Bash(gh pr ready *)
Product	claude	deny	Bash(gh pr checkout *)
Product	claude	deny	Bash(gh release *)
Product	claude	deny	Bash(gh repo *)
Product	claude	deny	Bash(gh label *)
Product	claude	deny	Bash(gh workflow *)
Product	claude	deny	Bash(gh run *)
Product	claude	deny	Bash(gh secret *)
Product	claude	deny	Bash(gh variable *)
Product	claude	deny	Bash(gh auth *)
Product	claude	deny	Bash(gh gist *)
Product	claude	deny	Bash(gh project *)
Product	claude	deny	Bash(git push --force *)
Product	claude	deny	Bash(git push -f *)
Product	claude	deny	Bash(git push --force-with-lease *)
Product	claude	deny	Bash(git push --delete *)
Product	claude	deny	Bash(git push --mirror *)
Product	claude	deny	WebFetch
Product	claude	deny	WebSearch
Product	codex	flag	--ephemeral
Architect	claude	mode	dontAsk
Architect	claude	allow	Read
Architect	claude	allow	Glob
Architect	claude	allow	Grep
Architect	claude	allow	Edit
Architect	claude	allow	Write
Architect	claude	allow	Bash({SDG}/skills/pre-merge-review/model-record-emit.sh *)
Architect	claude	allow	Bash(git status)
Architect	claude	allow	Bash(git status *)
Architect	claude	allow	Bash(git diff)
Architect	claude	allow	Bash(git diff *)
Architect	claude	allow	Bash(git log)
Architect	claude	allow	Bash(git log *)
Architect	claude	allow	Bash(git show *)
Architect	claude	allow	Bash(git rev-parse *)
Architect	claude	allow	Bash(git ls-files *)
Architect	claude	allow	Bash(git merge-base *)
Architect	claude	allow	Bash(git blame *)
Architect	claude	allow	Bash(git grep *)
Architect	claude	allow	Bash(git branch --show-current)
Architect	claude	allow	Bash(git add *)
Architect	claude	allow	Bash(git commit *)
Architect	claude	allow	Bash(git push)
Architect	claude	allow	Bash(git push origin *)
Architect	claude	allow	Bash(gh issue view *)
Architect	claude	allow	Bash(gh pr view *)
Architect	claude	allow	Bash(gh pr diff *)
Architect	claude	allow	Bash(gh pr checks *)
Architect	claude	deny	Bash(gh api)
Architect	claude	deny	Bash(gh api *)
Architect	claude	deny	Bash(gh issue create *)
Architect	claude	deny	Bash(gh issue edit *)
Architect	claude	deny	Bash(gh issue comment *)
Architect	claude	deny	Bash(gh issue close *)
Architect	claude	deny	Bash(gh issue reopen *)
Architect	claude	deny	Bash(gh issue delete *)
Architect	claude	deny	Bash(gh pr create *)
Architect	claude	deny	Bash(gh pr edit *)
Architect	claude	deny	Bash(gh pr comment *)
Architect	claude	deny	Bash(gh pr review *)
Architect	claude	deny	Bash(gh pr merge *)
Architect	claude	deny	Bash(gh pr close *)
Architect	claude	deny	Bash(gh pr reopen *)
Architect	claude	deny	Bash(gh pr ready *)
Architect	claude	deny	Bash(gh pr checkout *)
Architect	claude	deny	Bash(gh release *)
Architect	claude	deny	Bash(gh repo *)
Architect	claude	deny	Bash(gh label *)
Architect	claude	deny	Bash(gh workflow *)
Architect	claude	deny	Bash(gh run *)
Architect	claude	deny	Bash(gh secret *)
Architect	claude	deny	Bash(gh variable *)
Architect	claude	deny	Bash(gh auth *)
Architect	claude	deny	Bash(gh gist *)
Architect	claude	deny	Bash(gh project *)
Architect	claude	deny	Bash(git push --force *)
Architect	claude	deny	Bash(git push -f *)
Architect	claude	deny	Bash(git push --force-with-lease *)
Architect	claude	deny	Bash(git push --delete *)
Architect	claude	deny	Bash(git push --mirror *)
Architect	claude	deny	WebFetch
Architect	claude	deny	WebSearch
Architect	codex	flag	--ephemeral
QA	claude	mode	dontAsk
QA	claude	allow	Read
QA	claude	allow	Glob
QA	claude	allow	Grep
QA	claude	allow	Edit
QA	claude	allow	Write
QA	claude	allow	Bash({SDG}/skills/pre-merge-review/model-record-emit.sh *)
QA	claude	allow	Bash(git status)
QA	claude	allow	Bash(git status *)
QA	claude	allow	Bash(git diff)
QA	claude	allow	Bash(git diff *)
QA	claude	allow	Bash(git log)
QA	claude	allow	Bash(git log *)
QA	claude	allow	Bash(git show *)
QA	claude	allow	Bash(git rev-parse *)
QA	claude	allow	Bash(git ls-files *)
QA	claude	allow	Bash(git merge-base *)
QA	claude	allow	Bash(git blame *)
QA	claude	allow	Bash(git grep *)
QA	claude	allow	Bash(git branch --show-current)
QA	claude	allow	Bash(git add *)
QA	claude	allow	Bash(git commit *)
QA	claude	allow	Bash(git push)
QA	claude	allow	Bash(git push origin *)
QA	claude	allow	Bash(git mv *)
QA	claude	allow	Bash(git rm *)
QA	claude	allow	Bash(gh issue view *)
QA	claude	allow	Bash(gh pr view *)
QA	claude	allow	Bash(gh pr diff *)
QA	claude	allow	Bash(gh pr checks *)
QA	claude	allow	Bash(./check)
QA	claude	allow	Bash(./check *)
QA	claude	allow	Bash(bash test/*)
QA	claude	allow	Bash(shellcheck *)
QA	claude	allow	Bash(git fetch origin)
QA	claude	allow	Bash(git merge origin/main)
QA	claude	allow	Bash(git merge origin/release/*)
QA	claude	allow	Bash(shasum *)
QA	claude	deny	Bash(gh api)
QA	claude	deny	Bash(gh api *)
QA	claude	deny	Bash(gh issue create *)
QA	claude	deny	Bash(gh issue edit *)
QA	claude	deny	Bash(gh issue comment *)
QA	claude	deny	Bash(gh issue close *)
QA	claude	deny	Bash(gh issue reopen *)
QA	claude	deny	Bash(gh issue delete *)
QA	claude	deny	Bash(gh pr create *)
QA	claude	deny	Bash(gh pr edit *)
QA	claude	deny	Bash(gh pr comment *)
QA	claude	deny	Bash(gh pr review *)
QA	claude	deny	Bash(gh pr merge *)
QA	claude	deny	Bash(gh pr close *)
QA	claude	deny	Bash(gh pr reopen *)
QA	claude	deny	Bash(gh pr ready *)
QA	claude	deny	Bash(gh pr checkout *)
QA	claude	deny	Bash(gh release *)
QA	claude	deny	Bash(gh repo *)
QA	claude	deny	Bash(gh label *)
QA	claude	deny	Bash(gh workflow *)
QA	claude	deny	Bash(gh run *)
QA	claude	deny	Bash(gh secret *)
QA	claude	deny	Bash(gh variable *)
QA	claude	deny	Bash(gh auth *)
QA	claude	deny	Bash(gh gist *)
QA	claude	deny	Bash(gh project *)
QA	claude	deny	Bash(git push --force *)
QA	claude	deny	Bash(git push -f *)
QA	claude	deny	Bash(git push --force-with-lease *)
QA	claude	deny	Bash(git push --delete *)
QA	claude	deny	Bash(git push --mirror *)
QA	claude	deny	Bash(git merge * *)
QA	claude	deny	WebFetch
QA	claude	deny	WebSearch
QA	codex	flag	--ephemeral
Developer	claude	mode	dontAsk
Developer	claude	allow	Read
Developer	claude	allow	Glob
Developer	claude	allow	Grep
Developer	claude	allow	Edit
Developer	claude	allow	Write
Developer	claude	allow	Bash({SDG}/skills/pre-merge-review/model-record-emit.sh *)
Developer	claude	allow	Bash(git status)
Developer	claude	allow	Bash(git status *)
Developer	claude	allow	Bash(git diff)
Developer	claude	allow	Bash(git diff *)
Developer	claude	allow	Bash(git log)
Developer	claude	allow	Bash(git log *)
Developer	claude	allow	Bash(git show *)
Developer	claude	allow	Bash(git rev-parse *)
Developer	claude	allow	Bash(git ls-files *)
Developer	claude	allow	Bash(git merge-base *)
Developer	claude	allow	Bash(git blame *)
Developer	claude	allow	Bash(git grep *)
Developer	claude	allow	Bash(git branch --show-current)
Developer	claude	allow	Bash(git add *)
Developer	claude	allow	Bash(git commit *)
Developer	claude	allow	Bash(git push)
Developer	claude	allow	Bash(git push origin *)
Developer	claude	allow	Bash(git mv *)
Developer	claude	allow	Bash(git rm *)
Developer	claude	allow	Bash(gh issue view *)
Developer	claude	allow	Bash(gh pr view *)
Developer	claude	allow	Bash(gh pr diff *)
Developer	claude	allow	Bash(gh pr checks *)
Developer	claude	allow	Bash(./check)
Developer	claude	allow	Bash(./check *)
Developer	claude	allow	Bash(bash test/*)
Developer	claude	allow	Bash(shellcheck *)
Developer	claude	allow	Bash(git fetch origin)
Developer	claude	allow	Bash(git merge origin/main)
Developer	claude	allow	Bash(git merge origin/release/*)
Developer	claude	deny	Bash(gh api)
Developer	claude	deny	Bash(gh api *)
Developer	claude	deny	Bash(gh issue create *)
Developer	claude	deny	Bash(gh issue edit *)
Developer	claude	deny	Bash(gh issue comment *)
Developer	claude	deny	Bash(gh issue close *)
Developer	claude	deny	Bash(gh issue reopen *)
Developer	claude	deny	Bash(gh issue delete *)
Developer	claude	deny	Bash(gh pr create *)
Developer	claude	deny	Bash(gh pr edit *)
Developer	claude	deny	Bash(gh pr comment *)
Developer	claude	deny	Bash(gh pr review *)
Developer	claude	deny	Bash(gh pr merge *)
Developer	claude	deny	Bash(gh pr close *)
Developer	claude	deny	Bash(gh pr reopen *)
Developer	claude	deny	Bash(gh pr ready *)
Developer	claude	deny	Bash(gh pr checkout *)
Developer	claude	deny	Bash(gh release *)
Developer	claude	deny	Bash(gh repo *)
Developer	claude	deny	Bash(gh label *)
Developer	claude	deny	Bash(gh workflow *)
Developer	claude	deny	Bash(gh run *)
Developer	claude	deny	Bash(gh secret *)
Developer	claude	deny	Bash(gh variable *)
Developer	claude	deny	Bash(gh auth *)
Developer	claude	deny	Bash(gh gist *)
Developer	claude	deny	Bash(gh project *)
Developer	claude	deny	Bash(git push --force *)
Developer	claude	deny	Bash(git push -f *)
Developer	claude	deny	Bash(git push --force-with-lease *)
Developer	claude	deny	Bash(git push --delete *)
Developer	claude	deny	Bash(git push --mirror *)
Developer	claude	deny	Bash(git merge * *)
Developer	claude	deny	WebFetch
Developer	claude	deny	WebSearch
Developer	codex	flag	--ephemeral
Reviewer	claude	mode	dontAsk
Reviewer	claude	allow	Read
Reviewer	claude	allow	Glob
Reviewer	claude	allow	Grep
Reviewer	claude	allow	Bash({SDG}/skills/pre-merge-review/model-record-emit.sh *)
Reviewer	claude	allow	Bash({SDG}/skills/pre-merge-review/finding-carryforward-gate.sh *)
Reviewer	claude	allow	Bash(git status)
Reviewer	claude	allow	Bash(git status *)
Reviewer	claude	allow	Bash(git diff)
Reviewer	claude	allow	Bash(git diff *)
Reviewer	claude	allow	Bash(git log)
Reviewer	claude	allow	Bash(git log *)
Reviewer	claude	allow	Bash(git show *)
Reviewer	claude	allow	Bash(git rev-parse *)
Reviewer	claude	allow	Bash(git ls-files *)
Reviewer	claude	allow	Bash(git merge-base *)
Reviewer	claude	allow	Bash(git blame *)
Reviewer	claude	allow	Bash(git grep *)
Reviewer	claude	allow	Bash(git branch --show-current)
Reviewer	claude	allow	Bash(gh issue view *)
Reviewer	claude	allow	Bash(gh pr view *)
Reviewer	claude	allow	Bash(gh pr diff *)
Reviewer	claude	allow	Bash(gh pr checks *)
Reviewer	claude	allow	Bash(./check)
Reviewer	claude	allow	Bash(./check *)
Reviewer	claude	allow	Bash(bash test/*)
Reviewer	claude	allow	Bash(shellcheck *)
Reviewer	claude	allow	Skill(security-review)
Reviewer	claude	deny	Bash(gh api)
Reviewer	claude	deny	Bash(gh api *)
Reviewer	claude	deny	Bash(gh issue create *)
Reviewer	claude	deny	Bash(gh issue edit *)
Reviewer	claude	deny	Bash(gh issue comment *)
Reviewer	claude	deny	Bash(gh issue close *)
Reviewer	claude	deny	Bash(gh issue reopen *)
Reviewer	claude	deny	Bash(gh issue delete *)
Reviewer	claude	deny	Bash(gh pr create *)
Reviewer	claude	deny	Bash(gh pr edit *)
Reviewer	claude	deny	Bash(gh pr comment *)
Reviewer	claude	deny	Bash(gh pr review *)
Reviewer	claude	deny	Bash(gh pr merge *)
Reviewer	claude	deny	Bash(gh pr close *)
Reviewer	claude	deny	Bash(gh pr reopen *)
Reviewer	claude	deny	Bash(gh pr ready *)
Reviewer	claude	deny	Bash(gh pr checkout *)
Reviewer	claude	deny	Bash(gh release *)
Reviewer	claude	deny	Bash(gh repo *)
Reviewer	claude	deny	Bash(gh label *)
Reviewer	claude	deny	Bash(gh workflow *)
Reviewer	claude	deny	Bash(gh run *)
Reviewer	claude	deny	Bash(gh secret *)
Reviewer	claude	deny	Bash(gh variable *)
Reviewer	claude	deny	Bash(gh auth *)
Reviewer	claude	deny	Bash(gh gist *)
Reviewer	claude	deny	Bash(gh project *)
Reviewer	claude	deny	Bash(git push --force *)
Reviewer	claude	deny	Bash(git push -f *)
Reviewer	claude	deny	Bash(git push --force-with-lease *)
Reviewer	claude	deny	Bash(git push --delete *)
Reviewer	claude	deny	Bash(git push --mirror *)
Reviewer	claude	deny	WebFetch
Reviewer	claude	deny	WebSearch
Reviewer	claude	deny	Edit
Reviewer	claude	deny	Write
Reviewer	claude	deny	NotebookEdit
Reviewer	claude	deny	Bash(git add *)
Reviewer	claude	deny	Bash(git commit *)
Reviewer	claude	deny	Bash(git push)
Reviewer	claude	deny	Bash(git push *)
Reviewer	codex	flag	--ephemeral
```
<!-- END process-profiles -->

## Hand-off to #640 and #513

No session text tells the Orchestrator to use the wrapper: the session-start
budget has no room without editing the stamped `ORCHESTRATOR.md`. Until #640
carries the launch rule, TiesL asks for routed launches in his own words, and a
launch without the wrapper runs unrouted and unmetered, as before. The text
handed to #640:

> Process-model-routing yes: start every process-delegated Claude or Codex stage
> as `"$SPEC_DRIVEN_GUARDRAILS_DIR/route-child.sh" <claude|codex> -- <command>`;
> exit 3 or 4 is a halt to report, never a cue to launch without the wrapper.

#640's launch rules and #513 W3's launcher call the wrapper and reimplement no
part of it. If #640 puts that text into a stamped file, #640 needs a behavior
run.

## Disclosed risk

Before this change, Codex role children ran through the proxy in compress mode,
and Claude sessions did too while a user settings file pointed at the proxy. Some
of them may have worked on contract text that was cut, and cut text stays cut for
the rest of a conversation. Whether that changed any role's decision cannot be
established from the metadata SDG may read; this change does not remediate it.
After this change the same holds for a Codex child under a `no` answer whose
user's own Codex config routes it through the proxy: it still runs there
compressed.

## Live check

`test/behavior/model-routing-smoke.md` is the acceptance-time smoke test through
the real proxy (AC12). It records a PASS on 2026-11-19 against Caveman 4.1.0
(`bin-v4.1.0`); a later run is recorded in the same file, and `./check` and CI
never run it.
