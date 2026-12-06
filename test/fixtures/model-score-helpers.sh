#!/usr/bin/env bash
# test/fixtures/model-score-helpers.sh — shared fixtures for the #735 scenarios
# (S972-S983): the lookup Module lib/model-scores.sh (A95), and the Review pair
# check in model-record-gate.sh and compliance-evidence.sh gate 2 (A97).
#
# Source, don't execute. Expects test/lib.sh sourced and sandbox_create run.
# Bash 3.2: no declare -A, no mapfile.
#
# The behaviour tests never read the maintainer's real table. They write a
# FIXTURE table and a FIXTURE mapping, with invented models, and either pass
# their paths to the Module (the test seam: paths are parameters) or place them
# in a sandbox clone where the two scripts find them.
#
# ---- Everything that depends on an open maintainer decision lives here, or
# ---- in the one function named next to it. Nothing else pins a decision.
#   D5  the mapping's path and columns .......... MS_MAP_REL, ms_fixture_mapping
#   D7  the table's path (same file or a new one) . MS_TABLE_REL
#   D2  an unrecorded effort ..................... ms_d2_* (used by S973 only)
#   D1  the GPT 6.2 scores ....................... S979 only (never here)

MS_MODULE_REL="lib/model-scores.sh"        # A95: fixed by the design, not a decision
MS_TABLE_REL="policy/MODEL-SCORES-2026-11-11.md"   # D7: "same file" is the recommendation
MS_MAP_REL="policy/model-ids.tsv"                  # D5: the recommendation

# ms_fixture_table: the fixture table on stdout. Invented models; the layout is
# the real table's (A95, Table parsing): header, separator, then
# `| Provider | Model | Effort | Score |`, with section headings and a Source
# line that the Module must not read.
ms_fixture_table() {
  cat <<'EOF'
# Fixture scores

Source: invented for a test; the Module never reads this line.

## Fixture AlphaCo models

| Provider | Model | Effort | Score |
|---|---|---|---|
| AlphaCo | Fixture Alpha | max | 60 |
| AlphaCo | Fixture Alpha | high | 50 |
| AlphaCo | Fixture Alpha | low | 30 |
| AlphaCo | Fixture Beta | max | 45 |
| AlphaCo | Fixture Beta | high | 40 |
| AlphaCo | Fixture Beta | low | 20 |

## Fixture BetaCo models

| Provider | Model | Effort | Score |
|---|---|---|---|
| BetaCo | Fixture Gamma | high | 50 |
| BetaCo | Fixture Gamma | low | 20 |
| BetaCo | Fixture Solo | high | 35 |
| BetaCo | Fixture Dup | high | 33 |
| BetaCo | Fixture Dup | high | 33 |
EOF
}

# ms_fixture_mapping: the fixture mapping on stdout (D5: a header line, then
# `runtime-id TAB table-model`; a third column would be D2-a's).
ms_fixture_mapping() {
  local t=$'\t'
  printf 'runtime-id%stable-model\n' "$t"
  printf 'alpha-1%sFixture Alpha\n' "$t"
  printf 'alpha-short%sFixture Alpha\n' "$t"     # an alias: the same model
  printf 'beta-1%sFixture Beta\n' "$t"
  printf 'gamma-1%sFixture Gamma\n' "$t"
  printf 'solo-1%sFixture Solo\n' "$t"
  printf 'dup-1%sFixture Dup\n' "$t"
  printf 'ghost-1%sFixture Ghost\n' "$t"         # mapped, but the table has no row
  printf 'amb-1%sFixture Alpha\n' "$t"           # one id, two lines
  printf 'amb-1%sFixture Beta\n' "$t"
  # the ids the pre-#735 scenarios use (S187-S190, S237)
  printf 'claude-sonnet-5%sFixture Beta\n' "$t"
  printf 'claude-opus-5%sFixture Alpha\n' "$t"
}

# ms_write_fixtures <dir>: table and mapping into <dir> as table.md and ids.tsv.
ms_write_fixtures() {
  mkdir -p "$1"
  ms_fixture_table >"$1/table.md"
  ms_fixture_mapping >"$1/ids.tsv"
}

# ms_clone <name>: a minimal clone of the scripts under test in the sandbox, with
# the FIXTURE table and mapping at the paths the scripts read. The gate finds
# lib/ and policy/ from its own real directory (A95), and there is no environment
# override, so a clone is the only way to give it a fixture. Echoes the path.
ms_clone() {
  local d="$SANDBOX/${1:-msclone}"
  mkdir -p "$d/skills" "$d/policy"
  cp -R "$TEST_REPO_ROOT/lib" "$d/lib"
  cp -R "$TEST_REPO_ROOT/skills/pre-merge-review" "$d/skills/pre-merge-review"
  cp "$TEST_REPO_ROOT/compliance-evidence.sh" "$d/compliance-evidence.sh"
  [ ! -f "$TEST_REPO_ROOT/lib/model-scores.sh" ] || cp "$TEST_REPO_ROOT/lib/model-scores.sh" "$d/lib/model-scores.sh"
  mkdir -p "$d/$(dirname "$MS_TABLE_REL")" "$d/$(dirname "$MS_MAP_REL")"
  ms_fixture_table >"$d/$MS_TABLE_REL"
  ms_fixture_mapping >"$d/$MS_MAP_REL"
  echo "$d"
}

# ms_run <function> args...: runs one Module function in a fresh bash, stdout and
# stderr merged into ms_out, the status in ms_rc. A missing Module is its own,
# clear failure (a red proof must be the scenario's reason, not a crash).
ms_out="" ms_rc=0
ms_run() {
  local mod="$TEST_REPO_ROOT/$MS_MODULE_REL"
  if [ ! -r "$mod" ]; then ms_out="lib/model-scores.sh does not exist"; ms_rc=127; return 0; fi
  ms_out="$(LC_ALL=C bash -c '. "$1"; shift; "$@"' _ "$mod" "$@" 2>&1)"
  ms_rc=$?
}

# ms_lookup_t <runtime-id> <effort-or-empty> <side> [<table> <mapping>]: ms_lookup
# on the fixtures (or the given files); sets ms_out.
ms_lookup_t() {
  ms_run ms_lookup "${4:-$SANDBOX/fx/table.md}" "${5:-$SANDBOX/fx/ids.tsv}" "$1" "$2" "$3"
}
# ms_compare_t <author-id> <author-effort> <reviewer-id> <reviewer-effort> [<table> <mapping>]
ms_compare_t() {
  ms_run ms_compare "${5:-$SANDBOX/fx/table.md}" "${6:-$SANDBOX/fx/ids.tsv}" "$1" "$2" "$3" "$4"
}

# ms_want <label> <regexp>: ms_out (the whole output) must match; the failure
# says what was printed.
ms_want() {
  grep -qE -- "$2" <<<"$ms_out" || fail "$1 — expected output matching '$2', got (rc=$ms_rc): $ms_out"
}
ms_first() { printf '%s' "$ms_out" | head -n 1; }
