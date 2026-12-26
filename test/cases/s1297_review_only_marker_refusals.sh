#!/usr/bin/env bash
# S1297 — the sync check refuses a marked heading that a case still claims, a misplaced or malformed marker, and a guard that is unknown, untested, itself marked, the heading's own or named twice; each refusal has an accepting twin, and deleting the case of a named guard turns its dependents red (#1022 AC5; A134 D1, D7a)
# Covers: F32
#
# Seam: check-scenario-file-sync.sh [dir] (exit status and stderr), run on tiny scratch projects built here.
# Every refusal arm is paired with its twin: the same scratch project with the defect fixed, which must
# pass, so a guard that refuses everything fails too. The marker is assembled from the variables below,
# so no line of this file starts with it. The refusal letters are those of A134 D1.5: (a) a heading
# without marker or case, (b) marked and claimed, (c) misplaced, (d) malformed, (e) a duplicated
# heading, (f) an unknown guard, (g) an untested guard, (h) a guard named twice. Line numbers are
# asserted as numbers standing alone in a message (the guard's wording is its own); the (f), (g) and
# (h) messages are asserted as A134 D1.5 words them. The unchanged guard ignores marker lines: it
# accepts a marked and claimed heading and every guard, so arms 1 and 7-12 are red there, and it
# reports a marked heading without a case, so every twin is red there too.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

guard="$TEST_REPO_ROOT/check-scenario-file-sync.sh"
[ -x "$guard" ] || { fail "S1297 — check-scenario-file-sync.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

MARK_PLAIN='**Review-only:** no test case (#1022)'
mark_guard() { printf '**Review-only:** no test case; guarded by %s (#1022)' "$1"; }
MARK_G1="$(mark_guard S1)"

n=0
proj() { n=$((n + 1)); P="$SANDBOX/p$n"; mkdir -p "$P/test/cases"; }
claim() { printf '#!/usr/bin/env bash\n# %s — scratch case\n' "$2" > "$P/test/cases/$1"; }
scen() { printf '%s\n' "$@" > "$P/TEST-SCENARIOS.md"; }
run() { out="$("$guard" "$P" 2>"$SANDBOX/err")"; status=$?; err="$(cat "$SANDBOX/err")"; }
# has_line <text> <number>: the number stands alone in the text (no letter or digit before it, no digit
# after it), as a line number a message names; "S1" does not name line 1.
has_line() { local re="(^|[^0-9A-Za-z])$2(\$|[^0-9])"; [[ $1 =~ $re ]]; }
# refused <arm> "<line numbers>" <needle>...: exit non-zero, every needle in stderr, every number named.
refused() {
  local arm="$1" nums="$2" needle num
  shift 2
  run
  if [ "$status" -eq 0 ]; then fail "S1297/$arm — not refused (exit 0): $out"; return; fi
  for needle in "$@"; do
    case "$err" in *"$needle"*) ;; *) fail "S1297/$arm — stderr lacks '$needle': $err" ;; esac
  done
  for num in $nums; do
    has_line "$err" "$num" || fail "S1297/$arm — stderr does not name line $num: $err"
  done
}
# accepted <arm>: the twin: exit 0 and an empty stderr.
accepted() {
  run
  [ "$status" -eq 0 ] || fail "S1297/$1 — the accepting twin is refused (exit $status): $err"
  [ -z "$err" ] || fail "S1297/$1 — the accepting twin prints on stderr: $err"
}

# Arm 1 (b): a marked heading that a case file still claims, by an exact, a list and a range header.
# The twin removes the case file.
for form in plain guarded; do
  if [ "$form" = plain ]; then M="$MARK_PLAIN"; else M="$MARK_G1"; fi
  proj; claim s1_scratch.sh S1; claim s2_scratch.sh S2
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked and claimed' "$M" '**Covers:** F2'
  refused "1a-$form-exact-header" 4 s2_scratch.sh S2
  rm -f "$P/test/cases/s2_scratch.sh"
  accepted "1a-$form-exact-header-twin"
  proj; claim s1_scratch.sh S1; claim s2_s3_scratch.sh 'S2, S3'
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked, claimed by a list' "$M" '**Covers:** F2' '' '### S3 — marked, claimed by a list' "$M" '**Covers:** F3'
  refused "1b-$form-list-header" "4 8" s2_s3_scratch.sh S2 S3
  rm -f "$P/test/cases/s2_s3_scratch.sh"
  accepted "1b-$form-list-header-twin"
  proj; claim s1_scratch.sh S1; claim s2_s3_scratch.sh S2-S3
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked, claimed by a range' "$M" '**Covers:** F2' '' '### S3 — marked, claimed by a range' "$M" '**Covers:** F3'
  refused "1c-$form-range-header" "4 8" s2_s3_scratch.sh S2 S3
  rm -f "$P/test/cases/s2_s3_scratch.sh"
  accepted "1c-$form-range-header-twin"
