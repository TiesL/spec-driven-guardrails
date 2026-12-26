#!/usr/bin/env bash
# S1078 — Pending workflow changes show the whole question, as the register promises.
# Covers: F3
#
# Amended by #1047 (Decision 59 = B): the answered fixture row of process-model-choice is at (meaning v4), its current version, so it stays a current answer.
# Amended by #1052 (D108; A113 D12): the answered fixture row of release-branch-workflow is at (meaning v3), its current version, and the case checks that each
# answered row is at the version CHANGES.md gives its entry, so a bump moves the row and a row ahead of or behind its entry is named, never silent.
# Amended by #1169 (A146 addendum 2): the answered fixture row of process-multi-agent-roles is at (meaning v5), its current version.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

project="$(fresh_project unanswered)"
touch "$project/check"
chmod +x "$project/check"
printf '%s\n' '{"scripts":{"deploy":"true"}}' > "$project/package.json"

# The first run leaves all applicable entries unanswered. The second enables
# the routing question and checks the existing answers to the wrapped rows.
pending="$SANDBOX/pending"
answered="$SANDBOX/answered"
"$TEST_REPO_ROOT/pending-changes.sh" "$project" > "$pending" || exit 1
cat > "$project/WORKFLOW-ADOPTION.md" <<'ANS'
| Change | Answer | Date | Notes |
|---|---|---|---|
| process-multi-agent-roles | yes | 2026-01-01 | (meaning v5) |
| process-model-choice | yes | 2026-01-01 | (meaning v4) |
| process-grilling-codebase-design-skills | no | 2026-01-01 | |
| release-branch-workflow | yes | 2026-01-01 | (meaning v3) |
ANS
"$TEST_REPO_ROOT/pending-changes.sh" "$project" > "$answered" || exit 1

changes="$TEST_REPO_ROOT/CHANGES.md"
# The premise of "a current answer does not reappear": each answered row above is at the Meaning version its entry has in CHANGES.md.
# (An answer at an older version reappears; an answer ahead of the entry stays quiet, so only this check names that case.)
for pair in process-multi-agent-roles:5 process-model-choice:4 release-branch-workflow:3; do
  id="${pair%%:*}"
  answered_version="${pair##*:}"
  entry_version="$(awk -v h="## $id" '$0==h{on=1; next} on && /^## /{exit} on && /^- \*\*Meaning version:\*\*/{match($0, /[0-9]+/); print substr($0, RSTART, RLENGTH); exit}' "$changes")"
  [ "$entry_version" = "$answered_version" ] || fail "S1078 — the answered row of $id is at (meaning v$answered_version) but its CHANGES.md entry is at v${entry_version:-?}: it is not a current answer"
done
questions="$SANDBOX/questions.tsv"
python3 "$TEST_REPO_ROOT/test/fixtures/changes-question-oracle.py" "$changes" > "$questions" || exit 1
[ -s "$questions" ] || fail "S1078 — no questions read from CHANGES.md"
while IFS= read -r row; do
  id="${row%%$'\t'*}"
  question="${row#*$'\t'}"
  report="$pending"
  if [ "$id" = process-model-routing ]; then report="$answered"; fi
  prefix="  - $id — "
  shown="$(grep "^$prefix" "$report")"
  if [ "$shown" != "$prefix$question" ]; then
    fail "S1078 — $id did not print its complete question"
    printf '    shown:    %s\n    expected: %s\n' "$shown" "$prefix$question" >&2
  fi
  case "$shown" in
    *\?) ;;
    *) fail "S1078 — $id did not end with a question mark" ;;
  esac
done < "$questions"

for id in process-model-choice process-grilling-codebase-design-skills release-branch-workflow; do
  if grep -q "^  - $id — " "$answered"; then
    fail "S1078 — $id appeared again despite a current answer"
  fi
done

expected_header="$(cat <<'HEADER'
- **Question** — closed, answerable with yes/no. It may wrap onto indented
  lines right below it (no blank line); `pending-changes.sh` joins them.
HEADER
)"
header="$(sed -n '/^- \*\*Question\*\* — /{N;p;}' "$changes")"
[ "$header" = "$expected_header" ] || fail "S1078 — the CHANGES.md Question header does not describe the accepted wrapping rule"

# A minimal workflow copy isolates field boundaries from the live register.
workflow="$SANDBOX/workflow"
mkdir -p "$workflow"
cp "$TEST_REPO_ROOT/pending-changes.sh" "$workflow/"
cp -R "$TEST_REPO_ROOT/lib" "$workflow/"
cat > "$workflow/CHANGES.md" <<'CHANGES'
# Adoptable changes

## two-lines

- **Applies if:** always
- **Question:** Does a two-line question
  end before the next field?
  - **Yes means:** This is the next field.

## three-lines

- **Applies if:** always
CHANGES
printf '%s\n' \
  '- **Question:** Does a question over  ' \
  $'\tthree lines end before\t ' \
  '    the blank line?  ' \
  '  ' \
  '  This indented paragraph is outside the question.' >> "$workflow/CHANGES.md"
cat >> "$workflow/CHANGES.md" <<'CHANGES'

## empty-first-line

- **Applies if:** always
- **Question:**
  Does an empty first line add no space?
## end-of-file

- **Applies if:** always
- **Question:** Does the last entry include the whole question
  - even at the end of the file?
CHANGES

fixture_out="$SANDBOX/fixture-out"
"$workflow/pending-changes.sh" "$project" > "$fixture_out" || exit 1
cat > "$SANDBOX/fixture-expected" <<'OUTPUT'
  - two-lines — Does a two-line question end before the next field?
  - three-lines — Does a question over three lines end before the blank line?
  - empty-first-line — Does an empty first line add no space?
  - end-of-file — Does the last entry include the whole question - even at the end of the file?
OUTPUT
sed -n '/^  - /p' "$fixture_out" > "$SANDBOX/fixture-questions"
if ! diff -u "$SANDBOX/fixture-expected" "$SANDBOX/fixture-questions" >&2; then
  fail "S1078 — fixture question text differs from the literal expected output"
fi

test_done
