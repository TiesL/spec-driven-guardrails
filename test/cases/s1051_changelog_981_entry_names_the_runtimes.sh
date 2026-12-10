#!/usr/bin/env bash
# S1051 — the #981 entry of the v0.13.0 section says by runtime how an opted-in project gets the changed texts: Claude Code with no refresh, Codex the Shared sentence only and OR46(e) and OR48(2) after adopt.sh --runtime codex (#981 AC6, part 2)
# Covers: F38, F76
#
# Seam: test/fixtures/changelog-981.py, command check. The scan reads the entry of the
# ## v0.13.0 section of CHANGELOG.md that starts "#981", nothing else (whitespace normalised,
# backticks dropped, one sentence or clause at a time, as S721's rows do). Green only if four
# different sentences or clauses carry: the Shared D6 sentence, OR46(e) and D6's condition; OR48(2)
# and the whole ./check; Claude Code, symlinked, role-contracts and no refresh without naming Codex;
# adopt.sh --runtime codex, AGENTS.md, OR46(e) and OR48(2). And no sentence says "no refresh"
# without naming Claude Code or while naming Codex (AC6: no "no refresh" statement covers a Codex
# project's OR46(e) or OR48(2)). Facts are regexes, never one wording; the sentences may come in any
# order. Part 1 of AC6's check is git diff -U0 <merge-base>...HEAD -- CHANGELOG.md (added lines
# only, in one entry): it needs a base this case does not have, so the Reviewer runs it.
# Controls on scratch copies of the real CHANGELOG.md (each names the plant it caught): the real
# tree; QA's sample entry passes; the entry removed, moved to the v0.12.0 section, a second #981
# entry, the section heading renamed; each of the four sentences removed; the old unqualified
# sentence put back (in place of the Claude Code sentence, next to it, and the whole old entry);
# adopt.sh --runtime codex deleted from the Codex sentence (and cut to adopt.sh); "no refresh"
# added to the Codex sentence (three ways) and a Codex mention added to the Claude Code sentence;
# each fact of each of the four sentences removed; two sentences merged into one; the Codex
# sentence moved out of the entry. Variants that must pass: the same facts in another order, in
# other words, as clauses of one sentence; the condition stated without the words "D6's
# condition", named without being stated; rewrapped; no backticks; a "no refresh" sentence, a
# Codex sentence and another entry outside the #981 entry.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

CL="$TEST_REPO_ROOT/test/fixtures/changelog-981.py"
cl() { python3 -I "$CL" "$@"; }

sandbox_create
trap sandbox_destroy EXIT

# cl_real: the problems of the real tree, one failure per problem.
cl_real() {
  local p line
  p="$(cl check "$TEST_REPO_ROOT" 2>&1)" || { fail "S1051 — the scan could not read the tree: $p"; return; }
  [ -z "$p" ] && return
  while IFS= read -r line; do fail "S1051 — $line"; done <<<"$p"
}

# cl_good: $SANDBOX/good is the real CHANGELOG.md with QA's sample as the #981 entry.
cl_good() {
  cl sample "$TEST_REPO_ROOT" "$SANDBOX/good" || fail "S1051 — the control tree could not be built"
}

# cl_positive: the sample passes (the check is satisfiable).
cl_positive() {
  local p
  p="$(cl check "$SANDBOX/good" 2>&1)"
  [ -z "$p" ] || fail "S1051/control — the sample does not pass: $(printf '%s' "$p" | tr '\n' ';')"
}

# cl_fresh: $SANDBOX/bad is a new copy of the sample.
cl_fresh() {
  rm -rf "$SANDBOX/bad"
  cp -R "$SANDBOX/good" "$SANDBOX/bad"
}

# cl_caught ROLE NEEDLE LABEL: the scan reports a line that starts "ROLE: " and holds NEEDLE.
cl_caught() {
  local out line
  out="$(cl check "$SANDBOX/bad" 2>&1)"
  line="$(grep -F -- "$1: " <<<"$out" | grep -F -- "$2" | head -n 1)"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1051 [$1] $3 -> $(printf '%s' "$line" | cut -c1-130)"
  else
    fail "S1051/neg — $3 was not reported as '$1: ... $2': $(printf '%s' "$out" | head -n 2 | tr '\n' '|')"
  fi
}