done

# Arm 2 (c): the marker, in each form, anywhere but the line right after a heading. Each twin puts it there.
for form in plain guarded; do
  if [ "$form" = plain ]; then M="$MARK_PLAIN"; else M="$MARK_G1"; fi
  proj; claim s1_scratch.sh S1
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — one blank line below the heading' '' "$M" '**Covers:** F2'
  refused "2a-$form-blank-line-between" 6
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — right below the heading' "$M" '' '**Covers:** F2'
  accepted "2a-$form-blank-line-between-twin"
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — below Covers' '**Covers:** F2' "$M"
  refused "2b-$form-below-covers" 6
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — right below the heading' "$M" '**Covers:** F2'
  accepted "2b-$form-below-covers-twin"
  scen '### S1 — claimed' '**Covers:** F1' '' '## A section heading' "$M" '### S2 — after the section heading' '**Covers:** F2'
  refused "2c-$form-under-a-section-heading" 5
  scen '### S1 — claimed' '**Covers:** F1' '' '## A section heading' '### S2 — after the section heading' "$M" '**Covers:** F2'
  accepted "2c-$form-under-a-section-heading-twin"
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — two markers' "$M" "$M" '**Covers:** F2'
  refused "2d-$form-twice-under-one-heading" 6
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — one marker' "$M" '**Covers:** F2'
  accepted "2d-$form-twice-under-one-heading-twin"
  scen "$M" '' '### S1 — claimed' '**Covers:** F1'
  refused "2e-$form-before-the-first-heading" 1
  scen '### S1 — claimed' '**Covers:** F1'
  accepted "2e-$form-before-the-first-heading-twin"
done

# Arm 3 (d): a malformed near miss of the marker line under a heading that no case claims. The twin is the
# exact form it was meant to be (plain for the first seven, guarded for the others).
near() { # <arm> <the near miss> <the exact twin>
  proj; claim s1_scratch.sh S1
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — near miss below' "$2" '**Covers:** F2'
  refused "3-$1" 5 'no test case' 'guarded by'
  scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — exact marker below' "$3" '**Covers:** F2'
  accepted "3-$1-twin"
}
near lower-case-label '**review-only:** no test case (#1022)' "$MARK_PLAIN"
near empty-issue-number '**Review-only:** no test case (#)' "$MARK_PLAIN"
near non-digit-issue-number '**Review-only:** no test case (#x)' "$MARK_PLAIN"
near trailing-space '**Review-only:** no test case (#1022) ' "$MARK_PLAIN"
near missing-no-test-case '**Review-only:** (#1022)' "$MARK_PLAIN"
near single-emphasis '*Review-only:* no test case (#1022)' "$MARK_PLAIN"
near list-mark-in-front '- **Review-only:** no test case (#1022)' "$MARK_PLAIN"
near guard-lower-case-id '**Review-only:** no test case; guarded by s1 (#1022)' "$MARK_G1"
near guard-no-space-after-comma '**Review-only:** no test case; guarded by S1,S3 (#1022)' "$MARK_G1"
near guard-range '**Review-only:** no test case; guarded by S1-S3 (#1022)' "$MARK_G1"
near guard-empty-list '**Review-only:** no test case; guarded by (#1022)' "$MARK_G1"
near guard-trailing-semicolon '**Review-only:** no test case; (#1022)' "$MARK_G1"

# Arm 4: a marked heading does not leak onto the next one; the next, unmarked and unclaimed, is reported.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — unmarked and unclaimed' '**Covers:** F3'
refused 4-no-leak-to-the-next-heading 8 S3
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — marked too' "$MARK_PLAIN" '**Covers:** F3'
accepted 4-no-leak-to-the-next-heading-twin

