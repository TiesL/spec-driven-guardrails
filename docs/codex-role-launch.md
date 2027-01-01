# Codex role launch from an isolated clone

Run the launch from the top level of the role's isolated clone:

```sh
"$SPEC_DRIVEN_GUARDRAILS_DIR/codex-role-launch.sh" -- codex exec --ephemeral "<role prompt>"
```

`codex-role-launch.sh -- codex exec` inserts this set once, directly after
`exec` and before the caller's arguments:

```sh
-s workspace-write -c 'approval_policy="never"' --ignore-rules \
  -c 'sandbox_workspace_write.exclude_slash_tmp=true' \
  -c 'sandbox_workspace_write.exclude_tmpdir_env_var=true' \
  -c 'sandbox_workspace_write.network_access=false' \
  -c 'web_search="disabled"' \
  -c 'features.apps=false' \
  -c 'features.plugins=false' \
  --add-dir <canonical clone .git>
```

Only the clone's `.git` directory is granted, through exactly one `--add-dir`
for its canonical path. A linked worktree is refused. The launch rejects
caller options that change these permissions or undo the temporary-root
exclusions, Git metadata redirections, and hooks paths that escape the clone.
An in-clone hooks path is allowed so a pre-commit hook can run during a local
commit.

The grant is not contained to the run: the role can write `.git/config` or
`.git/hooks` entries that git executes later, when an unsandboxed process runs
git in the same clone (for example `core.fsmonitor` on a plain `git status`,
or a planted `pre-push` hook). After a Codex run the role clone is therefore
untrusted for any unsandboxed git use. Work leaves it only by the fetch-out
below, and the launch's integrity check reports tampering it can see.

Refused caller options (codex-cli 0.166.0), each in every form, before routing
or Codex starts:

- never `--dangerously-bypass-approvals-and-sandbox` or its alias `--yolo`:
  they remove the sandbox;
- `--approve-for-me` and its alias `--not-so-yolo`, which replace approval
  `never` with automatic review;
- `--dangerously-bypass-hook-trust`, `--enable` and `--disable`;
- `-s`/`--sandbox`, `-a`/`--ask-for-approval`, `--full-auto`, `--add-dir`,
  `-C`/`--cd` and `--worktree`;
- `--search`, also as `--search=...`, which turns web search on;
- `--profile`, `-p` (also attached, as `-px`), `--oss`, `--local-provider` and
  `--ignore-user-config`, each also in its `=` form: they select a Codex
  profile or provider, or skip the user config;
- the subcommand words `resume`, `fork`, `review` and `help` before a lone
  `--`; a prompt that is only such a word goes after `--`.

`-c`/`--config` is an allowlist: the caller may set only `model`,
`model_reasoning_effort`, `model_reasoning_summary`, `model_verbosity` and
`project_doc_max_bytes`. Any other key is refused. A Codex upgrade re-runs this
classification before the version pin moves.

The launcher itself refuses the selection keys `model_provider`,
`model_providers`, `profile`, `profiles`, `openai_base_url` and
`chatgpt_base_url`, with or without sub-keys such as `profiles.x.web_search`,
and the selection options above: it exits 2 and starts no child, whatever the
project answers about model routing. `route-child.sh` checks nothing without
that answer, so the refusal does not rest on it.

## Codex's own files

Codex loads `${CODEX_HOME:-$HOME/.codex}/.env` over the environment it
inherits, and `shell_environment_policy.set` in a `config.toml` sets variables
in the role's shell commands, so either could give a removed token variable
back. The launcher checks these files in every routing form and under every
adoption answer, before `route-child.sh` runs.

The launcher refuses to start a child when a line of
`${CODEX_HOME:-$HOME/.codex}/.env` sets one of the seven removed variables, with
any value, empty included; an `export` form, Unicode white space and one leading
byte-order mark count.

It starts no child when `shell_environment_policy.set` holds one of the seven,
at top level or in any `profiles.<name>` table, in any TOML form, in
`${CODEX_HOME:-$HOME/.codex}/config.toml` or in the clone's
`.codex/config.toml`.

A file among these three that exists and cannot be read or parsed also starts
no child. A missing file is fine. The refusal exits 2 and names the file and
the variable, never a value. So a token name in your own Codex `.env` or
`config.toml` stops every Codex role launch until you remove it.

