#!/usr/bin/env bash
# S1111 — the accepted rule text of Decision 149 (the whole subsection "Temporary role resources") enters the S725 chain as one exact count-1 pair in backlog-1065-substitutions.json, equal to the accepted text byte for byte, and SKILL.md carries it once (#1065 AC6, AC7, AC11, AC12; A108 addendum 10, Decision 149; the twelve M7 and seven addendum 9 pairs are retired)
# Covers: F89, F90
#
# Seam: test/fixtures/backlog-1065-substitutions.json, the AMENDMENT_CHAIN of
# test/fixtures/wip-706-substitutions.py, the accepted text test/fixtures/temporary-role-resources-149.txt and the bytes of
# skills/role-contracts/SKILL.md, through test/fixtures/m7-chain-1065.py (the file keeps its name).
# Decision 149 (the maintainer's "149: yes accept") replaced the whole subsection by the text of the Architect's card
# (https://github.com/TiesL/spec-driven-guardrails/pull/1071#issuecomment-7912383823). The pair file changes only SKILL.md, with
# one pair: the old text is the subsection as the chain composes it before #1065, the new text is the accepted text, and it equals the
# oracle file byte for byte (the oracle is a verbatim copy of the card, never a copy in this case, with one change: Decision 156,
# the maintainer's "156: 1", makes the **Report.** paragraph run `$SPEC_DRIVEN_GUARDRAILS_DIR/role-resources.sh`, not the bare
# name, because S162 found that the bare name does not resolve in an adopter installation; the pair file and the oracle carry it
# together, and SKILL.md is red here until the Developer applies it). No new text names after-merge:,
# pipeline-done:, scope=pipeline or active:pipeline-open. The chain lists #1065 once, as the pair file, before #981's link, which
# stays last, with no entry between them that carries a pair for SKILL.md (A108 addendum 10 amendment 2, Decision 177: the place is
# a property; no neighbour is named, because #1052's S1189 holds the slot directly before #981);
# the composed table and #767's Link 2 pair apply to the historical base and the result is the real file. The real file carries the
# new text once and no old text outside it: that is the red part until the Developer writes the accepted text. S725, S626, S659,
# S819 and S849, the whole-file freezes of SKILL.md, move with the pair (S849 holds the #1065 link, with one pair now).
# The M7 and addendum 9 pairs (nineteen) edited text that the accepted wording replaces; none of their new texts survives in it, and a
# pair that holds the whole old subsection cannot follow them (the omission control of the chain applies every pair but one), so
# they are retired with the text they edited. If the maintainer changes the words, the oracle file and the pair file change together.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
C="$R/test/fixtures/m7-chain-1065.py"
chain() { python3 -I "$C" "$@"; }

# The real tree: every problem is a failure (red until the Developer writes the accepted text).
p="$(chain check "$R" 2>&1)" || fail "S1111 — the seam could not read the tree: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "S1111 — $line"; done <<<"$p"
fi

