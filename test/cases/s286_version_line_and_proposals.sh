#!/usr/bin/env bash
# S286 — the README releases table row for the newest dated CHANGELOG release matches that heading, and that release has one dated heading matching its tag (#420 AC3; #474 AC6, AC8; #585).
# Covers: F15, F16

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

r="$TEST_REPO_ROOT"
cl="$r/CHANGELOG.md"

# Derive V: the first dated release heading ('## Unreleased' and undated headings are skipped).
head_line="$(grep -E -m1 '^## v[0-9]+\.[0-9]+\.[0-9]+ — .*\([0-9]{4}-[0-9]{2}-[0-9]{2}\)$' "$cl")"
[ -n "$head_line" ] || fail "S286 — CHANGELOG.md has no dated '## vX.Y.Z — ... (YYYY-MM-DD)' heading"
V="$(sed -E 's/^## (v[0-9]+\.[0-9]+\.[0-9]+) .*/\1/' <<<"$head_line")"

# Arm 1: exactly one README table row whose first cell is V; its Date cell equals the
# CHANGELOG heading date and its Theme cell equals the heading title. No bold version
# token (**vX.Y.Z**) before the first '## ' heading of README.md. Earlier rows' themes are free text.
hdate0="$(sed -E 's/.*\(([0-9-]{10})\)$/\1/' <<<"$head_line")"
htitle="$(sed -E 's/^## v[0-9]+\.[0-9]+\.[0-9]+ — (.*) \([0-9-]{10}\)$/\1/' <<<"$head_line")"
rows="$(grep -E "^\| *\`?$V\`? *\|" "$r/README.md")"
nrows="$(grep -c . <<<"$rows")"
[ "$nrows" -eq 1 ] || fail "S286 — README.md has $nrows table rows for $V, expected 1 (newest dated CHANGELOG release)"
rdate="$(awk -F'|' '{gsub(/^ +| +$/,"",$3); print $3}' <<<"$rows")"
rtheme="$(awk -F'|' '{gsub(/^ +| +$/,"",$4); print $4}' <<<"$rows")"
[ "$rdate" = "$hdate0" ] || fail "S286 — README.md row for $V has date '$rdate', CHANGELOG heading date is '$hdate0'"
[ "$rtheme" = "$htitle" ] || fail "S286 — README.md row for $V has theme '$rtheme', CHANGELOG heading title is '$htitle'"
# Arm 1 (#791 AC1, maintainer decision 4): the table's first data row is V's row,
# or exactly one row dated `unreleased` directly followed by V's row. That row's
# tag is a vX.Y.Z other than V with no dated CHANGELOG heading, its theme is not
# empty, and CHANGELOG.md has '## Unreleased' above V's heading.
table="$(awk '/^## Releases and their themes$/{f=1; next} f && /^## /{exit} f && /^\|/' "$r/README.md" | tail -n +3)"
cell() { awk -F'|' -v c="$1" '{v=$c; gsub(/^ +| +$/,"",v); gsub(/`/,"",v); print v}'; }
first_tag="$(sed -n 1p <<<"$table" | cell 2)"
first_date="$(sed -n 1p <<<"$table" | cell 3)"
nunrel="$(cell 3 <<<"$table" | grep -cx 'unreleased')"
if [ "$first_tag" != "$V" ]; then
  if [ "$first_date" != 'unreleased' ]; then
    fail "S286 — README.md releases table's first row is '$first_tag' ($first_date), expected $V or one 'unreleased' row directly above $V"
  else
    second_tag="$(sed -n 2p <<<"$table" | cell 2)"
    [ "$second_tag" = "$V" ] || fail "S286 — the 'unreleased' row is not directly followed by $V's row (next row: '$second_tag')"
    grep -Eqx 'v[0-9]+\.[0-9]+\.[0-9]+' <<<"$first_tag" || fail "S286 — the 'unreleased' row's tag '$first_tag' is not a vX.Y.Z token"
    if grep -Eq "^## $first_tag .*\([0-9]{4}-[0-9]{2}-[0-9]{2}\)$" "$cl"; then
      fail "S286 — the 'unreleased' row names $first_tag, which already has a dated CHANGELOG heading"
    fi
    [ -n "$(sed -n 1p <<<"$table" | cell 4)" ] || fail "S286 — the 'unreleased' row has an empty theme"
    un="$(grep -n -m1 '^## Unreleased' "$cl" | cut -d: -f1)"
    vh="$(grep -n -m1 "^## $V " "$cl" | cut -d: -f1)"
    { [ -n "$un" ] && [ -n "$vh" ] && [ "$un" -lt "$vh" ]; } \
      || fail "S286 — README.md has an 'unreleased' row but CHANGELOG.md has no '## Unreleased' heading above $V's heading"
  fi
