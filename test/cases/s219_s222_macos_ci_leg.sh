#!/usr/bin/env bash
# S219, S222 — The three-share macOS CI leg lives in its own workflow file, pinned whole,
# and the Linux job in ci.yml is as it was (#422, slice V1 of #411, A35c D1-D3,
# AC1).
# Covers: F43
#
# S219 does not parse YAML (A35c D2, hardened by A35d). Two rules, in order.
# D1, byte alphabet: `.github/workflows/macos.yml` may hold only LF (0x0A) and
# printable ASCII (0x20-0x7E); `LC_ALL=C grep -an '[^ -~]'` finding anything
# is red. That makes grep's idea of a line the same as YAML's (a CR, NEL or LS
# cannot hide a key inside a "comment"), and it excludes tab, CR, form feed,
# NUL, a BOM and every non-ASCII byte. D2, header-only comments: only the
# leading run of blank and full-line-comment lines (the header, before
# `name:`) is stripped, with
# `LC_ALL=C awk 'started || !/^[[:space:]]*(#|$)/ { started = 1; print }'`;
# from `name: CI macOS` to the end the file must be byte-identical to the
# block below, so a comment or blank line after `name:` is red (it could sit
# inside an open `run: |` block). Header comment edits are green. Changing
# the pinned block is a deliberate spec change that also edits TEST-SCENARIOS
# S219. The workflow verifies platform identity in every shard before the
# suite; S229 checks again inside its assigned suite shard.
# CI_MACOS_YML_UNDER_TEST points S219 at a scratch candidate, CI_YML_UNDER_TEST
# points S222 at one (mutation proofs).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../ci-workflow-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../ci-workflow-lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# POSIX sed l may fold on BSD or GNU. Its logical records end in $, while
# folded pieces end in backslash; join those pieces before limiting records.
s219_unfolded_bytes() {
  LC_ALL=C sed -n l | LC_ALL=C awk '/\\$/ { sub(/\\$/, ""); printf "%s", $0; next } { print }'
}

# --- S219: the whole of macos.yml is the pinned block -----------------------
macos_yml="${CI_MACOS_YML_UNDER_TEST:-$TEST_REPO_ROOT/.github/workflows/macos.yml}"
# File kind first (A35d-2): -L before -f (-f follows links), before any read.
if [ -L "$macos_yml" ] || { [ -e "$macos_yml" ] && [ ! -f "$macos_yml" ]; }; then
  fail "S219 — $macos_yml is not a regular file (symlink, directory, FIFO or device): GitHub reads the committed regular blob"
elif [ ! -f "$macos_yml" ]; then
  fail "S219 — $macos_yml does not exist: the macOS leg must live in its own workflow file"
else
  # Committed mode, only on the real file (the seam points at scratch copies).
  if [ -z "${CI_MACOS_YML_UNDER_TEST:-}" ]; then
    macos_mode="$(git -C "$TEST_REPO_ROOT" ls-files -s -- .github/workflows/macos.yml | cut -d' ' -f1)"
    [ "$macos_mode" = "100644" ] || fail "S219 — committed mode of macos.yml is '$macos_mode', not 100644"
  fi
  cat > "$SANDBOX/expected.yml" <<'PINNED'
name: CI macOS
on:
  pull_request:
  push:
    branches: [main]
jobs:
  macos:
    runs-on: macos-latest
    strategy:
      fail-fast: false
      matrix:
        shard: [0, 1, 2]
    permissions:
      contents: read
    env:
      LANG: en_US.UTF-8
      LC_ALL: en_US.UTF-8
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0
      - name: Platform tools first on PATH
        run: |
          echo "/bin" >> "$GITHUB_PATH"
          echo "/usr/bin" >> "$GITHUB_PATH"
      - name: Install mawk (S153 only)
        run: brew install mawk
      - name: Verify platform identity
        run: /bin/bash test/platform-identity.sh
      - name: Full test suite (bash 3.2)
        env:
          TEST_SHARD: ${{ matrix.shard }}
          TEST_TIMINGS_OUT: ${{ runner.temp }}/macos-timings-shard-${{ matrix.shard }}.tsv
        run: /bin/bash test/run.sh
      - name: Upload case timings
        if: ${{ !cancelled() }}
        continue-on-error: true
        timeout-minutes: 5
        uses: actions/upload-artifact@v4
        with:
          name: macos-timings-shard-${{ matrix.shard }}
          path: ${{ runner.temp }}/macos-timings-shard-${{ matrix.shard }}.tsv
          retention-days: 30
          overwrite: true