# cl_plant ROLE NEEDLE LABEL OP ARGS...: a fresh sample, one fixture op, the line reported.
cl_plant() {
  local role="$1" needle="$2" label="$3" op="$4"
  shift 4
  cl_fresh
  cl "$op" "$SANDBOX/bad" "$@" || { fail "S1051 — the plant failed: $label"; return; }
  cl_caught "$role" "$needle" "$label"
}

# cl_plant2 ROLE NEEDLE LABEL OP1 ARGS1 -- OP2 ARGS2: two ops on one fresh sample.
cl_plant2() {
  local role="$1" needle="$2" label="$3"
  shift 3
  local first=() second=() seen=0 a
  for a in "$@"; do
    if [ "$a" = "--" ]; then seen=1; continue; fi
    if [ "$seen" = 0 ]; then first+=("$a"); else second+=("$a"); fi
  done
  cl_fresh
  cl "${first[0]}" "$SANDBOX/bad" "${first[@]:1}" || { fail "S1051 — the first plant failed: $label"; return; }
  cl "${second[0]}" "$SANDBOX/bad" "${second[@]:1}" || { fail "S1051 — the second plant failed: $label"; return; }
  cl_caught "$role" "$needle" "$label"
}

# cl_variant LABEL OP ARGS...: the same, but the scan must report nothing.
cl_variant() {
  local label="$1" op="$2" p
  shift 2
  cl_fresh
  cl "$op" "$SANDBOX/bad" "$@" || { fail "S1051 — the variant could not be built: $label"; return; }
  p="$(cl check "$SANDBOX/bad" 2>&1)"
  if [ -z "$p" ]; then
    echo "PASSED: S1051 $label"
  else
    fail "S1051/variant — $label was reported: $(printf '%s' "$p" | head -n 2 | tr '\n' '|')"
  fi
}

cl_real
cl_good
cl_positive

# The four sentences of the sample, and the old entry of the head of the #981 item (before AC6 was
# rewritten): its last sentence is the unqualified one.
S_COND="The Shared D6 sentence in \`skills/role-contracts/SKILL.md\` and OR46(e) in \`skills/role-contracts/ORCHESTRATOR.md\` carry D6's condition for the project's static check: \`./check --no-tests\` where the project's own \`./check\` defines that mode, \`./check\` whole otherwise, and none to run for a project with no \`./check\` yet."
S_LIMIT="OR48(2)'s once-only limit on a full \`./check\` does not bind the whole \`./check\` that D6 requires at each promotion."
S_CC="A Claude Code project gets all three through the symlinked \`role-contracts\` skill with no refresh."
S_CX="A Codex project gets the Shared sentence through its linked \`role-contracts\` skill, but gets OR46(e) and OR48(2) only after it runs \`adopt.sh --runtime codex\` again, because the orchestrator-core block that adoption installs in its \`AGENTS.md\` is a copy of \`ORCHESTRATOR.md\` that changes only on that run (S1044-S1051)."
UNQUALIFIED="An opted-in project gets these through the symlinked \`role-contracts\` skill with no refresh (S1044-S1050)."
OLD_ENTRY="#981: $S_COND $S_LIMIT $UNQUALIFIED"

# --- The entry itself (AC6: remove the entry) ---
NOENTRY="the v0.13.0 section has no entry that starts with #981"
cl_plant entry "$NOENTRY" "the entry removed" remove
cl_plant entry "$NOENTRY" "the entry moved to the v0.12.0 section" move "## v0.12.0"
cl_plant entry "no ## v0.13.0 section" "the section heading renamed" rename "## v0.13.0" "## v0.14.0"
cl_plant entry "2 entries start with #981, expected 1" "a second #981 entry" bullet "#981: A second note."

# --- Each of the four sentences removed (AC6: remove any of the four sentences) ---
cl_plant "condition sentence" "no sentence names" "the Shared D6 / OR46(e) / condition sentence removed" drop "Shared D6 sentence"
cl_plant "limit sentence" "no sentence names" "the OR48(2) / whole ./check sentence removed" drop "once-only limit"
cl_plant "claude-code sentence" "no sentence names" "the Claude Code sentence removed" drop "Claude Code"
cl_plant "codex sentence" "no sentence names" "the Codex sentence removed" drop "adopt.sh --runtime codex"

