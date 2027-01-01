#!/usr/bin/env bash
# S336 — CHANGES.md offers the advance-approval rule through one new entry, and fresh adoption lists it as pending (#516 Part 3; A43)
# Covers: F55
#
# Seam: CHANGES.md through lib/changes.sh (the parser adopt.sh and
# pending-changes.sh share) and a fresh adoption. The fresh-adoption expected
# list itself is R2's (r2_pending_after_fresh_adoption.sh), updated with it.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

R="$TEST_REPO_ROOT"
C="$R/CHANGES.md"

sandbox_create
trap sandbox_destroy EXIT

id=process-advance-merge-approval
[ "$(grep -c "^## $id\$" "$C")" = 1 ] || fail "S336 — CHANGES.md has no single '## $id' entry"
entry="$(awk -v h="## $id" '$0==h{on=1; next} on && /^(## |---)/{exit} on{print}' "$C")"
q="$(grep -m1 '^- \*\*Question:\*\*' <<<"$entry")"
[ -n "$q" ] || fail "S336 — no Question line"
grep -q '?$' <<<"$q" || fail "S336 — the Question is not one closed line ending in '?': $q"
grep -qx -- '- \*\*Default:\*\* question' <<<"$entry" || fail "S336 — Default is not 'question'"
grep -qx -- '- \*\*Applies if:\*\* always' <<<"$entry" || fail "S336 — Applies if is not 'always'"
yes_means="$(awk '/^- \*\*Yes means:\*\*/{on=1} on && /^- \*\*Reaches session:\*\*/{exit} on{print}' <<<"$entry" | tr '\n' ' ' | tr -s ' ')"
for x in "in advance" "lapses" "gh pr update-branch" "hooks/git-guardrails" "regardless of this answer" "#511"; do
  grep -qF -- "$x" <<<"$yes_means" || fail "S336 — Yes means lacks '$x'"
done
grep -q '^- \*\*Reaches session:\*\* always-loaded: WORKFLOW.md' <<<"$entry" || fail "S336 — Reaches session must name always-loaded: WORKFLOW.md"
grep -q '^- \*\*PR:\*\* https://' <<<"$entry" || fail "S336 — no PR link"

# The advance-approval slice leaves meanings unchanged. The separately approved
# #663 exceptions were process-multi-agent-roles v2 -> v3 and release-branch-workflow v2.
# #679 separately approves process-multi-agent-roles v3 -> v4; #735 approves two more (below), #1047 process-model-choice 3 -> 4, and #1052 (D108; A113 D12)
# release-branch-workflow 2 -> 3, and #1169 (Decision 226; A146 addendum 2) process-multi-agent-roles v4 -> v5. #1226 (D244)
# approves one change within v5: #1022's duties are named in that field, and nothing else changes. Retain all other pins.
base_ref="$(git -C "$R" merge-base HEAD origin/main 2>/dev/null)"
if [ -n "$base_ref" ]; then
  python3 - "$R" "$base_ref" <<'PY_CHECK' || fail "S336 — unapproved Meaning version change"
import pathlib, re, subprocess, sys
def versions(text):
    return {part.split('\n', 1)[0]: re.findall(r'^- \*\*Meaning version:\*\*.*(?:\n[ \t]+.*)*', part, re.M)
            for part in text.split('\n## ')[1:] if '**Meaning version:**' in part}
root, base = sys.argv[1:]
old = versions(subprocess.check_output(['git', '-C', root, 'show', base + ':CHANGES.md'], text=True))
new = versions((pathlib.Path(root) / 'CHANGES.md').read_text())
key = 'process-multi-agent-roles'
previous, current = old.pop(key), new.pop(key)
assert len(current) == 1
assert re.match(r'- \*\*Meaning version:\*\* 5 — #1169 [\s\S]*#645[\s\S]*#646', current[0]), (key, current)
if previous != current:  # #1169 (Decision 226): v4 -> v5, once; the #663 and #679 deltas are in the base.
    assert len(previous) == 1, (key, previous)
    if not re.match(r'- \*\*Meaning version:\*\* 4(?: |$)', previous[0]):
        # #1226 (D244): on a v5 base the only approved change is this added text; line wrapping is free.
        d244 = ('#1022 adds duties for the rule in `write-spec`, "Which criteria get a test": '
                'QA sorts each criterion by it and records the group and the guard (and for group C '
                "adds the rule-check row or the gate's test); the Reviewer reports a wrong group, or "
                'a guard that does not cover the effect, as a `test` finding. ')
        words = ' '.join(current[0].split())
        assert words.count(d244) == 1 and words.replace(d244, '') == ' '.join(previous[0].split()), (key, previous, current)
key = 'release-branch-workflow'
previous, current = old.pop(key, []), new.pop(key, [])
# #1052 (D108; A113 D12) approves release-branch-workflow 2 -> 3 for the sync route; its base on `origin/main` is #663's 2 (AC8's implicit v1 -> v2 is history).
assert len(current) == 1 and re.match(r'- \*\*Meaning version:\*\* 3 — #1052.+', current[0])
assert previous == current or not previous or (len(previous) == 1 and re.match(r'- \*\*Meaning version:\*\* 2(?: |$)', previous[0]))
# #735 (A97 "Meaning versions", addendum 4 finding 3) separately approves two moves, each with exactly one
# Meaning-version line and once only: quality-review-before-merge 4 -> 5 and process-model-choice 2 -> 3.
# #1047 (Decision 59 = B; A96 addendum 1 Decision 8) approves one more, process-model-choice 3 -> 4, for the Review provider order.
for key, was, now in (('quality-review-before-merge', '4', '5'), ('process-model-choice', '3', '4')):
    previous, current = old.pop(key, []), new.pop(key, [])
    assert len(current) == 1 and re.match(r'- \*\*Meaning version:\*\* ' + now + r'(?: |$)', current[0]), (key, current)
    assert previous == current or (len(previous) == 1 and re.match(r'- \*\*Meaning version:\*\* ' + was + r'(?: |$)', previous[0])), (key, previous)
assert old == new, (old, new)
PY_CHECK
fi

# A fresh adoption lists it as pending (question default, never seeded).
project="$(fresh_project fresh)"
adopt "$project"
pend="$(pending_ids "$project")"
grep -qx "$id" <<<"$pend" || fail "S336 — a fresh adoption does not list $id as pending"
seeded="$(seeded_ids "$project")"
grep -qx "$id" <<<"$seeded" && fail "S336 — $id was seeded at adoption (Default question must never seed)"

test_done
