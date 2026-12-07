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
# numbers of the issue are pinned to 530f1bd below: check:33-38 and check:97-99.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"

missing="$(python3 -I "$facts" "$ws" ac3)" || fail "S993 — the pending-marker section of write-spec was not found"
[ -z "$missing" ] || fail "S993 — write-spec does not state: $(printf '%s' "$missing" | tr '\n' ' ')"

# The reference places exist where the issue says, at 530f1bd, and carry the
# content the skill names (so a skill that names them by content stays true).
base=530f1bd644f0c9a6a9bd12b8d158d2c25c78da3f
top="$(git -C "$TEST_REPO_ROOT" show "$base:check" 2>/dev/null | sed -n 33,38p)"
fwd="$(git -C "$TEST_REPO_ROOT" show "$base:check" 2>/dev/null | sed -n 97,99p)"
case "$top" in *'--allow-pending'*'allow_pending=1'*) ;; *) fail "S993 — check:33-38 at 530f1bd is not the --no-tests --allow-pending branch" ;; esac
case "$fwd" in *'check-traceability.sh" --allow-pending "$target"'*) ;; *) fail "S993 — check:97-99 at 530f1bd is not the forwarding call" ;; esac
case "$(cat "$TEST_REPO_ROOT/check-commit")" in *'--no-tests --allow-pending'*) ;; *) fail "S993 — this repository's check-commit no longer runs check --no-tests --allow-pending" ;; esac

hyg="$(python3 -I "$facts" "$ws" hygiene)"
[ -z "$hyg" ] || fail "S993 — the section carries a line number or a spec ID: $(printf '%s' "$hyg" | tr '\n' ' ')"

for name in k-not-scaffolded k-no-template k-forward-call k-flag-order k-first-argument k-executable k-no-check-commit-note; do
  case " $missing " in *"$name"*) continue ;; esac
  killed="$(python3 -I "$facts" "$ws" ac3 --kill "$name")"
  case "$killed" in *"$name"*) ;; *) fail "S993 — killing '$name' did not turn the check red" ;; esac
done
test_done
