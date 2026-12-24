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
  -c 'mcp_servers={}' \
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
- the subcommand words `resume`, `fork`, `review` and `help` before a lone
  `--`; a prompt that is only such a word goes after `--`.

`-c`/`--config` is an allowlist: the caller may set only `model`,
`model_reasoning_effort`, `model_reasoning_summary`, `model_verbosity` and
`project_doc_max_bytes`. F75's selection keys (`profile`, `profiles`,
`model_provider`, `model_providers`, `openai_base_url`, `chatgpt_base_url`)
pass to `route-child.sh`, which refuses them with exit 4. Any other key is
refused. A Codex upgrade re-runs this classification before the version pin
moves.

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
network, web search and MCP servers off itself. The settings
`sandbox_workspace_write.network_access=false`, `web_search="disabled"` and
`mcp_servers={}` override the user's `config.toml`, and the caller cannot set
them back, because none of those keys is on the `-c` allowlist and `--search`
is refused. That Codex honours the three values, and that `mcp_servers={}`
empties the table instead of merging with it, is what the live protocol checks
(`test/behavior/codex-role-commit-live.md`). The role rules forbid push and
`gh`; neither is denied at command level. With F75 enabled, `route-child.sh`
handles the existing loopback proxy route separately from this Git grant.

The launch removes `GH_TOKEN`, `GITHUB_TOKEN`, `GH_ENTERPRISE_TOKEN`,
`GITHUB_ENTERPRISE_TOKEN`, `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and
`CLAUDE_CODE_OAUTH_TOKEN` from the child's environment; the launcher's own
environment and its callers' are unchanged. `OPENAI_API_KEY` and
`CODEX_API_KEY` stay, because they may be Codex's own login, and
`SSH_AUTH_SOCK` stays for commit signing. This holds for every Codex role
child.

An adopter using its own launch command can copy the grant: resolve its own
isolated clone's `.git` directory immediately before launch and add only that
path with `--add-dir`, alongside `workspace-write` and approval `never`.
Adopters who copy the grant also copy `--ignore-rules` and both
`sandbox_workspace_write.exclude_slash_tmp=true` and
`sandbox_workspace_write.exclude_tmpdir_env_var=true`, and set `TMPDIR` to a
private directory inside the granted `.git`. They also copy the three network
settings above, remove the same credential variables from the child, treat the
role clone as untrusted after the run and use the fetch-out below.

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
