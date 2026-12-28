#!/usr/bin/env bash
# #1187 (A158 Decision 2): the sandbox of the A52 PATH seam for test/fixtures/hung-arm-1187.py, the same project,
# adoption row and fake gh as epic_651_run in epic-651-helpers.sh.
# shellcheck source-path=SCRIPTDIR
# shellcheck source=test/fixtures/pipeline-371-helpers.sh
. "$TEST_REPO_ROOT/test/fixtures/pipeline-371-helpers.sh"
hung_arm_1187_run() {
  sandbox_create
  trap sandbox_destroy EXIT
  local project bin
  export EPIC_PYTHON
  EPIC_PYTHON="$(command -v python3)"
  project="$(fresh_project project)"
  write_adoption "$project/WORKFLOW-ADOPTION.md" process-multi-agent-roles yes
  bin="$SANDBOX/bin"
  mkdir -p "$bin"
  cat > "$bin/gh" <<'GH'
#!/usr/bin/env bash
exec "$EPIC_PYTHON" "$TEST_REPO_ROOT/test/fixtures/epic-651.py" serve "$@"
GH
  chmod +x "$bin/gh"
  PATH="$bin:$PATH" python3 "$TEST_REPO_ROOT/test/fixtures/hung-arm-1187.py" "$1" "$TEST_REPO_ROOT" "$SANDBOX"
}
