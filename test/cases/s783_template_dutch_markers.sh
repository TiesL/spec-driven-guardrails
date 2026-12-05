#!/usr/bin/env bash
# S783 — check-no-dutch.sh scans every file under templates/ with a
# templates-scoped marker list, `Dekt:` exempt (#758 AC3).
# Covers: F13
#
# The global list is lowercase and case-sensitive, and skips .yml; the
# capitalized words that reach adopted projects through templates/ need
# their own pass, applied only there, so this repo's own PRD.md keeps its
# legitimate `Standaard` lines.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

script="$TEST_REPO_ROOT/check-no-dutch.sh"
[ -x "$script" ] || { fail "S783 — check-no-dutch.sh is missing or not executable"; test_done; }

# Given: the second list and its one-entry allowlist, as named variables.
list_line="$(grep -E '^template_markers=' "$script")"
[ -n "$list_line" ] || fail "S783 — no template_markers variable in check-no-dutch.sh"
for word in Standaard ARCHITECTUUR Dekt ADOPTIE Wijziging Antwoord Toelichting; do
  case " $(printf '%s' "$list_line" | tr -d "'\"" | sed 's/^template_markers=//') " in
    *" $word "*) : ;;
    *) fail "S783 — template_markers lacks '$word'" ;;
  esac
done
allow_line="$(grep -E '^template_allowed=' "$script")"
[ "$allow_line" = "template_allowed='Dekt:'" ] \
  || fail "S783 — the allowlist is not exactly one entry, Dekt: (got: $allow_line)"

# When/Then: the real repo is clean, templates/ included.
output="$("$script" "$TEST_REPO_ROOT" 2>&1)"; status=$?
[ "$status" -eq 0 ] || fail "S783 — the real repo's templates/ carry a marker: $output"

sandbox_create
trap sandbox_destroy EXIT

# Falsifiers, each on its own sandbox copy.
repo="$(sandbox_copy_repo a)"
echo "Standaard" >> "$repo/templates/CONTEXT.md"
out="$("$repo/check-no-dutch.sh" "$repo" 2>&1)" && fail "S783 — 'Standaard' in templates/CONTEXT.md passed"
assert_contains "S783 — the file is named" "templates/CONTEXT.md" "$out"
assert_contains "S783 — the word is named" "Standaard" "$out"

repo="$(sandbox_copy_repo b)"
echo "# Dekt field" >> "$repo/templates/ci.yml"
out="$("$repo/check-no-dutch.sh" "$repo" 2>&1)" && fail "S783 — 'Dekt field' in templates/ci.yml passed (.yml not scanned, or allowlist too wide)"
assert_contains "S783 — the .yml file is named" "templates/ci.yml" "$out"

repo="$(sandbox_copy_repo c)"
echo "# Dekt:" >> "$repo/templates/ci.yml"
out="$("$repo/check-no-dutch.sh" "$repo" 2>&1)" || fail "S783 — 'Dekt:' alone in templates/ci.yml was reported: $out"

repo="$(sandbox_copy_repo d)"
echo "Standaard" >> "$repo/README.md"
out="$("$repo/check-no-dutch.sh" "$repo" 2>&1)" || fail "S783 — 'Standaard' in the root README.md was reported: $out"

# And: ./check fails on such a hit through its existing step 3c.
repo="$(sandbox_copy_repo e)"
echo "Standaard" >> "$repo/templates/CONTEXT.md"
out="$("$repo/check" --no-tests "$repo" 2>&1)" && fail "S783 — ./check passed with 'Standaard' in templates/CONTEXT.md"
assert_contains "S783 — ./check reports it through check-no-dutch" "templates/CONTEXT.md" "$out"

test_done
