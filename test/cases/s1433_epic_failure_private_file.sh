#!/usr/bin/env bash
# S1433 — The dropped text of a failed epic worker goes to a private file, only when a folder is set; #1219, A174.
# Covers: F66
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=test/fixtures/pipeline-371-helpers.sh
. "$TEST_REPO_ROOT/test/fixtures/pipeline-371-helpers.sh"

# The A52 PATH seam of epic-651-helpers.sh (the same project, adoption row and fake gh), with its own driver.
sandbox_create
trap sandbox_destroy EXIT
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
PATH="$bin:$PATH" python3 "$TEST_REPO_ROOT/test/fixtures/epic-error-1219.py" 1433 "$TEST_REPO_ROOT" "$SANDBOX"
