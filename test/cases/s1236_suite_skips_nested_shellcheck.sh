#!/usr/bin/env bash
# S1236 — test/run.sh skips the nested shellcheck for its cases, whoever starts the suite.
# Covers: F80
#
# Issue #1130, AC1 (A123). Seam: the real `test/run.sh` and the real `check`
# copied into a sandbox project with one probe case, the suite started the way
# the local macOS evidence run starts it (`env -i`, A84, S878). The probe runs
# `check --no-tests` on a copy of the project and neither sets nor unsets
# CHECK_SKIP_SHELLCHECK. A recording fake `shellcheck` is first on PATH, so no
# real shellcheck runs.
#
# `env -i` is essential: this case runs under a suite that may itself export
# the variable, which would let it pass without test/run.sh doing anything.
#
# Falsifiers: test/run.sh not exporting the variable to its cases; a `${VAR-1}`
# form that hands a caller's empty value on to them; a fake that the nested
# check could never reach (the control arm).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

proj="$SANDBOX/proj"
copy="$SANDBOX/copy"
calls="$SANDBOX/shellcheck_calls"
nested="$SANDBOX/nested.out"
mkdir -p "$proj/test/cases" "$proj/settings" "$SANDBOX/bin" "$SANDBOX/suitehome"
cp "$TEST_REPO_ROOT/check" "$proj/check"
cp "$TEST_REPO_ROOT/test/run.sh" "$proj/test/run.sh"
# run.sh sources this file (A143 amendment 4); guarded so the copy holds before the file exists.
[ ! -f "$TEST_REPO_ROOT/test/remove-tree.sh" ] || cp "$TEST_REPO_ROOT/test/remove-tree.sh" "$proj/test/remove-tree.sh"
echo '{}' > "$proj/settings/session-hooks.json"

cat > "$proj/test/cases/a_probe.sh" <<PROBE
#!/usr/bin/env bash
rm -rf "$copy"
cp -R "$proj" "$copy" || exit 1
"$copy/check" --no-tests > "$nested" 2>&1
PROBE

cat > "$SANDBOX/bin/shellcheck" <<FAKE
#!/usr/bin/env bash
echo "\${!#}" >> "$calls"
exit 0
FAKE
chmod +x "$proj/check" "$proj/test/run.sh" "$SANDBOX/bin/shellcheck"

# The evidence run's kind of environment: nothing inherited from this shell.
clean_env() {
  env -i HOME="$SANDBOX/suitehome" PATH="$SANDBOX/bin:/usr/bin:/bin:/usr/sbin:/sbin" \
    LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 "$@"
}

# suite_arm <label> [assignment...]: one suite run from the project root.
suite_arm() {
  local label="$1" out status
  shift
  rm -f "$calls" "$nested"
  out="$(cd "$proj" && clean_env "$@" /bin/bash test/run.sh 2>&1)"
  status=$?
  [ "$status" -eq 0 ] || fail "$label: test/run.sh exited $status: $out"
  assert_contains "$label: the probe case ran and passed" "Tests: 1 passed." "$out"
  grep -q '^check: shellcheck skipped' "$nested" 2>/dev/null \
    || fail "$label: the nested check did not print 'check: shellcheck skipped', it printed: $(grep '^check: shellcheck' "$nested" 2>/dev/null)"
  [ ! -e "$calls" ] \
    || fail "$label: the nested check called shellcheck $(wc -l < "$calls" | tr -d ' ') time(s)"
}

# AC1: the caller sets nothing.
suite_arm "S1236 (variable not set by the caller)"

# A123: unconditional, so an empty value from the caller does not reach a case.
suite_arm "S1236 (caller's value is empty)" CHECK_SKIP_SHELLCHECK=

# Control: the same nested check outside test/run.sh, variable unset, does
# reach the fake. Without this, "no call" above would prove nothing.
rm -f "$calls" "$nested"
clean_env /bin/bash "$proj/test/cases/a_probe.sh"
status=$?
[ "$status" -eq 0 ] || fail "S1236 (control): the nested check exited $status: $(cat "$nested" 2>/dev/null)"
grep -qx 'check: shellcheck' "$nested" 2>/dev/null \
  || fail "S1236 (control): outside the suite the nested check did not run its shellcheck step"
[ -s "$calls" ] || fail "S1236 (control): outside the suite the fake shellcheck was not called"

test_done
