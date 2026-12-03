# Codex role launch from an isolated clone

Run the launch from the top level of the role's isolated clone:

```sh
"$SPEC_DRIVEN_GUARDRAILS_DIR/codex-role-launch.sh" -- codex exec --ephemeral "<role prompt>"
```

`codex-role-launch.sh -- codex exec` adds `-s workspace-write`, approval
`never`, and exactly one `--add-dir` for the clone's canonical `.git` directory.
Only the clone's `.git` directory is granted. A linked worktree is refused.
The launch rejects caller options that change these permissions, Git metadata
redirections, and hooks paths that escape the clone. An in-clone hooks path is
allowed so a pre-commit hook can run during a local commit.

The network stays blocked by the role's execution policy. The role rules
forbid push and `gh`; neither is denied at command level. The launch adds no
network permission. With F75 enabled, `route-child.sh` handles the existing
loopback proxy route separately from this Git grant.

An adopter using its own launch command can copy the grant: resolve its own
isolated clone's `.git` directory immediately before launch and add only that
path with `--add-dir`, alongside `workspace-write` and approval `never`.
