#!/usr/bin/env bash
# S2 — `check` fails on invalid JSON in the hook configuration.
# Covers: F1

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

repo="$(sandbox_copy_repo)"

# Given: session-hooks.json with a missing comma.
cat > "$repo/settings/session-hooks.json" <<'JSON'
{
  "hooks": {
    "SessionStart": []
  }
  "attribution": {
    "commit": ""
  }
}
JSON

# When: ./check runs.
output="$("$TEST_REPO_ROOT/check" --no-tests "$repo" 2>&1)"
status=$?

# Then: exit != 0, with a message that names the file.
if [ "$status" -eq 0 ]; then
  fail "S2 — check succeeded on invalid JSON"
fi
assert_contains "S2" "session-hooks.json" "$output"

# And: this also happens when shellcheck is not installed. The PATH holds
# links to everything in /usr/bin and /bin except shellcheck (Linux has it in
# /usr/bin), so jq and python3 stay. CHECK_SKIP_SHELLCHECK is unset for this
# arm: the suite sets it, and `check` would then take the skip branch and
# never look for shellcheck.
nosc="$SANDBOX/nosc-bin"
mkdir -p "$nosc"
ln -s /usr/bin/* "$nosc/"
# Names already linked from /usr/bin (all of /bin on a merged-/usr Linux) are
# refused by ln; that is expected.
ln -s /bin/* "$nosc/" 2>/dev/null
rm -f "$nosc/shellcheck"
output_without_sc="$(env -u CHECK_SKIP_SHELLCHECK PATH="$nosc" "$TEST_REPO_ROOT/check" --no-tests "$repo" 2>&1)"
status_without_sc=$?

if [ "$status_without_sc" -eq 0 ]; then
  fail "S2 — check succeeded on invalid JSON when shellcheck was missing"
fi
assert_contains "S2 (without shellcheck)" "session-hooks.json" "$output_without_sc"
assert_contains "S2 (without shellcheck: the missing-linter branch ran)" "shellcheck not installed" "$output_without_sc"

# And: if both jq and python3 are missing, check cannot verify the file. It
# must not report "fine" in that case - a green result without a check is
# exactly the silent degradation this repo pays for most dearly.
minbin="$(minimal_path_without_validators)"
output_without_validator="$(PATH="$minbin" "$TEST_REPO_ROOT/check" --no-tests "$repo" 2>&1)"
status_without_validator=$?

if [ "$status_without_validator" -eq 0 ]; then
  fail "S2 — check reported 'fine' while it could not validate the JSON"
fi
assert_contains "S2 (no validator)" "session-hooks.json" "$output_without_validator"

test_done
