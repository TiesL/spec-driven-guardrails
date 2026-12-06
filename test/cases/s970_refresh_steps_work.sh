#!/usr/bin/env bash
# S970 — the refresh steps for the scaffolded check-traceability.sh exist and work on an adopted project (#760 AC6)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Seam: a freshly adopted project whose scaffolded copy carries a sentinel
# local edit and mode 644 (the "pre-#760 copy"), the documented steps run as
# written, and the header of the template (it travels with the copy).
# Falsifiers: after the steps the copy differs from the template, is not
# executable, still holds the local edit, or misses the AC1 fixture; the
# steps omit diff-first, chmod +x or the loss of local edits.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

template="$TEST_REPO_ROOT/templates/check-traceability.sh"
[ -r "$template" ] || { fail "S970 — templates/check-traceability.sh is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# The AC1 fixture: F2 is uncovered under a punctuated heading.
ac1() {
  printf '### F1 — a\n### F2: b\n' > "$1/PRD.md"
  printf '### S1 — x\n**Covers:** F1\n' > "$1/TEST-SCENARIOS.md"
}

stale_project() {
  local p; p="$(fresh_project "$1")"
  adopt "$p"
  printf '# LOCAL EDIT SENTINEL\n' >> "$p/check-traceability.sh"
  chmod 644 "$p/check-traceability.sh"
  echo "$p"
}

# Steps 1-3: diff, copy, chmod.
p="$(stale_project copy)"
ac1 "$p"
(cd "$p" && diff -u "$template" check-traceability.sh) >"$SANDBOX/d.out" 2>&1; rc=$?
[ "$rc" -eq 1 ] || fail "S970 — step 1 (diff -u) exit $rc, expected 1 for a locally edited copy"
grep -q 'LOCAL EDIT SENTINEL' "$SANDBOX/d.out" || fail "S970 — step 1 did not show the local edit"
(cd "$p" && cp "$template" check-traceability.sh && chmod +x check-traceability.sh) || fail "S970 — step 2 failed"
cmp -s "$template" "$p/check-traceability.sh" || fail "S970 — after cp the copy differs from the template"
[ -x "$p/check-traceability.sh" ] || fail "S970 — after chmod +x the copy is not executable"
grep -q 'LOCAL EDIT SENTINEL' "$p/check-traceability.sh" && fail "S970 — the local edit survived the refresh"
out="$(cd "$p" && ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail "S970 — the refreshed copy missed the AC1 fixture (exit 0): $out"
assert_contains "S970 — the refreshed copy names F2" "F2 has no scenario covering it" "$out"

# The alternative: remove the copy and re-run adopt.sh.
p="$(stale_project rerun)"
ac1 "$p"
rm "$p/check-traceability.sh"
adopt "$p"
cmp -s "$template" "$p/check-traceability.sh" || fail "S970 — after rm and adopt.sh the copy differs from the template"
[ -x "$p/check-traceability.sh" ] || fail "S970 — after rm and adopt.sh the copy is not executable"
out="$(cd "$p" && ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail "S970 — the re-adopted copy missed the AC1 fixture: $out"

# The steps travel with the file: its header comment states them.
header="$(sed -n '1,/^set -/p' "$template" | tr 'A-Z' 'a-z' | tr '\n' ' ' | tr -s ' ')"
for needle in 'refresh' 'diff' 'chmod +x' 'local edit'; do
  case "$header" in *"$needle"*) : ;; *) fail "S970 — the template header does not mention '$needle'" ;; esac
done

test_done "S970"
