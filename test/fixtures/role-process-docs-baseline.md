# Baseline of the statements about role-process.sh (a fixture, not the real page)

Each paragraph below is one required statement; a case deletes one at a time.

`role-process.sh` has four verbs: `launch`, `wait`, `resume` and `post`.

The `launch` verb requires `--effort <label>` (low, medium, high, xhigh or max), passes it to the child as `--effort` for Claude and as `-c model_reasoning_effort=<label>` for Codex, and gives the role's marker command `--launch-effort <label>`.

The run directory is local only: it is never committed and never posted, and it holds child transcripts.

The Module runs children metered and uncut, with their text passed through.

The Module makes no savings claim.

The Orchestrator is not yet told to use the Module by any session text.

To start a Codex orchestrator direct, pass `-c model_provider="openai"` when you run it.

A Codex launch exports its inputs/ files with read-only gh calls before the child starts.

A Codex launch goes through `codex-role-launch.sh`, never straight to the wrapper.

The launch is described in `docs/codex-role-launch.md`.

Each Codex launch gets a fresh `--no-local` clone of the invoking branch in its own run directory.

That clone is untrusted for git after the run, so nothing runs git in it.

After the run the Module fetches the role's branch into `refs/remotes/codex-role` of the invoking clone.

The orchestrator pushes the explicit SHA from a trusted clone and removes the clone itself.

On drift (exit 97) the orchestrator removes the clone without fetching it and reports a security event.

The Codex role commits itself, through the hooks installed in its clone.

A Codex run is never resumed: A87 and D860-3 forbid it.

A Codex orchestrator under workspace-write cannot create the run directory, because its own .git is read-only.

The Claude profile prevents accidents and is not a security boundary.

Claude merges the allow rules of the project's settings file with the profile, so the effective list can be merged wider.

A child can run a script it wrote, so the profile cannot stop a hostile child.

Claude children run in `dontAsk` mode with explicit Edit and Write allows, so the profile is the whole grant.

Every Claude child gets `--setting-sources project`, so it loads only the project's settings file, the `--settings` value and managed settings.

User-level deny rules and user hooks no longer apply to a role child.

The user's `CLAUDE.md` and `~/.claude/rules` do not reach a role child, so the brief must carry anything the role has to follow.

The launcher needs a Claude Code version that accepts `--setting-sources`; an older one fails the run.

A variable named under `env` in the user's settings file or in `.claude/settings.local.json` is removed from a Claude role child's environment, even when the launching session already holds it.

Such an `env` value, for example an API key, a provider switch, a proxy or an extra `PATH` entry, belongs in the shell profile or the project's `.claude/settings.json` instead.

If one of those settings files exists but is not JSON, is not an object or has an `env` that is not an object, the run fails closed as `failed reason=exit` and no child starts.

The Claude Reviewer may call the `security-review` skill.

`code-review` already runs without a row.

A Codex Reviewer gets neither skill.

A project skill named `security-review` replaces the built-in one and gains the `Bash` it declares.

Only the deny rows limit it, so outward commands such as `curl` are not denied.

Nothing mechanical blocks `code-review ultra`, a billed cloud review that uploads the code.

Each skill review costs more tokens.

The grant is a stopgap for Claude only; better security testing belongs to #748.

<!-- BEGIN process-profiles -->
```
Product	claude	mode	dontAsk
```
<!-- END process-profiles -->

```
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" launch --runtime claude --model <model> --effort <label> --target issue:<n> <prompt-file>
```
