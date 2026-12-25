#!/usr/bin/env bash
# S1296 — a heading whose next line is the review-only marker, plain or naming claimed guards, needs no claiming case file, and the sync check counts it (#1022 AC5; A134 D1, D7a)
# Covers: F32
#
# Seam: check-scenario-file-sync.sh [dir] (exit status, stderr, the success line), run on tiny scratch
# projects built here (a TEST-SCENARIOS.md and a test/cases/ directory), so each arm costs a few
# milliseconds and no repository copy. The marker is assembled from the variables below, so no line of
# this file starts with it. Each arm states what the unchanged guard (the one before #1022) does with it:
# it ignores a marker line, so a marked heading with no claiming file is reported (arms 1-4 and 7-10
# are red there) and an unmarked tree prints the old success line (arms 5 and 6 are green there).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

guard="$TEST_REPO_ROOT/check-scenario-file-sync.sh"
[ -x "$guard" ] || { fail "S1296 — check-scenario-file-sync.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

OLD_LINE='check-scenario-file-sync: every test/cases file and TEST-SCENARIOS.md heading correspond 1:1.'
count_line() { printf 'check-scenario-file-sync: every test/cases file and TEST-SCENARIOS.md heading correspond 1:1; %s review-only (no case file), %s name a guard.' "$1" "$2"; }
MARK_PLAIN='**Review-only:** no test case (#1022)'
mark_guard() { printf '**Review-only:** no test case; guarded by %s (#1022)' "$1"; }

n=0
# proj: a fresh scratch project; sets P.
proj() { n=$((n + 1)); P="$SANDBOX/p$n"; mkdir -p "$P/test/cases"; }
# claim <file> <header IDs>: a case file whose line 2 claims the IDs.
claim() { printf '#!/usr/bin/env bash\n# %s — scratch case\n' "$2" > "$P/test/cases/$1"; }
# scen <line>...: TEST-SCENARIOS.md, one argument per line (an empty argument is a blank line).
scen() { printf '%s\n' "$@" > "$P/TEST-SCENARIOS.md"; }
# scen_crlf <line>...: the same with CRLF line ends.
scen_crlf() { printf '%s\r\n' "$@" > "$P/TEST-SCENARIOS.md"; }
# run: the guard on P; sets out, err, status.
run() { out="$("$guard" "$P" 2>"$SANDBOX/err")"; status=$?; err="$(cat "$SANDBOX/err")"; }
# accepts <arm> <expected stdout>: exit 0, empty stderr, exactly the expected success line.
accepts() {
  run
  [ "$status" -eq 0 ] || fail "S1296/$1 — exit $status, expected 0: $err"
  [ -z "$err" ] || fail "S1296/$1 — stderr is not empty: $err"
  [ "$out" = "$2" ] || fail "S1296/$1 — success line is '$out', expected '$2'"
}

# Arm 1: a plain marked heading with no case file.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — review only' "$MARK_PLAIN" '**Covers:** F2'
accepts 1-plain-marker "$(count_line 1 0)"

# Arm 2: the S464 shape, a blank line between the heading and Covers; the marker is still the next line.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — blank line after the marker' "$MARK_PLAIN" '' '**Covers:** F2'
accepts 2-blank-line-after-marker "$(count_line 1 0)"

# Arm 3: two plain markers count 2; a plain and a guarded one count 2 and 1.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — one' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — two' "$MARK_PLAIN" '**Covers:** F3'
accepts 3-two-plain-markers "$(count_line 2 0)"
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — plain' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — guarded' "$(mark_guard S1)" '**Covers:** F3'
accepts 3b-plain-and-guarded "$(count_line 2 1)"

# Arm 4: a CRLF file with a plain marker.
proj; claim s1_scratch.sh S1
scen_crlf '### S1 — claimed' '**Covers:** F1' '' '### S2 — review only' "$MARK_PLAIN" '**Covers:** F2'
accepts 4-crlf-plain-marker "$(count_line 1 0)"

# Arm 5: no marker anywhere, every heading claimed: the old success line, byte for byte.
proj; claim s1_scratch.sh S1; claim s2_scratch.sh S2
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — claimed too' '**Covers:** F2'
accepts 5-no-marker-old-line "$OLD_LINE"

# Arm 6 (the twin of a marked, claimed heading): the marker is removed and a case claims the ID.
proj; claim s1_scratch.sh S1; claim s2_scratch.sh S2
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — had a marker, now has a case' '**Covers:** F2'
accepts 6-case-without-marker-no-count "$OLD_LINE"

# Arm 7: a guarded marker naming one claimed ID.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — guarded' "$(mark_guard S1)" '**Covers:** F2'
accepts 7-guarded-one-id "$(count_line 1 1)"

# Arm 8: a list of two claimed IDs, in either order (the order is free).
proj; claim s1_scratch.sh S1; claim s3_scratch.sh S3
scen '### S1 — claimed' '**Covers:** F1' '' '### S3 — claimed' '**Covers:** F3' '' '### S2 — guarded by two' "$(mark_guard 'S1, S3')" '**Covers:** F2'
accepts 8-guarded-two-ids "$(count_line 1 1)"
proj; claim s1_scratch.sh S1; claim s3_scratch.sh S3
scen '### S1 — claimed' '**Covers:** F1' '' '### S3 — claimed' '**Covers:** F3' '' '### S2 — guarded by two' "$(mark_guard 'S3, S1')" '**Covers:** F2'
accepts 8b-guarded-two-ids-other-order "$(count_line 1 1)"

# Arm 9: a CRLF file with a guarded marker, and the guard claimed through a range header.
proj; claim s3_s5_scratch.sh S3-S5
scen_crlf '### S3 — claimed by the range' '**Covers:** F3' '' '### S4 — claimed by the range' '**Covers:** F4' '' '### S5 — claimed by the range' '**Covers:** F5' '' '### S2 — guarded' "$(mark_guard S4)" '**Covers:** F2'
accepts 9-crlf-guarded-marker-range-guard "$(count_line 1 1)"

# Arm 10: the marker counts are the only addition; with markers and a refusal-free tree stdout is that one line.
proj; claim s1_scratch.sh S1
scen '### S1 — claimed' '**Covers:** F1' '' '### S2 — one' "$MARK_PLAIN" '**Covers:** F2' '' '### S3 — two' "$(mark_guard S1)" '**Covers:** F3' '' '### S4 — three' "$(mark_guard S1)" '**Covers:** F4'
accepts 10-three-markers-two-guarded "$(count_line 3 2)"

test_done