fi
[ "$nunrel" -le 1 ] || fail "S286 — README.md releases table has $nunrel rows dated 'unreleased', at most 1 allowed"
if [ "$nunrel" -eq 1 ] && [ "$first_date" != 'unreleased' ]; then
  fail "S286 — the 'unreleased' row is not the releases table's top row"
fi
bold="$(awk '/^## /{exit} {print}' "$r/README.md" | grep -oE '\*\*v[0-9]+\.[0-9]+\.[0-9]+\*\*' | head -n 1)"
[ -z "$bold" ] || fail "S286 — README.md has a bold version token '$bold' before the first '## ' heading (hardcoded version line must not return)"

# Arm 2: exactly one heading begins '## V '.
n="$(grep -c "^## $V " "$cl")"
[ "$n" -eq 1 ] || fail "S286 — CHANGELOG.md has $n headings beginning '## $V ', expected 1"

# Arm 3: heading date equals the tag date when the tag resolves.
hdate="$(sed -E 's/.*\(([0-9-]{10})\)$/\1/' <<<"$head_line")"
if git -C "$r" rev-parse -q --verify "refs/tags/$V" >/dev/null 2>&1; then
  tdate="$(git -C "$r" log -1 --format=%ad --date=short "$V")"
  [ "$hdate" = "$tdate" ] || fail "S286 — heading date $hdate differs from tag $V date $tdate"
else
  echo "S286 — note: tag $V not in this clone, date arm skipped"
fi

# Arm 4: v0.2.0 occurs 5 times in README.md: 4 historical mentions plus the one
# table row. Counted per occurrence, not per line (#791: reflowed prose may put
# two mentions on one line).
old="$(grep -oF 'v0.2.0' "$r/README.md" | grep -c .)"
[ "$old" -eq 5 ] || fail "S286 — README.md has $old occurrences of v0.2.0, expected 5 (4 historical + 1 table row)"

# Arm 5: a released version is no proposal (CHANGELOG '## V' section and README only;
# TEST-SCENARIOS.md quotes the tokens as test data and is not scanned).
{
  changelog_section "$cl" "## $V" | grep -F "$V"
  grep -F "$V" "$r/README.md"
} 2>/dev/null | grep -Ei 'propos|unreleased' > "${TMPDIR:-/tmp}/s286.$$" || true
if [ -s "${TMPDIR:-/tmp}/s286.$$" ]; then
  fail "S286 — $V is described as a proposal or unreleased on: $(head -n 3 "${TMPDIR:-/tmp}/s286.$$")"
fi
rm -f "${TMPDIR:-/tmp}/s286.$$"

# Arm 6: the release-table overview stays true after the newest release is tagged.
overview="$(awk '/^## Releases and their themes$/{in_overview=1; next} in_overview && /^\| Tag \|/{exit} in_overview{print}' "$r/README.md")"
grep -Eq "newest (dated )?row's date and theme must match its CHANGELOG heading" <<<"$overview" ||
  fail "S286 — readme-tag-overview-goes-stale-at-tag: README overview lacks the general newest-row/CHANGELOG-heading rule"
if grep -Eq 'v[0-9]+\.[0-9]+\.[0-9]+' <<<"$overview"; then
  fail "S286 — readme-tag-overview-goes-stale-at-tag: README overview names a specific release instead of stating an evergreen tag rule"
fi

# #791 AC1: the overview says the top row may be 'unreleased' until release prep dates it.
{ grep -Fq 'unreleased' <<<"$overview" && grep -Eiq 'release-prep|release prep' <<<"$overview"; } ||
  fail "S286 — README overview does not say the top row may be 'unreleased' until release prep dates it"

# Arm 7: the evergreen workflow section must not describe a specific release's merge.
if grep -Fq 'This release uses' "$r/README.md"; then
  fail "S286 — readme-release-specific-merge-method: README contains 'This release uses'"
fi

test_done
