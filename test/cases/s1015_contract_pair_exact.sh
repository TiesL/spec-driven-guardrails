#!/usr/bin/env bash
# S1015 — the contract text enters the S725 chain as one exact pair carrying both Shared paragraphs (#762 AC5, AC7; A92 D4)
# Covers: F9, F37
#
# Seam: test/fixtures/backlog-762-substitutions.json (one count-1 pair on
# skills/role-contracts/SKILL.md: the Finding-facts anchor, then the read-restriction
# paragraph and the literal-path paragraph), its entry in AMENDMENT_CHAIN of
# test/fixtures/wip-706-substitutions.py, and the bytes of SKILL.md through
# test/fixtures/read-block-762.py. The whole-file freezes S725, S626, S659, S849 and S819
# move with the pair and stay as they are; this case pins the pair's shape and that the
# file carries it once. The wording is the Architect's proposal: if the maintainer edits it,
# only `new` in the JSON changes, and the paragraph facts of S1013 and S1014 still judge it.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/read-block-762-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

SK="$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
PAIR="$TEST_REPO_ROOT/test/fixtures/backlog-762-substitutions.json"
rb_real d4 S1015 "$SK"
rb_pos d4 S1015 "$SK"
rb_mut d4 S1015 "$SK" plant omit file-pair
rb_mut d4 S1015 "$SK" plant duplicate file-pair
rb_mut d4 S1015 "$SK" plant wrong-byte file-pair

# Pair-file controls: each variant of the pair file is reported by name.
variant() { # NAME PYTHON-EXPR on d (the changes dict) -> $SANDBOX/pair-NAME.json
  python3 -I - "$PAIR" "$SANDBOX/pair-$1.json" "$2" <<'PY'
import json, sys
src, out, expr = sys.argv[1:4]
doc = json.load(open(src))
d = doc["changes"]
p = "skills/role-contracts/SKILL.md"
exec(expr)
json.dump(doc, open(out, "w"))
PY
}
check_variant() { # NAME WANT
  local out
  rb put d4 "$SK" "$SANDBOX/v-$1.md" --json "$SANDBOX/pair-$1.json" 2>/dev/null || cp "$SK" "$SANDBOX/v-$1.md"
  out="$(rb check d4 "$SANDBOX/v-$1.md" --json "$SANDBOX/pair-$1.json" 2>&1)"
  grep -q "^$2" <<<"$out" || fail "S1015/pair-$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -2 | tr '\n' '|'))"
}
variant two-pairs 'd[p].append(["x", "y"])' && check_variant two-pairs pair-count
variant second-path 'd["README.md"] = [["x", "y"]]' && check_variant second-path pair-paths
variant new-not-after-anchor 'd[p][0][1] = "X" + d[p][0][1]' && check_variant new-not-after-anchor pair-shape
variant one-paragraph 'o, n = d[p][0]; d[p][0][1] = n[:n.index("\n\n**Run guardrails")]' && check_variant one-paragraph pair-paragraphs
variant no-literal-path 'o, n = d[p][0]; d[p][0][1] = n.replace("printenv", "echo")' && check_variant no-literal-path pair-literal/source-printenv
variant fallback-back 'o, n = d[p][0]; d[p][0][1] = n + " Else readlink the settings file."' && check_variant fallback-back pair-literal/readlink

test_done
