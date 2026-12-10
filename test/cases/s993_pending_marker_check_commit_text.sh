#!/usr/bin/env bash
# S993 — write-spec states the check-commit path as a project change, naming this repository's files by content (#902 AC3)
# Covers: F13
#
# Seam: the installed skills/write-spec/SKILL.md (whitespace-normalized text,
# test/fixtures/pending-902-facts.py). Falsifiers: the section does not say that
# check-commit is not scaffolded and has no template, that the adopter creates
# or edits it and the project's own check must accept and forward the flag, that
# this repository's check-commit and the two places in check are the reference
# (named by content, no line number), that the flag follows --no-tests directly
# and is the first argument forwarded, that check-commit must be executable, or
# what a project without check-commit gets (the marker is only a note). Each
# fact that holds is also killed and must then be reported missing. The line
# numbers of the issue, check:33-38 and check:97-99, are recorded below as text
# with a SHA-256 each, taken from 530f1bd; no command reads that commit (#991).
# Recorded text that is wrong must be reported, by its content and by its digest.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"

missing="$(python3 -I "$facts" "$ws" ac3)" || fail "S993 — the pending-marker section of write-spec was not found"
[ -z "$missing" ] || fail "S993 — write-spec does not state: $(printf '%s' "$missing" | tr '\n' ' ')"

# The reference places are where the issue says, at 530f1bd (full SHA
# 530f1bd644f0c9a6a9bd12b8d158d2c25c78da3f), and carry the content the skill
# names (so a skill that names them by content stays true). They are recorded
# here as text, not read from git: 530f1bd is a commit of the release branch,
# so a squash of the release PR leaves it reachable from no ref, and a git
# lookup of it would turn this case red on main (#991). To re-pin, print each
# excerpt with `git show <ref>:check | sed -n 33,38p` (and 97,99p), paste it
# into its heredoc and replace its SHA-256 (the same output piped to sha256_of).
sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d' ' -f1; }
top_sha256=b643be5325491a500dabb15c3e8bd4df6a55111e24bda0743594f0f872b5618b
fwd_sha256=67618a7b551e3020c673728cf700f649bcfa32357cc6ebd9a52cc905ac06c679
IFS= read -r -d '' top <<'EOF'
allow_pending=0
if [ "${1:-}" = "--no-tests" ]; then
  run_tests=0
  shift
  if [ "${1:-}" = "--allow-pending" ]; then
    allow_pending=1
EOF
IFS= read -r -d '' fwd <<'EOF'
  if [ "$allow_pending" = 1 ]; then
    "$target/check-traceability.sh" --allow-pending "$target" >"$validator_dir/traceability" 2>&1 &
  else
EOF
[ "$(printf '%s' "$top" | sha256_of)" = "$top_sha256" ] \
  || fail "S993 — the recorded check:33-38 text differs from its SHA-256 (taken at 530f1bd)"
[ "$(printf '%s' "$fwd" | sha256_of)" = "$fwd_sha256" ] \
  || fail "S993 — the recorded check:97-99 text differs from its SHA-256 (taken at 530f1bd)"

# Prints one line per place whose text does not carry the content the skill names.
reference_problems() {
  local t="$1" f="$2"
  case "$t" in *'--allow-pending'*'allow_pending=1'*) ;; *) echo "check:33-38 at 530f1bd is not the --no-tests --allow-pending branch" ;; esac
  # shellcheck disable=SC2016  # literal text of the forwarding call
  case "$f" in *'check-traceability.sh" --allow-pending "$target"'*) ;; *) echo "check:97-99 at 530f1bd is not the forwarding call" ;; esac
}
problems="$(reference_problems "$top" "$fwd")"
[ -z "$problems" ] || fail "S993 — $(printf '%s' "$problems" | tr '\n' ' ')"

# Controls: recorded text that is wrong is still reported, by its content (the
# place named in $2 is the one reported) and by its digest (no longer recorded).
control() {
  local name="$1" place="$2" t="$3" f="$4" got
  if [ "$t$f" = "$top$fwd" ]; then
    fail "S993 control — '$name' left the recorded text unchanged"
    return
  fi
  got="$(reference_problems "$t" "$f")"
  case "$got" in *"$place"*) ;; *) fail "S993 control — '$name' was not reported at $place (got '$got')" ;; esac
  if [ "$(printf '%s' "$t" | sha256_of)" = "$top_sha256" ] && [ "$(printf '%s' "$f" | sha256_of)" = "$fwd_sha256" ]; then
    fail "S993 control — '$name' still has the recorded SHA-256 values"
  fi
}
control "flag renamed in the branch" "check:33-38" "${top/--allow-pending/--allow-pendinx}" "$fwd"
control "flag never set in the branch" "check:33-38" "${top/allow_pending=1/allow_pending=0}" "$fwd"
control "branch text missing" "check:33-38" "" "$fwd"
control "flag dropped from the forwarding call" "check:97-99" "$top" "${fwd/ --allow-pending/}"
control "forwarding text missing" "check:97-99" "$top" ""

case "$(cat "$TEST_REPO_ROOT/check-commit")" in *'--no-tests --allow-pending'*) ;; *) fail "S993 — this repository's check-commit no longer runs check --no-tests --allow-pending" ;; esac

hyg="$(python3 -I "$facts" "$ws" hygiene)"
[ -z "$hyg" ] || fail "S993 — the section carries a line number or a spec ID: $(printf '%s' "$hyg" | tr '\n' ' ')"

for name in k-not-scaffolded k-no-template k-forward-call k-flag-order k-first-argument k-executable k-no-check-commit-note; do
  case " $missing " in *"$name"*) continue ;; esac
  killed="$(python3 -I "$facts" "$ws" ac3 --kill "$name")"
  case "$killed" in *"$name"*) ;; *) fail "S993 — killing '$name' did not turn the check red" ;; esac
done
test_done