# --- The unqualified sentence put back (AC6) ---
cl_plant "claude-code sentence" "closest sentence lacks Claude Code" "the Claude Code sentence replaced by the old unqualified sentence" \
  edit "$S_CC" "$UNQUALIFIED"
cl_plant no-refresh "names no runtime, so it covers a Codex project too" "the Claude Code sentence replaced by the old unqualified sentence" \
  edit "$S_CC" "$UNQUALIFIED"
cl_plant no-refresh "names no runtime, so it covers a Codex project too" "the old unqualified sentence added next to the Claude Code sentence" \
  after "$UNQUALIFIED"
cl_plant "claude-code sentence" "no sentence names" "the old entry put back whole" put "$OLD_ENTRY"
cl_plant "codex sentence" "no sentence names" "the old entry put back whole" put "$OLD_ENTRY"
cl_plant no-refresh "names no runtime, so it covers a Codex project too" "the old entry put back whole" put "$OLD_ENTRY"

# --- adopt.sh --runtime codex deleted from the Codex sentence (AC6) ---
cl_plant "codex sentence" "closest sentence lacks adopt.sh --runtime codex" "adopt.sh --runtime codex deleted from the Codex sentence" \
  edit "runs \`adopt.sh --runtime codex\` again" "runs it again"
cl_plant "codex sentence" "closest sentence lacks adopt.sh --runtime codex" "adopt.sh --runtime codex cut to adopt.sh" \
  edit "\`adopt.sh --runtime codex\`" "\`adopt.sh\`"

# --- no refresh added to the Codex sentence (AC6) ---
cl_plant no-refresh "names Codex" "'with no refresh' added to the Codex sentence after the linked skill" \
  edit "through its linked \`role-contracts\` skill, but" "through its linked \`role-contracts\` skill with no refresh, but"
cl_plant no-refresh "names Codex" "'needs no refresh' added to the end of the Codex sentence" \
  edit "that changes only on that run" "that changes only on that run, so the Shared sentence needs no refresh"
cl_plant no-refresh "names Codex" "'without a refresh' added to the Codex sentence" \
  edit "through its linked \`role-contracts\` skill, but" "through its linked \`role-contracts\` skill without a refresh, but"
cl_plant no-refresh "names Codex" "a Codex mention added to the Claude Code sentence" \
  edit "A Claude Code project gets" "A Claude Code project, like a Codex project, gets"
cl_plant "claude-code sentence" "no sentence names" "a Codex mention added to the Claude Code sentence" \
  edit "A Claude Code project gets" "A Claude Code project, like a Codex project, gets"

# --- Each fact of each sentence removed on its own ---
cl_plant "condition sentence" "closest sentence lacks the Shared D6 sentence" "the Shared D6 sentence not named in the condition sentence" \
  edit "The Shared D6 sentence in \`skills/role-contracts/SKILL.md\` and OR46(e)" "OR46(e)"
cl_plant "condition sentence" "closest sentence lacks OR46(e)" "OR46(e) not named in the condition sentence" \
  edit " and OR46(e) in \`skills/role-contracts/ORCHESTRATOR.md\` carry" " carry"
cl_plant "condition sentence" "closest sentence lacks D6's condition" "the condition removed from the condition sentence" \
  edit "carry D6's condition for the project's static check: \`./check --no-tests\` where the project's own \`./check\` defines that mode, \`./check\` whole otherwise, and none to run for a project with no \`./check\` yet" "are changed"
cl_plant "limit sentence" "closest sentence lacks OR48(2)" "OR48(2) not named in the limit sentence" \
  edit "OR48(2)'s once-only limit" "The once-only limit"
cl_plant "limit sentence" "closest sentence lacks whole" "the whole ./check not named in the limit sentence" \
  edit "does not bind the whole \`./check\` that D6" "does not bind the \`./check\` that D6"
cl_plant "limit sentence" "closest sentence lacks ./check" "./check not named in the limit sentence" \
  edit "on a full \`./check\` does not bind the whole \`./check\` that D6" "on a full check does not bind the whole check that D6"