A Codex role also starts without MCP servers, and `-c` cannot take one away:
it merges with the configured table and removes nothing. So the launcher
refuses to start a child when `${CODEX_HOME:-$HOME/.codex}/config.toml` or the
clone's `.codex/config.toml` configures an MCP server. Any `mcp_servers` entry
other than an empty table counts, at top level or in any `profiles.<name>`
table, in any TOML form, a disabled server included. The refusal exits 2,
starts with `codex-role-launch: mcp-servers: <file>` and says that a dedicated
Codex home without MCP servers is needed ([The role home](#the-role-home)).

It also refuses to start a child, with `codex-role-launch: feature-switch: <file>`,
when a profile could turn apps or plugins back on, or a `connectors` setting
could: in those two files, `features.apps`, `features.plugins` or
`features.connectors` in any `profiles.<name>` table, or `features.connectors`
at top level, has a value other than `false`. A top-level `apps = true` or
`plugins = true` under `[features]` starts: the launch's switches override it.
Neither message prints a server name or a value from the file.

`--ignore-rules` stops Codex from loading exec-policy `.rules` files. An
exec-policy allow rule runs a matching command outside the sandbox, so a user
rule for `git commit` or `git push` would bypass the grant and the network
block.

The two `exclude_*` keys mean `/tmp` and `$TMPDIR` are not writable roots.
Role clones live under `/tmp`, so without them a role could write into a
sibling clone. Temporary files still work: the launch points `TMPDIR` at
`.git/codex-role-tmp` inside the clone (created with mode 700, inside the
existing grant). A symlinked or non-directory `codex-role-tmp` is refused. The
launch never deletes `codex-role-tmp`; it is removed with the clone when the
orchestrator removes the clone.

The network stays blocked: the launch adds no network permission and turns the
network, web search, apps (the account's connectors) and plugins off itself.
The settings `sandbox_workspace_write.network_access=false`,
`web_search="disabled"`, `features.apps=false` and `features.plugins=false`
override the user's `config.toml`, and the caller cannot set them back, because
none of those keys is on the `-c` allowlist and `--search`, `--enable` and
`--disable` are refused. That Codex honours the four values is what the live
protocol checks (`test/behavior/codex-role-commit-live.md`). The role rules
forbid push and `gh`; neither is denied at command level. With F75 enabled,
`route-child.sh` handles the existing loopback proxy route separately from this
Git grant.

Those settings and the refusals are not the only way a tool can reach the
child. The launcher itself refuses neither plugins nor agent files: it switches
the plugins feature off, and the format and effect of an agent file are not
established offline, so a guessed refusal would look like protection without
being it. No step of the live protocol shows what a plugin or an agent file
would add. For plugins the evidence is the plugins switch in
`codex features list` and the inventory of offered tools. For agent files it is
only that the role home, which the inventory uses, and the inventory's clone
have none. For connectors it is the switches and the inventory;
`connector linked` may be `unknown`, and a PASS then does not show that the
account had a connector linked. The live check shows one installed Codex
version, one account and the sources it names. A connector linked later, or a
source added by a later version, is not detected. Codex's version and linked
services (connectors, plugins, agent files) stay as they were from this check
to the end of the run.

For the manifest approver of #1035 two more rules hold, which no code checks.
Before the approver is launched, the login in the approver's Codex home is
recent. From the approver's launch until `merge-risk-run approve` has run, no
other Codex session uses that home. Both guard against a renewed or replaced
login: `approve` scans the approver's report for the values the login holds
then.

The launch removes `GH_TOKEN`, `GITHUB_TOKEN`, `GH_ENTERPRISE_TOKEN`,
`GITHUB_ENTERPRISE_TOKEN`, `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and
`CLAUDE_CODE_OAUTH_TOKEN` from the child's environment; the launcher's own
environment and its callers' are unchanged. `OPENAI_API_KEY` and
`CODEX_API_KEY` stay, because they may be Codex's own login, and
`SSH_AUTH_SOCK` stays for commit signing. This holds for every Codex role
child.

The removal and the file checks do not close every route, and the maintainer
accepted what stays open (Decision 207 of #1035). The launcher does not stop a
shell startup file or an unread managed layer from adding a variable to the
role's shell. That covers shell startup files, a login shell or Codex's shell
snapshot, and the managed Codex layers (`/etc/codex`, MDM, cloud and
requirements configuration), which it does not read. The live check looks for
the seven names on the run host only, and it covers the trial run of #1035
only, so for ordinary Codex roles this gap stays open.

An adopter using its own launch command can copy the grant: resolve its own
isolated clone's `.git` directory immediately before launch and add only that
path with `--add-dir`, alongside `workspace-write` and approval `never`.
Adopters who copy the grant also copy `--ignore-rules` and both
`sandbox_workspace_write.exclude_slash_tmp=true` and
`sandbox_workspace_write.exclude_tmpdir_env_var=true`, and set `TMPDIR` to a
private directory inside the granted `.git`. They also copy the two network
settings above and the two feature switches, remove the same credential
variables from the child, treat the role clone as untrusted after the run and
use the fetch-out below. An adopter also checks the same files before launch and
starts no child when a `.env` sets one of the seven names, when a
`shell_environment_policy.set` in either `config.toml` holds one, when such a
file cannot be read or parsed, or when either `config.toml` has what the
`mcp-servers` or `feature-switch` refusal names, and refuses the same selection
options and keys.

## The role home

Codex roles use a dedicated Codex home without MCP servers,
`$HOME/.codex-sdg-roles`. Your own `~/.codex` stays as it is: nothing is copied
from it, and no script of this repository creates, fills or changes either
home. Make the role home once:

```sh
mkdir -m 700 "$HOME/.codex-sdg-roles" &&
cat >"$HOME/.codex-sdg-roles/config.toml" <<'TOML'
cli_auth_credentials_store = "file"
web_search = "disabled"

[features]
apps = false
plugins = false
TOML
```

`mkdir` fails on an existing directory, so the block never overwrites one. Then
log in, once:

```sh
CODEX_HOME="$HOME/.codex-sdg-roles" codex login
```

Put the same value in front of `role-process.sh launch --runtime codex` or
`codex-role-launch.sh`:

```sh
CODEX_HOME="$HOME/.codex-sdg-roles" \
  "$SPEC_DRIVEN_GUARDRAILS_DIR/codex-role-launch.sh" -- codex exec --ephemeral "<role prompt>"
```

The manifest approver of #1035 is launched with the same home, and
`merge-risk-run` `fetch` and `approve` run with it too:
`CODEX_HOME="$HOME/.codex-sdg-roles"` goes in front of each. `approve` refuses
`approver-home-mismatch` when the approver was launched with another home. The
rule above holds for this shared home: from the approver's launch until
`approve` has run, no other Codex session uses it.

- The file store is needed: `approve` reads `auth.json`, and it always refuses
  a login in the keychain.
- This home names no Caveman provider. In a project that answers
  `process-model-routing` yes, launch with the route off
  (`SDG_MODEL_ROUTE=off`), or add the provider tables to this home.
- Until the home exists, a launch from a home with MCP servers is refused.
  Nothing goes around that: do not edit `~/.codex`, copy its login, make a
  temporary home or start `codex` directly.

## Integrity check after the run

The launch runs `route-child.sh` as a child, forwards `INT`, `TERM` and `HUP`
to it and waits. Before the launch it records, by reading files only, the
bytes of `.git/config`, whether `.git/config.worktree`, `.git/commondir` and
`.git/worktrees` exist, and every `.git/hooks` entry's name, type, link target
and content hash (read through a link). After the child exits it compares
them again without running git. Without a difference it exits with the
child's own status (`128+n` when the child died by signal `n`). On any
difference it exits 97 and prints one `codex-role-launch: drift: <path>` line
on stderr per changed path; it changes nothing, and drift wins over the
child's status. A child that itself exits 97 prints no `drift:` line.

The check detects and does not contain: a background process the role left
can still write after it, and surfaces outside the recorded set are not seen.
The fetch-out rule below is the containment.

## After the run: fetch-out

One clone per launch: create a fresh clone for every Codex launch and never
launch again into a used one. Run no git, and no tool that runs git (an IDE or
a shell prompt integration), inside the role clone after the launch. From a
trusted clone, fetch the role's branch into a remote-tracking ref, without
checking it out:

```sh
git fetch file://<role-clone> refs/heads/<wip-branch>:refs/remotes/codex-role/<wip-branch>
git push origin <sha>:refs/heads/<wip-branch>
```

`<sha>` is the commit the role reported; it must equal the fetched
`refs/remotes/codex-role/<wip-branch>`. The push runs from the trusted clone
with that explicit SHA; nothing is pushed from the role clone. Then remove the
role clone with `rm -rf`.

When the launch exits 97 with `drift:` lines, remove the role clone with
`rm -rf` without fetching from it. Report it as a security event, and do not
launch again into that clone.

The rule is procedural: a human, IDE or shell-prompt git that enters the role
clone still runs what was planted. Tracked content the role wrote (scripts,
`.gitattributes`, in-repository hook sources) runs when a later stage executes
it; that is the normal review risk of any role output.
