#!/usr/bin/env bash
# S192 — the old same-model-exception attribute survives only as history,
# legacy or an ignored attribute; no live text relies on it.
# Covers: F39, F88
#
# Issue #392, R1/R6, AC5; amended by #699 (A97 addendum 6, section 11). #392
# retired "a different Review model is required"; #699 brings that rule back
# as the strict-and-different Review comparison (F88), so the arm that refused
# every live "different model" requirement retires here. Its positive form is
# checked as a statement by S986. What stays is #392's history arm. Seam: the
# repo's documents and scripts, read as text. Markdown: a unit (paragraph,
# list item or table row) that mentions same-model-exception must also say it
# is history, legacy or ignored (#392, reversed, history, legacy, superseded,
# replaced, no longer, retired, ignored). Scripts: same-model-exception may
# appear in comments only (neither script parses it any more) and the file
# must call it legacy/ignored. Excluded: prep/, CHANGES-ARCHIEF.md,
# CHANGELOG.md (history), test fixtures and test cases (they exercise the
# legacy attribute on purpose; their behaviour is S189/S190/S130/S150).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

root="$TEST_REPO_ROOT"
req='same-model-exception'
allow='#392|legacy|history|historical|reversed|superseded|replaced|no longer|retired|ignored|^[[:space:]]*(-[[:space:]]*)?falsifiers:'

# unit scan: a unit is a paragraph, a list item (a line starting with "- " or
# "* ", plus its wrapped continuation lines) or a table row; prints
# "<file>: <start of unit>" for each offender. Units this small keep a
# "#392" in one CHANGES.md field from excusing leftover old text in another.
scan() {
  awk -v req="$req" -v allow="$allow" '
    function flush(   t, p) {
      if (unit == "") return
      t = tolower(unit)
      if (t ~ req && t !~ allow) {
        p = unit; gsub(/\n/, " ", p)
        print FILENAME ": " substr(p, 1, 110)
      }
      unit = ""
    }
    /^[[:space:]]*$/ { flush(); next }
    /^[[:space:]]*([-*][[:space:]]|\||#)/ { flush() }
    { unit = unit $0 "\n" }
    END { flush() }
  ' "$1"
}

# Paired controls cross the same document scan Seam, including a live use
# outside any scenario section. An unrelated falsifier cannot excuse it.
control="$(mktemp "${TMPDIR:-/tmp}/s192.XXXXXX")"
trap 'rm -f "$control"' EXIT
printf '%s\n' 'Falsifiers: honour a same-model-exception' > "$control"
[ -z "$(scan "$control")" ] || fail "S192 — negative falsifier is not a live use"
printf '%s\n' '# Review policy' 'A Review on the same model records a same-model-exception.' '' 'Falsifiers: honour a same-model-exception' > "$control"
assert_contains "S192 — a live use remains detectable outside scenarios" 'records a same-model-exception.' "$(scan "$control")"
printf '%s\n' '## S999' '- A Review on the same model records a same-model-exception.' > "$control"
assert_contains "S192 — a scenario live use remains detectable" 'records a same-model-exception.' "$(scan "$control")"
printf '%s\n' '`same-model-exception` stays ignored.' > "$control"
[ -z "$(scan "$control")" ] || fail "S192 — a unit that calls the attribute ignored is history, not a live use"
# #699: a live different-model requirement is no longer an offender here
printf '%s\n' 'Review must use a different model.' > "$control"
[ -z "$(scan "$control")" ] || fail "S192 — #699 makes a different Review model live again; this scan must not refuse it"

files="$(find "$root" -name '*.md' \
  -not -path '*/.git/*' -not -path '*/prep/*' -not -path '*/test/*' \
  -not -name 'CHANGES-ARCHIEF.md' -not -name 'CHANGELOG.md' | sort)"
[ -n "$files" ] || fail "S192 — found no markdown files to scan"

while IFS= read -r f; do
  [ -n "$f" ] || continue
  off="$(scan "$f")"
  [ -z "$off" ] || fail "S192/AC5 — live text relies on same-model-exception (a unit with no history/legacy/ignored note): ${off//$root\//}"
done <<<"$files"

# the pre-#392 snapshot of CHANGES.md is a frozen copy kept in sync with
# CHANGES.md (S90), so it is checked like CHANGES.md itself
off="$(scan "$root/test/fixtures/baseline/CHANGES.md.snapshot")"
[ -z "$off" ] || fail "S192/AC5 — test/fixtures/baseline/CHANGES.md.snapshot relies on same-model-exception: ${off//$root\//}"

# scripts: the legacy attribute is never parsed
for s in "$root/compliance-evidence.sh" "$root/skills/pre-merge-review/model-record-gate.sh" "$root/lib/model-record.sh"; do
  [ -f "$s" ] || continue
  code="$(grep -n 'same-model-exception' "$s" | grep -vE '^[0-9]+:[[:space:]]*#' || true)"
  [ -z "$code" ] || fail "S192/AC5 — ${s#"$root"/} refers to same-model-exception outside a comment (it must not parse or print it): $code"
  if grep -q 'same-model-exception' "$s" && ! grep -qiE 'legacy|ignored' "$s"; then
    fail "S192/AC5 — ${s#"$root"/} mentions same-model-exception but never calls it legacy/ignored"
  fi
  if grep -qE 'different or at-least-as-capable model, or carries an explicit exception' "$s"; then
    fail "S192/AC2 — ${s#"$root"/} still has the old gate-2 row label"
  fi
done

test_done
