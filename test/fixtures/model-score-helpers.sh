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
#   D5  the mapping's path and columns .......... MS_MAP_REL, ms_fixture_mapping (decided, two columns)
#   D7  the table's path and six cells .......... MS_TABLE_REL, ms_fixture_table, ms_legacy_table (decided)
#   D1  the GPT 6.2 scores ....................... S979 only (never here)

MS_MODULE_REL="lib/model-scores.sh"        # A95: fixed by the design, not a decision
MS_TABLE_REL="policy/MODEL-SCORES.md"              # D7, decided: the undated live table
MS_MAP_REL="policy/model-ids.tsv"                  # D5: the recommendation

# ms_fixture_table: the fixture table on stdout. Invented models; the layout is
# the real table's (A95, Table parsing): header, separator, then
# `| Provider | Model | Effort | Score | Read | Index |` (D7: six cells), with
# section headings and a Source line that the Module must not read.
ms_fixture_table() {
  cat <<'EOF'
# Fixture scores

Source: invented for a test; the Module never reads this line.

## Fixture AlphaCo models

| Provider | Model | Effort | Score | Read | Index |
|---|---|---|---|---|---|
| AlphaCo | Fixture Alpha | max | 60 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Alpha | high | 50 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Alpha | low | 30 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Beta | max | 45 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Beta | high | 40 | 2026-01-02 | vT1 |
| AlphaCo | Fixture Beta | low | 20 | 2026-01-02 | vT1 |

## Fixture BetaCo models

| Provider | Model | Effort | Score | Read | Index |
|---|---|---|---|---|---|
| BetaCo | Fixture Gamma | high | 50 | 2026-01-02 | vT1 |
| BetaCo | Fixture Gamma | low | 20 | 2026-01-02 | vT1 |
| BetaCo | Fixture Solo | high | 35 | 2026-01-02 | vT1 |
| BetaCo | Fixture Dup | high | 33 | 2026-01-02 | vT1 |
| BetaCo | Fixture Dup | high | 33 | 2026-01-02 | vT1 |
EOF
}

# ms_fixture_mapping: the fixture mapping on stdout (D5: a header line, then
# `runtime-id TAB table-model`; two columns, no default-effort column).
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

# ---- Fixtures for the PRE-#735 scenarios that run the gate or gate 2 on a
# ---- bundle with Implementation and Review markers (S150 S151 S183 S189 S195
# ---- S196 S202 S230 S231 S271 S272 S273 S276). Those scenarios guard parsing,
# ---- quoting, locale, candidate selection and so on; none of them is about
# ---- the Review pair. Their ids (`claude-sonnet-5`, `sonnet`, ...) are
# ---- invented or aged, and A95 forbids a mapping row for an id the
# ---- maintainer has not named, so the real mapping will not hold them and
# ---- A97 then prints `floor not established` / `indeterminate` for them.
# ---- The scripts find policy/ from their own real directory and have no
# ---- override, so each scenario runs a clone (or a script copy) that holds
# ---- THIS table and mapping. Every id here is a one-row model, at effort
# ---- `high`. D2-ii (decided): a candidate without an effort gives
# ---- `gap effort-unrecorded`, so a scenario arm that expects a passing pair
# ---- gives its Review marker `launch-effort="high"` (the legacy rows are
# ---- `high`); an Implementation marker needs none (an author without an
# ---- effort counts at its model's highest row, which is `high` here).
# ---- Same-model pairs pass here only under #735's `>=`; #699's strict and
# ---- different predicate makes them `floor not met`, and #699's QA revisits
# ---- the arms that carry one (claude-sonnet-5 on both sides).

ms_legacy_table() {
  cat <<'TBL'
# Fixture scores for the pre-#735 scenarios

## Fixture legacy models

| Provider | Model | Effort | Score | Read | Index |
|---|---|---|---|---|---|
| BetaCo | Fixture Lo | high | 35 | 2026-01-02 | vT1 |
| BetaCo | Fixture Hi | high | 50 | 2026-01-02 | vT1 |
TBL
}

# ms_legacy_mapping: `claude-sonnet-5` and its spellings are the low model,
# `claude-opus-5` and `claude-opus-5-5` the high one. Byte-exact ids only: a
# spelling that the old normalize_model folded together is NOT listed unless a
# scenario's own purpose needs it mapped.
ms_legacy_mapping() {
  local t=$'\t' id
  printf 'runtime-id%stable-model\n' "$t"
  for id in claude-sonnet-5 sonnet Sonnet sonnet-x; do printf '%s%sFixture Lo\n' "$id" "$t"; done
  for id in claude-opus-5 claude-opus-5-5 opus Opus; do printf '%s%sFixture Hi\n' "$id" "$t"; done
}

# ms_legacy_install <root>: the fixture table and mapping under <root>/policy,
# where a script copy at <root> (or <root>/skills/pre-merge-review) finds them.
ms_legacy_install() {
  mkdir -p "$1/$(dirname "$MS_TABLE_REL")"
  ms_legacy_table >"$1/$MS_TABLE_REL"
  ms_legacy_mapping >"$1/$MS_MAP_REL"
}

# ms_legacy_clone <name>: ms_clone with the legacy fixture instead.
ms_legacy_clone() {
  local d
  d="$(ms_clone "$1")"
  ms_legacy_install "$d"
  echo "$d"
}