PINNED
  # D1: byte alphabet, checked on the raw file before anything else.
  bad_lines="$(LC_ALL=C grep -an '[^ -~]' "$macos_yml" | LC_ALL=C cut -d: -f1 | head -3)"
  if [ -n "$bad_lines" ]; then
    shown=""
    for n in $bad_lines; do
      shown="$shown line $n: $(LC_ALL=C sed -n "${n}p" "$macos_yml" | s219_unfolded_bytes)"
    done
    fail "S219 — $macos_yml has bytes outside LF and printable ASCII (first offending lines through unfolded sed -n l):$shown"
  else
    # D2: strip the leading header only; everything from the first
    # non-comment line on is compared byte for byte.
    LC_ALL=C awk 'started || !/^[[:space:]]*(#|$)/ { started = 1; print }' "$macos_yml" > "$SANDBOX/actual.yml"
    if ! cmp -s "$SANDBOX/expected.yml" "$SANDBOX/actual.yml"; then
      fail "S219 — from the first non-comment line on, $macos_yml is not the pinned block (comments and blank lines are allowed only in the header before name:; diff, expected then actual): $(diff "$SANDBOX/expected.yml" "$SANDBOX/actual.yml" | s219_unfolded_bytes | head -20 | tr '\n' '~')"
    fi
  fi
fi

