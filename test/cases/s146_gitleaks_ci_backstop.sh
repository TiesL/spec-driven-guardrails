#!/usr/bin/env bash
# S146 — A gitleaks scan runs in CI too, independent of hooks/pre-push
# (#264) — the pre-push hook is bypassable with --no-verify, this isn't.
# This repo's ci.yml reaches it through secret-scan.yml (#1035); the
# template keeps the step inline.
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

check_gitleaks_step() {
  local path="$1" label="$2"
  [ -f "$path" ] || { fail "S146 — $path is missing"; return; }

  local step
  step="$(grep -A12 "name: Secret scan (gitleaks)" "$path")"
  [ -n "$step" ] || fail "S146 — $label has no 'Secret scan (gitleaks)' step"

  case "$step" in
    *"gitleaks git"*) ;;
    *) fail "S146 — $label's gitleaks step does not call gitleaks git" ;;
  esac

  # Unconditional (#264's own decision): no `if:` gate on this step tying
  # it to event type, branch, or repo visibility.
  case "$step" in
    *"if:"*) fail "S146 — $label's gitleaks step is conditional, expected unconditional" ;;
  esac

  # Full history, not the default shallow clone — a shallow clone would
  # only ever let gitleaks see the tip commit.
  grep -qE 'fetch-depth:\s*0' "$path" \
    || fail "S146 — $label's checkout step is missing fetch-depth: 0"
}

# This repo's own CI reaches the scan through the reusable secret-scan.yml
# (A56 addendum 9 §2: the step moved there unchanged; #1035). Comment lines
# are dropped first, so a commented-out call or trigger cannot pass.
# CI_YML_UNDER_TEST and SECRET_SCAN_YML_UNDER_TEST point the case at scratch
# candidates (mutation and patch proofs), as CI_YML_UNDER_TEST does for S222.
ci="${CI_YML_UNDER_TEST:-$TEST_REPO_ROOT/.github/workflows/ci.yml}"
scan="${SECRET_SCAN_YML_UNDER_TEST:-$TEST_REPO_ROOT/.github/workflows/secret-scan.yml}"
if [ ! -f "$ci" ]; then
  fail "S146 — $ci is missing"
else
  # The ci.yml job whose block holds the call (a job starts at a two-space key).
  call_job="$(grep -v '^[[:space:]]*#' "$ci" | awk '
    function flush() { if (buf ~ /\n[ \t]*uses:[ \t]*\.\/\.github\/workflows\/secret-scan\.yml[ \t]*(\n|$)/) printf "%s", buf; buf = "" }
    /^[A-Za-z]/ { flush(); next }
    /^  [A-Za-z0-9_-]+:[ \t]*$/ { flush() }
    { buf = buf $0 "\n" }
    END { flush() }')"
  if [ -z "$call_job" ]; then
    fail "S146 — this repo's ci.yml has no job calling ./.github/workflows/secret-scan.yml on a non-comment uses: line"
  else
    case "$call_job" in
      *"if:"*) fail "S146 — this repo's ci.yml calls secret-scan.yml conditionally, expected unconditional" ;;
    esac
  fi
fi
if [ -f "$scan" ]; then
  scan_body="$(grep -v '^[[:space:]]*#' "$scan")"
  grep -q 'workflow_call' <<< "$scan_body" \
    || fail "S146 — secret-scan.yml has no workflow_call trigger, so ci.yml cannot call it"
  if grep -qE '^[[:space:]]*(- )?if:' <<< "$scan_body"; then
    fail "S146 — secret-scan.yml holds an if: line, expected an unconditional scan"
  fi
fi
check_gitleaks_step "$scan" "this repo's own CI (secret-scan.yml)"
check_gitleaks_step "$TEST_REPO_ROOT/templates/ci.yml" "the ci.yml template"

test_done
