#!/usr/bin/env bash
# S979 — PENDING D1 AND D7: the table has rows for the 6.2 models in a section with its own dated Source line, the effort labels are table labels, and the rows equal the maintainer's answer when its copy is in the repository.
# Covers: F87
#
# Issue #735 AC1. Everything in this file depends on an open maintainer decision and on nothing else:
#   D1 — the scores of the GPT 6.2 models (https://github.com/TiesL/spec-driven-guardrails/issues/907#issuecomment-7447951955). No value is written here.
#   D7 — the rows go into the SAME file as a new section with its own `Source:` line (https://github.com/TiesL/spec-driven-guardrails/issues/907#issuecomment-7448125909).
#        If the maintainer chooses a new dated file instead, change `MS_TABLE_REL` in test/fixtures/model-score-helpers.sh and the section test below.
# What this file can pin without the values: the 6.2 rows exist, each section that holds one has a `Source:` line of its own with an ISO date, the efforts are table
# labels, the provider cell is not empty, and no existing section changed. What it cannot: that each value is the maintainer's. That check runs when
# `test/fixtures/maintainer-scores-735.md` exists, a verbatim copy of the maintainer's answer (the table rows, one `| Provider | Model | Effort | Score |` line each,
# in any order): then the 6.2 rows of the table must equal it byte for byte. Whoever receives D1 adds that file in the same commit as the rows; until then the
# check says it is not run, and reports the gap rather than guessing.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

table="$TEST_REPO_ROOT/$MS_TABLE_REL"
[ -r "$table" ] || { fail "S979 — the score table $MS_TABLE_REL does not exist"; test_done; }
sandbox_create
trap sandbox_destroy EXIT

# The rows of the models named 6.2 (the issue's wording: "the current Codex 6.2 models"), with the section each one sits in.
awk -F'|' '
  /^## / { sec = $0; next }
  /^\|/ && $3 ~ /6\.2/ { print sec "\t" $0 }' "$table" >"$SANDBOX/rows62"
[ -s "$SANDBOX/rows62" ] || { fail "S979 AC1 — the table has no row for a 6.2 model (D1 supplies the values; D7 the place)"; test_done; }

# Each section that holds a 6.2 row has a Source: line of its own, with a date, before its rows.
cut -f1 "$SANDBOX/rows62" | sort -u >"$SANDBOX/sections"
while IFS= read -r sec; do
  body="$(awk -v s="$sec" '$0 == s { f = 1; next } /^## / { f = 0 } f' "$table")"
  src="$(grep -E '^Source:' <<<"$body" | head -1)"
  [ -n "$src" ] || { fail "S979 AC1 — the section '$sec' has no Source: line of its own"; continue; }
  grep -qE '20[0-9]{2}-[0-9]{2}-[0-9]{2}' <<<"$src" || fail "S979 AC1 — the Source line of '$sec' has no ISO date (the day the maintainer supplied or confirmed the values): $src"
done <"$SANDBOX/sections"

# Every such row has a non-empty provider and a table effort label.
while IFS="$(printf '\t')" read -r _ line; do
  eff="$(awk -F'|' '{ gsub(/^[ \t]+|[ \t]+$/, "", $4); print $4 }' <<<"$line")"
  prov="$(awk -F'|' '{ gsub(/^[ \t]+|[ \t]+$/, "", $2); print $2 }' <<<"$line")"
  case "$eff" in max | xhigh | high | medium | low | non-reasoning) : ;; *) fail "S979 AC1 — '$line' has an effort that is not a table label ($eff)" ;; esac
  [ -n "$prov" ] || fail "S979 AC1 — '$line' has no provider"
done <"$SANDBOX/rows62"

# The existing sections are unchanged: the base file's rows are all still there, byte for byte (no value is edited, copied or extrapolated).
base=da9682fb4805b184cd6bac9a0e3bfd5ea1d255df
if git -C "$TEST_REPO_ROOT" cat-file -e "$base:policy/MODEL-SCORES-2026-11-11.md" 2>/dev/null; then
  git -C "$TEST_REPO_ROOT" show "$base:policy/MODEL-SCORES-2026-11-11.md" | grep '^|' | sort >"$SANDBOX/base-rows"
  grep '^|' "$table" | sort >"$SANDBOX/now-rows"
  missing="$(comm -23 "$SANDBOX/base-rows" "$SANDBOX/now-rows" | head -3)"
  [ -z "$missing" ] || fail "S979 AC1 — a row of the base table changed or went away: $missing"
fi

# The maintainer's answer, when it is in the repository.
answer="$TEST_REPO_ROOT/test/fixtures/maintainer-scores-735.md"
if [ -r "$answer" ]; then
  grep '^|' "$answer" | grep -v -e '^|[-| :]*|$' -e '| Provider | Model | Effort | Score |' | sort >"$SANDBOX/want"
  cut -f2- "$SANDBOX/rows62" | sort >"$SANDBOX/have"
  diff "$SANDBOX/want" "$SANDBOX/have" >"$SANDBOX/diff" || fail "S979 AC1 — the 6.2 rows differ from the maintainer's answer (fixture copy): $(head -4 "$SANDBOX/diff")"
else
  echo "    note: S979 — test/fixtures/maintainer-scores-735.md is absent (D1 not answered); the byte-for-byte check against the maintainer's values is not run" >&2
fi

test_done
