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
  --add-dir <canonical clone .git>
```

Only the clone's `.git` directory is granted, through exactly one `--add-dir`
for its canonical path. A linked worktree is refused. The launch rejects
caller options that change these permissions or undo the temporary-root
exclusions, Git metadata redirections, and hooks paths that escape the clone.
An in-clone hooks path is allowed so a pre-commit hook can run during a local
commit.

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

The network stays blocked by the role's execution policy. The role rules
forbid push and `gh`; neither is denied at command level. The launch adds no
network permission. With F75 enabled, `route-child.sh` handles the existing
loopback proxy route separately from this Git grant.

An adopter using its own launch command can copy the grant: resolve its own
isolated clone's `.git` directory immediately before launch and add only that
path with `--add-dir`, alongside `workspace-write` and approval `never`.
Adopters who copy the grant also copy `--ignore-rules` and both
`sandbox_workspace_write.exclude_slash_tmp=true` and
`sandbox_workspace_write.exclude_tmpdir_env_var=true`, and set `TMPDIR` to a
private directory inside the granted `.git`.