# Arm 5 (e): a duplicated heading under a marker is still reported; a marker never suppresses it.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked' "$MARK_PLAIN" '**Covers:** F2' '' '### S2 — the same heading again' "$MARK_PLAIN" '**Covers:** F2'
refused 5-duplicate-heading-under-a-marker "4 8" 'S2 appears more than once'
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — marked' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — another heading' "$MARK_PLAIN" '**Covers:** F3'
accepted 5-duplicate-heading-under-a-marker-twin

# Arm 6: prose that merely says "review only", or holds the label in the middle of a line, is not reported.
proj; claim s1_scratch.sh S1; claim s2_scratch.sh S2
scen '### S1 — claimed' '**Covers:** F1' '- Then: the scenario is review only until a case file exists.' '- Limit: a note that mentions Review-only: in the middle of a sentence.' '' '### S2 — claimed too' '**Covers:** F2'
accepted 6-prose-review-only-is-not-a-marker

# Arm 7 (f): a guard that names an ID with no heading. The twin adds the heading and its case.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — guarded by a missing heading' "$(mark_guard S99)" '**Covers:** F2'
refused 7-guard-without-a-heading 4 'line 4 (### S2) is guarded by S99, but there is no ### S99 heading'
claim s99_scratch.sh S99
scen '### S1 — claimed' '**Covers:** F1' '' '### S99 — the guard' '**Covers:** F99' '' '### S2 — guarded' "$(mark_guard S99)" '**Covers:** F2'
accepted 7-guard-without-a-heading-twin

# Arm 8 (g): a guard whose heading no case claims (that heading is reported on its own account too).
# The twin adds the case.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S5 — a heading no case claims' '**Covers:** F5' '' '### S2 — guarded by it' "$(mark_guard S5)" '**Covers:** F2'
refused 8-guard-without-a-case 7 'line 7 (### S2) is guarded by S5, but no test/cases file claims S5'
claim s5_scratch.sh S5
accepted 8-guard-without-a-case-twin

# Arm 9 (g): a guard that is itself marked has no case file. The twin names a claimed guard instead.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S5 — itself marked' "$MARK_PLAIN" '**Covers:** F5' '' '### S2 — guarded by a marked heading' "$(mark_guard S5)" '**Covers:** F2'
refused 9-guard-that-is-itself-marked 8 'line 8 (### S2) is guarded by S5, but no test/cases file claims S5'
scen '### S1 — claimed' '**Covers:** F1' '' '### S5 — itself marked' "$MARK_PLAIN" '**Covers:** F5' '' '### S2 — guarded by a claimed heading' "$MARK_G1" '**Covers:** F2'
accepted 9-guard-that-is-itself-marked-twin

# Arm 10 (g): a heading that names itself; with no case of its own it is no tested guard, and so no cycle passes.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — guarded by itself' "$(mark_guard S2)" '**Covers:** F2'
refused 10-self-reference 4 'line 4 (### S2) is guarded by S2, but no test/cases file claims S2'
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — guarded by S1' "$MARK_G1" '**Covers:** F2'
accepted 10-self-reference-twin

# Arm 11 (h): an ID named twice in one marker. The twin names two different claimed IDs.
proj; claim s1_scratch.sh S1; claim s3_scratch.sh S3
scen '### S1 — claimed' '**Covers:** F1' '' '### S3 — claimed' '**Covers:** F3' '' '### S2 — guard named twice' "$(mark_guard 'S1, S1')" '**Covers:** F2'
refused 11-guard-named-twice 7 'line 7 (### S2) names S1 twice'
scen '### S1 — claimed' '**Covers:** F1' '' '### S3 — claimed' '**Covers:** F3' '' '### S2 — two guards' "$(mark_guard 'S1, S3')" '**Covers:** F2'
accepted 11-guard-named-twice-twin

# Arm 12 (g), the dangling arm: an accepted guarded marker, then the case that claims its guard is deleted.
# The dependent heading is reported by line and by the ID that is gone; restoring the case file accepts it again.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — guarded by S1' "$MARK_G1" '**Covers:** F2'
accepted 12-before-the-guard-case-is-deleted
rm -f "$P/test/cases/s1_scratch.sh"
refused 12-the-guard-case-is-deleted 4 'line 4 (### S2) is guarded by S1, but no test/cases file claims S1'
claim s1_scratch.sh S1
accepted 12-the-guard-case-is-back

test_done
