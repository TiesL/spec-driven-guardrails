#!/usr/bin/env bash
# S1074, S1075 — a Codex session with no SPEC_DRIVEN_GUARDRAILS_DIR gets one rule (stop that step and report; the variable is exported before the session) in the Codex source, both generated copies, the README and the Shared rule, and the CHANGELOG tells a Codex adopter one action (#1019 AC1, AC2, AC4)
# Covers: F46, F47
#
# Seam: the paragraph of each file that holds an anchor sentence the fix leaves alone, read through
# test/fixtures/codex-dir-rule-1019.py (S1074), and the #1019 entry of the "## v0.13.0" section of
# CHANGELOG.md (S1075). Facts are regexes on the facts of the wording the maintainer accepted
# (decision 32), not one byte-exact sentence: a rewrap passes, a lost fact does not. The positive
# control is a scratch copy of the tracked tree with the accepted wording applied to the two
# hand-edited sources and the generator run (never the work tree). AC3 and AC5 (the Shared rule,
# policy/WORKFLOW.md, WORKFLOW.md and CHANGES.md byte-unchanged) need the base, which this case does
# not have: the Developer runs the diff against the base.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

DR="$TEST_REPO_ROOT/test/fixtures/codex-dir-rule-1019.py"
dr() { python3 -I "$DR" "$@"; }

sandbox_create
trap sandbox_destroy EXIT

# lines SCEN CMD DIR: one failure per problem line the fixture prints for DIR.
lines() {
  local scen="$1" cmd="$2" dir="$3" out line
  out="$(dr "$cmd" "$dir" 2>&1)" || { fail "$scen — the fixture could not run ($cmd): $out"; return; }
  [ -z "$out" ] && return
  while IFS= read -r line; do fail "$scen/$cmd — $line"; done <<<"$out"
}

# S1074 and S1075 on the real tree: red until the accepted wording and the entry exist.
lines S1074 check "$TEST_REPO_ROOT"
lines S1075 changelog "$TEST_REPO_ROOT"

# Positive control: the accepted wording in a scratch copy, generated copies regenerated.
T="$SANDBOX/tree"
mkdir -p "$T"
(cd "$TEST_REPO_ROOT" && git ls-files -z | xargs -0 tar -cf -) | tar -xf - -C "$T"
dr put "$T" || fail "S1074/control — the accepted wording could not be applied to the scratch copy"
(cd "$T" && ./generate-workflow-adapters.sh >/dev/null 2>&1) || fail "S1074/control — generation failed in the scratch tree"
(cd "$T" && ./check-workflow-adapters.sh >/dev/null 2>&1) || fail "S1074/control — the adapter check fails after generation"
lines S1074/control check "$T"
lines S1075/control changelog "$T"

# The mutation arms in memory (each fact in each file, each other-instruction plant, the anchor, a
# one-word drift of a generated copy, the Shared rule given the other answer; the CHANGELOG arms).
lines S1074/arms controls "$T"
lines S1075/arms changelog-controls "$T"

# Three arms end to end on files of the scratch tree, one per kind (a killed fact, a hand edit of a
# generated copy, the old instruction put back), each reported with its file.
reset_tree() { rm -rf "$SANDBOX/m"; mkdir -p "$SANDBOX/m"; (cd "$T" && tar -cf - .) | tar -xf - -C "$SANDBOX/m"; }
must_report() { # SCEN WANT
  local out
  out="$(dr check "$SANDBOX/m" 2>&1)"
  grep -q -- "$2" <<<"$out" || fail "$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -2 | tr '\n' '|'))"
}
reset_tree
sed 's/the session does not set it/the session sets it/' "$SANDBOX/m/README.md" > "$SANDBOX/m/README.new" && mv "$SANDBOX/m/README.new" "$SANDBOX/m/README.md"
must_report "S1074/kill-readme" '^README.md: fact-missing session-does-not-set-it'
reset_tree
sed 's/stop that step/stop this step/' "$SANDBOX/m/adapters/codex/AGENTS.md" > "$SANDBOX/m/a.new" && mv "$SANDBOX/m/a.new" "$SANDBOX/m/adapters/codex/AGENTS.md"
must_report "S1074/drift-generated" '^adapters/codex/AGENTS.md: '
if (cd "$SANDBOX/m" && ./check-workflow-adapters.sh >/dev/null 2>&1); then
  fail "S1074/drift-generated — the adapter check passed with a hand-edited generated copy"
fi
reset_tree
python3 -I - "$SANDBOX/m/AGENTS.md" <<'PY' || fail "S1074/old-back — the old sentence could not be planted"
import re, sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
old = "Resolve clone commands and the canonical skills' existing path examples by\nsetting `SPEC_DRIVEN_GUARDRAILS_DIR` to the physical local `.guardrails/source`\ncheckout for this session.\n"
a = t.index("A `.claude/skills/<name>` example")
open(p, "w", encoding="utf-8").write(t[:a] + old + t[a:])
PY
must_report "S1074/old-back" '^AGENTS.md: other-instruction'

test_done