# --- S219 file-kind arms (A35d-2): the candidate must be a regular file -----
# `-f` follows links, so a symlink to a byte-identical pinned copy passes D1
# and D2 unless the guard tests `-L` first. Each arm runs this same case in a
# child process with the seam pointed at a scratch candidate; the child skips
# this block (S219_ARMS_INNER) so there is no recursion. The guard's message
# must say "not a regular file". A watchdog kills a child that hangs (a guard
# that reads a FIFO before testing its kind).
if [ -z "${S219_ARMS_INNER:-}" ] && [ -f "$SANDBOX/expected.yml" ]; then
  arm_self="${BASH_SOURCE[0]}"
  arm_dir="$SANDBOX/arms"
  mkdir -p "$arm_dir"
  cp "$SANDBOX/expected.yml" "$arm_dir/pinned-copy.yml"

  # Prints the child's combined output, then "rc=<n>" (rc=124 on a hang).
  s219_run_child() {
    local out="$arm_dir/child.out" pid wd rc
    : > "$out"
    S219_ARMS_INNER=1 CI_MACOS_YML_UNDER_TEST="$1" /bin/bash "$arm_self" > "$out" 2>&1 &
    pid=$!
    ( sleep 30; kill "$pid" 2>/dev/null ) > /dev/null 2>&1 &
    wd=$!
    wait "$pid" 2> /dev/null
    rc=$?
    kill "$wd" 2> /dev/null
    wait "$wd" 2> /dev/null
    [ "$rc" -gt 128 ] && rc=124
    cat "$out"
    echo "rc=$rc"
  }

  # arm <label> <candidate path>: red (non-zero, "not a regular file").
  s219_arm_red() {
    local res
    res="$(s219_run_child "$2")"
    case "$res" in
      *"rc=0") fail "S219 arm '$1' — a $1 as the candidate was accepted (rc=0); the guard must test -L first, then ! -f, and say 'not a regular file'" ;;
      *"rc=124") fail "S219 arm '$1' — the case hung on a $1 (the kind check must come before any read)" ;;
      *"not a regular file"*) ;;
      *) fail "S219 arm '$1' — red, but without the message 'not a regular file' (a $1 must be refused for its kind, not by an incidental check): $(printf '%s' "$res" | LC_ALL=C sed -n l | head -5 | tr '\n' '~')" ;;
    esac
  }

  ln -s "$arm_dir/pinned-copy.yml" "$arm_dir/link-identical.yml"
  s219_arm_red "symlink to a byte-identical pinned copy" "$arm_dir/link-identical.yml"

  ln -s "$arm_dir/no-such-target.yml" "$arm_dir/link-dangling.yml"
  s219_arm_red "dangling symlink" "$arm_dir/link-dangling.yml"

  mkdir "$arm_dir/dir-candidate.yml"
  s219_arm_red "directory" "$arm_dir/dir-candidate.yml"

  if mkfifo "$arm_dir/fifo-candidate.yml" 2> /dev/null; then
    s219_arm_red "FIFO" "$arm_dir/fifo-candidate.yml"
  else
    echo "    note: S219 FIFO arm skipped (mkfifo unavailable here)" >&2
  fi

  # The unchanged regular file stays green.
  res="$(s219_run_child "$arm_dir/pinned-copy.yml")"
  case "$res" in
    *"not a regular file"*) fail "S219 arm 'regular file' — the guard refused an ordinary regular file" ;;
    *"rc=0") ;;
    *) fail "S219 arm 'regular file' — an unchanged regular pinned copy was red: $(printf '%s' "$res" | LC_ALL=C sed -n l | head -5 | tr '\n' '~')" ;;
  esac

  # These candidates start from the green pinned copy. Each mutation must
  # fail D2 for its own workflow bytes, independently of the real workflow.
  s219_pinned_mutant_red() {
    local res
    res="$(s219_run_child "$2")"
    case "$res" in
      *"rc=0") fail "S219 mutant '$1' — changed workflow was accepted" ;;
      *"not the pinned block"*) ;;
      *) fail "S219 mutant '$1' — red for a reason other than the pinned block: $(printf '%s' "$res" | LC_ALL=C sed -n l | head -5 | tr '\n' '~')" ;;
    esac
  }

  awk '$0 == "      - name: Verify platform identity" { skip = 1; next }
       skip && $0 == "        run: /bin/bash test/platform-identity.sh" { skip = 0; next }
       { print }' "$arm_dir/pinned-copy.yml" > "$arm_dir/identity-removed.yml"
  s219_pinned_mutant_red "identity step removed" "$arm_dir/identity-removed.yml"

  awk '$0 == "      - name: Verify platform identity" { skip = 1; next }
       skip && $0 == "        run: /bin/bash test/platform-identity.sh" { skip = 0; next }
       { print }
       END { print "      - name: Verify platform identity";
             print "        run: /bin/bash test/platform-identity.sh" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/identity-after-suite.yml"
  s219_pinned_mutant_red "identity step after suite" "$arm_dir/identity-after-suite.yml"

  awk '{ print }
       $0 == "        run: /bin/bash test/platform-identity.sh" {
         print "        continue-on-error: true" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/identity-continue-on-error.yml"
  s219_pinned_mutant_red "identity step continue-on-error" "$arm_dir/identity-continue-on-error.yml"

  # #885: only the timing upload may fail without failing the job.
  awk '{ print }
       $0 == "        run: /bin/bash test/run.sh" {
         print "        continue-on-error: true" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/suite-continue-on-error.yml"
  s219_pinned_mutant_red "suite step continue-on-error" "$arm_dir/suite-continue-on-error.yml"

  # D856-2: the pin allows exactly `fail-fast: false` on the matrix strategy
  # (before `matrix:`) and no other new key.
  awk '$0 == "      fail-fast: false" { next } { print }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/fail-fast-removed.yml"
  s219_pinned_mutant_red "fail-fast removed" "$arm_dir/fail-fast-removed.yml"

  awk '$0 == "      fail-fast: false" { print "      fail-fast: true"; next } { print }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/fail-fast-true.yml"
  s219_pinned_mutant_red "fail-fast true" "$arm_dir/fail-fast-true.yml"

  awk '$0 == "      fail-fast: false" { next }
       { print }
       $0 == "        shard: [0, 1, 2]" { print "      fail-fast: false" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/fail-fast-after-matrix.yml"
  s219_pinned_mutant_red "fail-fast after matrix" "$arm_dir/fail-fast-after-matrix.yml"

  awk '{ print } $0 == "      fail-fast: false" { print "      max-parallel: 1" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/strategy-max-parallel.yml"
  s219_pinned_mutant_red "strategy max-parallel added" "$arm_dir/strategy-max-parallel.yml"

  awk '{ print } $0 == "    runs-on: macos-latest" { print "    continue-on-error: true" }' \
    "$arm_dir/pinned-copy.yml" > "$arm_dir/job-continue-on-error.yml"
  s219_pinned_mutant_red "job continue-on-error added" "$arm_dir/job-continue-on-error.yml"
fi

# --- S222: regression, the Linux job is as it was, and ci.yml has no macOS job
yml="$(ci_yml_path)"
[ -f "$yml" ] || { fail "S222 — $yml is missing"; test_done; }

if [ "$(ci_job_count ubuntu-latest)" != "1" ]; then
  fail "S222 — expected exactly one job with runs-on: ubuntu-latest, found $(ci_job_count ubuntu-latest)"
fi
if [ "$(grep -v '^[[:space:]]*#' "$yml" | grep -ci 'macos' || true)" != "0" ]; then
  fail "S222 — ci.yml mentions macos on a non-comment line: the macOS leg lives in macos.yml (A35c D1, A35d)"
fi
lin="$(ci_job_block ubuntu-latest)"
case "$lin" in
  *"- run: ./check"*) ;;
  *) fail "S222 — the Linux job no longer runs ./check" ;;
esac
# The gitleaks step moved to the reusable secret-scan.yml (A56 addendum 9 §2,
# #1035); ci.yml must still call it. S146 checks the scan itself.
yml_body="$(grep -v '^[[:space:]]*#' "$yml")"
if ! grep -qE '^[[:space:]]*uses:[[:space:]]*\./\.github/workflows/secret-scan\.yml[[:space:]]*$' <<< "$yml_body"; then
  fail "S222 — ci.yml no longer calls ./.github/workflows/secret-scan.yml (the gitleaks scan moved there)"
fi
case "$lin" in
  *"check-pr-issue-link.sh"*"check-main-via-pr.sh"*) ;;
  *) fail "S222 — the Linux job lost its PR-link or main-via-PR step" ;;
esac
case "$lin" in
  *"fetch-depth: 0"*) ;;
  *) fail "S222 — the Linux job lost fetch-depth: 0" ;;
esac
case "$lin" in
  *"issues: read"*"pull-requests: read"*|*"pull-requests: read"*"issues: read"*) ;;
  *) fail "S222 — the Linux job lost its issues:read / pull-requests:read permissions" ;;
esac

test_done