cl_plant "claude-code sentence" "closest sentence lacks Claude Code" "Claude Code not named in the Claude Code sentence" \
  edit "A Claude Code project gets" "A project gets"
cl_plant "claude-code sentence" "closest sentence lacks symlinked" "symlinked not named in the Claude Code sentence" \
  edit "the symlinked \`role-contracts\` skill" "the \`role-contracts\` skill"
cl_plant "claude-code sentence" "closest sentence lacks role-contracts" "role-contracts not named in the Claude Code sentence" \
  edit "the symlinked \`role-contracts\` skill" "the symlinked skill"
cl_plant "claude-code sentence" "closest sentence lacks no refresh" "no refresh not named in the Claude Code sentence" \
  edit " skill with no refresh" " skill"
cl_plant "codex sentence" "closest sentence lacks AGENTS.md" "AGENTS.md not named in the Codex sentence" \
  edit " in its \`AGENTS.md\`" ""
cl_plant "codex sentence" "closest sentence lacks OR46(e)" "OR46(e) not named in the Codex sentence" \
  edit "but gets OR46(e) and OR48(2) only" "but gets OR48(2) only"
cl_plant "codex sentence" "closest sentence lacks OR48(2)" "OR48(2) not named in the Codex sentence" \
  edit "but gets OR46(e) and OR48(2) only" "but gets OR46(e) only"

# --- One sentence serving two of the four ---
cl_plant entry "not four different sentences" "the condition sentence and the limit sentence merged into one sentence" \
  edit "no \`./check\` yet. OR48(2)'s" "no \`./check\` yet, and OR48(2)'s"

# --- Only the entry counts ---
cl_plant2 "codex sentence" "no sentence names" "the Codex sentence moved out of the entry into a paragraph of the section" \
  drop "adopt.sh --runtime codex" -- para "$S_CX"

# --- Variants that must pass: the scan pins no one wording, no order, no layout ---
cl_variant "the four sentences in another order (Codex, Claude Code, limit, condition)" \
  put "#981: $S_CX $S_CC $S_LIMIT $S_COND"
cl_variant "the same facts in other words" \
  put "#981: OR48(2)'s once-only limit does not bind the whole \`./check\` that D6 requires at each promotion. The Shared D6 sentence and OR46(e) carry D6's condition, so a project with no \`./check\` yet has none to run. Under Claude Code, the symlinked \`role-contracts\` skill delivers all three with no refresh. In a Codex project the Shared sentence arrives through the linked skill, but OR46(e) and OR48(2) arrive only when \`adopt.sh --runtime codex\` is run again, because the core block of its \`AGENTS.md\` is a copy."
cl_variant "the Claude Code and Codex statements as two clauses of one sentence" \
  put "#981: $S_COND $S_LIMIT A Claude Code project gets all three through the symlinked \`role-contracts\` skill with no refresh; a Codex project gets OR46(e) and OR48(2) only after it runs \`adopt.sh --runtime codex\` again, because its \`AGENTS.md\` holds a copy."
cl_variant "the condition and the limit as two clauses of one sentence" \
  edit "no \`./check\` yet. OR48(2)'s" "no \`./check\` yet; OR48(2)'s"
cl_variant "the condition stated without the words 'D6's condition'" \
  edit "carry D6's condition for the project's static check: " "carry "
cl_variant "the condition named, not stated" \
  edit " for the project's static check: \`./check --no-tests\` where the project's own \`./check\` defines that mode, \`./check\` whole otherwise, and none to run for a project with no \`./check\` yet" ""
cl_variant "the entry rewrapped at 40 columns" rewrap 40
cl_variant "the entry without its backticks" nobackticks
cl_variant "the scenario IDs of the last sentence dropped" \
  edit " (S1044-S1051)" ""
cl_variant "a no-refresh sentence for every adopter in a paragraph after the entry" \
  para "Claude Code and Codex adopters get role-contracts changes with no refresh."
cl_variant "a Codex sentence that names OR46(e), OR48(2) and AGENTS.md in a paragraph after the entry" \
  para "$S_CX"
cl_variant "another entry that says no refresh and names Codex" \
  bullet "#982: A Codex project needs no refresh for this."

test_done
