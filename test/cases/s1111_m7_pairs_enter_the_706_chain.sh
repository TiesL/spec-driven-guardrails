#!/usr/bin/env bash
# S1111 — the twelve literal pairs of the M7 rule text and, after them, the seven pairs of the accepted rule text of A108 addendum 9 (Decision 77(a): the evidence, move and receipt paragraphs and the four edits they make necessary) enter the S725 chain as exact count-1 pairs in backlog-1065-substitutions.json, and SKILL.md carries each new text once (#1065 AC6, AC7, AC11, AC12; A108 addendum 1 M7, Decision 83; addendum 9 Decision 77(a))
# Covers: F89, F90
#
# Seam: test/fixtures/backlog-1065-substitutions.json, the AMENDMENT_CHAIN of
# test/fixtures/wip-706-substitutions.py, the literal blocks of M7 in ARCHITECTURE.md and the bytes of
# skills/role-contracts/SKILL.md, through test/fixtures/m7-chain-1065.py.
# The pair file changes only SKILL.md, with twelve pairs in the order of the M7 blocks, and each pair equals
# its block byte for byte (the accepted wording of Decision 83 is the oracle, never a copy in this case).
# No new text names after-merge:, pipeline-done:, scope=pipeline or active:pipeline-open. The chain lists
# #1065 directly after #1047 and directly before #981; the composed table and #767's Link 2 pair apply to the
# historical base and the result is the real file. The real file carries each new text once and no old text
# outside it: that is the red part until the Developer writes the accepted text. S725, S626, S659, S819 and
# S849, the whole-file freezes of SKILL.md, move with the pair (S849 holds the #1065 link, added by this item).
# If the maintainer changes the words, ARCHITECTURE.md M7 and the pair file change together.
#
# A108 addendum 9 (Decision 77(a), the accepted rule text; the disposition table has S1110/S1111 pin and compose the accepted literal rule
# changes through the existing freeze chain): seven pairs follow the twelve, labelled A9a to A9g. A9e, A9f and A9g carry the three
# paragraphs of the blockquote under "Decision 77(a), exact rule text" in ARCHITECTURE.md byte for byte (the evidence paragraph in front of
# "Checks", the move paragraph as the new "Removal", the receipt paragraph in front of "Order at a child's merge"), compared with the
# blockquote itself, never with a copy; A9a to A9d are the four small edits those paragraphs make necessary (the stash check without the
# disposition clause and the drop, the line form of resource-removed:, steps (2) and (3) of "Cleanup after the merge"). A later pair may
# rewrite a clause that an earlier pair wrote (A9c and A9d rewrite two clauses of E6), so the real file carries the earlier text as the
# later pairs left it. Red until the Developer writes the text: the file still holds the old Removal block and the old clauses.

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

# Positive control: the real files with the pairs applied pass every check (the seam is satisfiable, and
# each old text is unique in the file as it is today). The control tree is a repository too, with the real
# repository's objects borrowed through GIT_ALTERNATE_OBJECT_DIRECTORIES, so that the whole-file comparison
# with the historical base (chain-freeze) runs in the control as well. Without a repository that check is
# skipped, and a comparison that could never turn green would go unseen.
objects="$(git -C "$R" rev-parse --git-path objects)"
case "$objects" in /*) ;; *) objects="$R/$objects" ;; esac
export GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
T="$SANDBOX/tree"
err="$(chain apply "$R" "$T" 2>&1)" || fail "S1111/control — the pairs could not be applied to a copy: $err"
git init -q "$T" || fail "S1111/control — the control tree could not be made a repository"
p="$(chain check "$T" 2>&1)"
[ -z "$p" ] || fail "S1111/control — the real file with the pairs applied does not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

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
variant old-reworded pair-literal/E5c
variant new-reworded pair-literal/E6
variant new-byte pair-literal/E1
variant swapped pair-literal/E1
variant forbidden-token pair-forbidden/E7
variant accepted-reworded pair-literal/A9f

# File controls: the copy with the pairs applied, then one thing broken at a time.
mutate() { # NAME WANT FILE PYEXPR on the text t of one file of a copy of the applied tree
  local d="$SANDBOX/m-$1" out line
  rm -rf "$d"
  cp -R "$T" "$d"
  python3 -I - "$d" "$3" "$4" <<'PY' || { fail "S1111/$1 — the plant failed"; return; }
import os, sys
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
# shellcheck disable=SC2016
mutate new-twice "file-carries/E3a: SKILL.md holds the #1065 text 2 times" "$SK" \
  't = t + "\n`unrecorded`: reported with evidence, grouped, never removed by this rule.\n"'
# shellcheck disable=SC2016
mutate old-back "file-carries/E5b: SKILL.md still holds the old text" "$SK" \
  't = t + "\nother `*.lock` under the git directory;\n"'
# shellcheck disable=SC2016
mutate new-byte-in-file "file-carries/E8: SKILL.md holds the #1065 text 0 times" "$SK" \
  't = t.replace("and read its `evidence` and `at-stake` lines.", "and read its `evidence` and `at-stake` line.", 1)'
# shellcheck disable=SC2016
mutate extra-line-in-file "chain-freeze: SKILL.md is not the historical base plus every sanctioned pair" "$SK" \
  't = t + "\nA line that no pair of the chain sanctions.\n"'
# The registration: the chain lists #1065 directly before #981, and its entry is the pair file.
mutate chain-without-1065 "chain-registration: #1065 is not in AMENDMENT_CHAIN" "$CH" \
  't = t.replace("                   (1065, AMENDMENTS_1065),\n", "", 1)'
mutate chain-1065-after-981 "chain-registration: #1065 must sit directly after #1047 and directly before #981" "$CH" \
  't = t.replace("(1065, AMENDMENTS_1065),\n                   (981, AMENDMENTS_981))", "(981, AMENDMENTS_981),\n                   (1065, AMENDMENTS_1065))", 1)'
mutate chain-entry-not-the-pair-file "the #1065 entry of AMENDMENT_CHAIN is not the pair file" "$CH" \
  't = t.replace("(1065, AMENDMENTS_1065)", "(1065, {})", 1)'

test_done
