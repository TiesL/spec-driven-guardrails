#!/usr/bin/env bash
# S1413 — the shared rule check's row s1014.2 refuses each of the five forbidden fallbacks added to the literal-path paragraph, by its own name, and accepts a harmless sentence and near-miss words (#1198 AC3; A166 addendum 1)
# Covers: F9, F37
#
# Seam: test/fixtures/critical-rules.py check --root <scratch root> --table <scratch table> (exit status and
# stderr). The scratch root holds a copy of the live skills/role-contracts/SKILL.md, made here at run time and
# never stored; the scratch table holds the header and the live rows s1014.1 and s1014.2, cut from the live table
# without change, so the case reads the live pattern and holds no copy of it. S1298's controls delete, reverse or
# reword the matched span of a row, so none of them sees the lookahead of s1014.2 weakened or dropped; the five
# mutants here do. Each mutant is the copy with one sentence appended to the end of the paragraph (its last words,
# "naming the script.", replaced once, so a paragraph that is reworded there fails the case by name with
# "the plant failed: <label>"), and each sentence carries exactly one of the five forms: readlink, find,
# .guardrails/source, a Codex branch, a read of a file in the checkout. Each must exit 1, name s1014.2 and not
# s1014.1. The two twins (a harmless sentence; a sentence with near-miss words such as "Finding") must exit 0, so a
# row that refuses everything fails here, and so does a form that is a substring and not a whole word.
# No git, no network, no model; every copy is made in $SANDBOX, outside any repository.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

CR="$TEST_REPO_ROOT/test/fixtures/critical-rules.py"
TABLE="$TEST_REPO_ROOT/test/fixtures/critical-rules.tsv"
SKILL_REL="skills/role-contracts/SKILL.md"
SKILL="$TEST_REPO_ROOT/$SKILL_REL"
[ -f "$CR" ] && [ -f "$TABLE" ] && [ -f "$SKILL" ] || { fail "S1413 — critical-rules.py, critical-rules.tsv or SKILL.md is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# cr <args...>: runs the checker; sets out, err, status.
cr() {
  out="$(python3 -I "$CR" "$@" 2>"$SANDBOX/err")"
  status=$?
  err="$(cat "$SANDBOX/err")"
}
has() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

# once <old> <new>: stdin to stdout with the first <old> replaced by <new>; exit 0 when <old> occurs exactly once,
# 1 otherwise (macOS bash 3.2 mangles a quoted replacement in ${t/old/new}, so the edit is done in Python, as S1298's
# case does). It edits only the scratch copies of this case.
ONCE="$SANDBOX/once.py"
cat > "$ONCE" <<'ONCE_PY'
import os
import sys

old, new = os.fsencode(sys.argv[1]), os.fsencode(sys.argv[2])
text = sys.stdin.buffer.read()
sys.stdout.buffer.write(text.replace(old, new, 1))
sys.exit(0 if old and text.count(old) == 1 else 1)
ONCE_PY
once() { python3 -I "$ONCE" "$@"; }

# The scratch table: the header and the live rows s1014.1 and s1014.2, unchanged.
ST="$SANDBOX/table.tsv"
awk -F'\t' 'NR == 1 || $1 == "s1014.1" || $1 == "s1014.2"' "$TABLE" > "$ST"
[ "$(grep -c . "$ST")" -eq 3 ] || { fail "S1413 — the live table does not hold exactly the rows s1014.1 and s1014.2 (found $(($(grep -c . "$ST") - 1)) of 2)"; test_done; }

# The scratch roots: R0 is the unchanged copy; each mutant and twin gets its own.
R0="$SANDBOX/r0"
mkdir -p "$R0/skills/role-contracts" || { fail "S1413 — the scratch root could not be made"; test_done; }
cp "$SKILL" "$R0/$SKILL_REL" || { fail "S1413 — the live SKILL.md could not be copied"; test_done; }

# The control: the unchanged copy satisfies both rows, so the table is satisfiable.
cr check --root "$R0" --table "$ST"
[ "$status" -eq 0 ] || fail "S1413/control — the unchanged copy is refused (exit $status): $err"

KEY='naming the script.'

# plant <name> <sentence>: R is a copy with <sentence> appended to the paragraph; sets R, or returns 1 and fails.
plant() {
  R="$SANDBOX/r-$1"
  mkdir -p "$R/skills/role-contracts"
  if ! once "$KEY" "$KEY $2" < "$SKILL" > "$R/$SKILL_REL"; then
    fail "S1413 — the plant failed: $1 ('$KEY' does not occur exactly once in SKILL.md)"
    return 1
  fi
}

# refused <name> <sentence>: the paragraph with the sentence is refused by s1014.2 and not by s1014.1.
refused() {
  plant "$1" "$2" || return
  cr check --root "$R" --table "$ST"
  if [ "$status" -eq 0 ]; then
    fail "S1413/$1 — not refused (exit 0): the row s1014.2 lets '$2' through"
    return
  fi
  has "$err" 'critical-rules: s1014.2: ' || fail "S1413/$1 — stderr does not name s1014.2: $err"
  has "$err" 'critical-rules: s1014.1: ' && fail "S1413/$1 — stderr names s1014.1, which holds presence and not this form: $err"
  echo "CAUGHT: S1413 [s1014.2] $1 -> $(printf '%s' "$err" | head -n 1 | cut -c1-120)"
}

# accepted <name> <sentence>: the paragraph with the sentence passes both rows.
accepted() {
  plant "$1" "$2" || return
  cr check --root "$R" --table "$ST"
  [ "$status" -eq 0 ] || fail "S1413/$1 — the twin is refused (exit $status): $err"
}

# The five forms, one sentence each, each carrying exactly one form.
refused readlink 'If that prints nothing, run readlink on .claude/settings.json.'
refused find 'Else find the path with find.'
refused guardrails-source 'Else read .guardrails/source.'
refused codex 'Codex roles do something else.'
refused checkout-read 'Or cat a file in the checkout.'

# The accepting twins.
accepted twin-harmless 'Name the script in the report.'
accepted twin-near-miss "Finding the path is the dispatcher's job."

test_done