# Positive control: the real files with the file that the chain composes in place of SKILL.md pass every check (the seam is
# satisfiable, and the old text is unique in the historical text). The control tree is a repository too, with the real
# repository's objects borrowed through GIT_ALTERNATE_OBJECT_DIRECTORIES, so that the whole-file comparison with the historical
# base (chain-freeze) runs in the control as well. Without a repository that check is skipped, and a comparison that could never
# turn green would go unseen.
objects="$(git -C "$R" rev-parse --git-path objects)"
case "$objects" in /*) ;; *) objects="$R/$objects" ;; esac
export GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
T="$SANDBOX/tree"
err="$(chain apply "$R" "$T" 2>&1)" || fail "S1111/control — the pair could not be applied to a copy: $err"
git init -q "$T" || fail "S1111/control — the control tree could not be made a repository"
p="$(chain check "$T" 2>&1)"
[ -z "$p" ] || fail "S1111/control — the real file with the pair applied does not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

# Pair-file controls: each variant is reported by name.
variant() { # NAME WANT: the variant's problems hold a line that contains WANT
  local out line
  out="$(chain variant "$R" "$1" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1111 pair-file variant $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1111/pair-$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
variant second-path pair-paths
variant missing-pair pair-count
variant extra-pair pair-count
variant new-reworded pair-literal/D149
variant new-byte pair-literal/D149
variant forbidden-token pair-forbidden/D149

# File controls: the copy with the pair applied, then one thing broken at a time.
mutate() { # NAME WANT FILE PYEXPR on the text t of one file of a copy of the applied tree (root = the copy)
  local d="$SANDBOX/m-$1" out line
  rm -rf "$d"
  cp -R "$T" "$d"
  python3 -I - "$d" "$3" "$4" <<'PY' || { fail "S1111/$1 — the plant failed"; return; }
import json, os, sys
root, rel, expr = sys.argv[1:4]
p = os.path.join(root, rel)
t = open(p, encoding="utf-8").read()
before = t
exec(expr)
assert t != before, "the plant changed nothing"
open(p, "w", encoding="utf-8").write(t)
PY
  out="$(chain check "$d" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1111 $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1111/$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
SK=skills/role-contracts/SKILL.md
CH=test/fixtures/wip-706-substitutions.py
PF=test/fixtures/backlog-1065-substitutions.json
OR=test/fixtures/temporary-role-resources-149.txt
# shellcheck disable=SC2016
mutate new-twice "file-carries/D149: SKILL.md holds the #1065 text 2 times" "$SK" \
  't = t + "\n" + open(os.path.join(root, "test/fixtures/temporary-role-resources-149.txt"), encoding="utf-8").read()'
# shellcheck disable=SC2016
mutate old-back "file-carries/D149: SKILL.md still holds the old text" "$SK" \
  't = t + "\n" + json.load(open(os.path.join(root, "test/fixtures/backlog-1065-substitutions.json"), encoding="utf-8"))["changes"]["skills/role-contracts/SKILL.md"][0][0]'
# shellcheck disable=SC2016
mutate new-byte-in-file "file-carries/D149: SKILL.md holds the #1065 text 0 times" "$SK" \
  't = t.replace("Cleanup never empties Trash.", "Cleanup never empties the Trash.", 1)'
# shellcheck disable=SC2016
mutate extra-line-in-file "chain-freeze: SKILL.md is not the historical base plus every sanctioned pair" "$SK" \
  't = t + "\nA line that no pair of the chain sanctions.\n"'
# the oracle and the pair file are two copies of one text: either one reworded is reported
mutate oracle-reworded "pair-literal/D149: new differs from the accepted text" "$OR" \
  't = t.replace("They stay in place.", "They stay put.", 1)'
mutate old-reworded-in-pair-file "chain-controls: the composed table and Link 2 do not apply to the historical base" "$PF" \
  't = t.replace("Only the orchestrator removes a temporary role resource", "Only the manager removes a temporary role resource", 1)'
# The registration (rule C1(c)): the chain lists #1065 once, as the pair file, before #981's link, and no entry between them
# carries a pair for SKILL.md. No plant names a neighbour of #1065: each searches #1065's own line, or the end of the tuple
# (#981 stays last).
mutate chain-without-1065 "chain-registration: #1065 is not in AMENDMENT_CHAIN" "$CH" \
  't = t.replace("                   (1065, AMENDMENTS_1065),\n", "", 1)'
mutate chain-1065-twice "chain-registration: #1065 is listed 2 times in AMENDMENT_CHAIN, expected once" "$CH" \
  't = t.replace("                   (1065, AMENDMENTS_1065),\n", "                   (1065, AMENDMENTS_1065),\n                   (1065, AMENDMENTS_1065),\n", 1)'
mutate chain-1065-after-981 "chain-registration: #1065 must be listed before #981" "$CH" \
  't = t.replace("                   (1065, AMENDMENTS_1065),\n", "", 1).replace("(981, AMENDMENTS_981))", "(981, AMENDMENTS_981),\n                   (1065, AMENDMENTS_1065))", 1)'
# A link of another work item, with a pair for SKILL.md, planted directly after #1065's own line: the pair of such a link
# would apply to SKILL.md between #1065 and #981. Its old text is held by no pair of the chain, so the chain still loads.
mutate chain-skill-pair-between "chain-registration: the entry of #1999 between #1065 and #981 carries a pair for skills/role-contracts/SKILL.md" "$CH" \
  "t = t.replace('(1065, AMENDMENTS_1065),\n', '(1065, AMENDMENTS_1065),\n                   (1999, {\'skills/role-contracts/SKILL.md\': [[\'a line that no pair of the chain holds\', \'a line that no pair of the chain holds, changed\']]}),\n', 1)"
mutate chain-entry-not-the-pair-file "the #1065 entry of AMENDMENT_CHAIN is not the pair file" "$CH" \
  't = t.replace("(1065, AMENDMENTS_1065)", "(1065, {})", 1)'

test_done
