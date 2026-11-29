# Baseline of the statements about role-process.sh (a fixture, not the real page)

Each paragraph below is one required statement; a case deletes one at a time.

`role-process.sh` has four verbs: `launch`, `wait`, `resume` and `post`.

The run directory is local only: it is never committed and never posted, and it holds child transcripts.

The Module runs children metered and uncut, with their text passed through.

The Module makes no savings claim.

The Orchestrator is not yet told to use the Module by any session text.

To start a Codex orchestrator direct, pass `-c model_provider="openai"` when you run it.

A Codex launch exports its inputs/ files with read-only gh calls before the child starts.

Two Codex behaviors depend on a probe: whether resume works and whether a child can commit.

The Claude profile prevents accidents and is not a security boundary.

Claude merges the allow rules of the user's and the project's settings files, so the effective list can be merged wider.

A child can run a script it wrote, so the profile cannot stop a hostile child.

Claude children run in `dontAsk` mode with explicit Edit and Write allows, so the profile is the whole grant.

<!-- BEGIN process-profiles -->
```
Product	claude	mode	dontAsk
```
<!-- END process-profiles -->

```
"$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" launch --runtime claude --model <model> --target issue:<n> <prompt-file>
```
