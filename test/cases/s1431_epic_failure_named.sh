#!/usr/bin/env bash
# S1431 — A failed epic worker is named by its step and how it ended, and today's cause lines stay; #1219, A174.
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
PATH="$bin:$PATH" python3 "$TEST_REPO_ROOT/test/fixtures/epic-error-1219.py" 1431 "$TEST_REPO_ROOT" "$SANDBOX"
