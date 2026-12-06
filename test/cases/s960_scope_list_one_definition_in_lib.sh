#!/usr/bin/env bash
# S960 — lib/model-record.sh owns the closed scope list: po_scope_class and rec_override_scope accept exactly the seven scopes, and no other file holds the list (#759 AC4; A90 decisions 2, 3)
# Covers: F38
#
# Seam: the two new functions, sourced from lib/model-record.sh, and the
# source text of the three other files that used to hold a copy of the list.
# Falsifiers: a scope accepted by one function and not the other, a near-miss
# spelling accepted, a blank decided-by or reason accepted, a stage-scope
# class for a whole-item scope, a list that survives in the writer, the gate
# or the epic helper.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../../lib/model-record.sh disable=SC1091
. "$TEST_REPO_ROOT/lib/model-record.sh"

# 0. One definition: no other file holds a scope alternation in code. Comment lines are ignored.
code_lines() { grep -vE '^[[:space:]]*#' "$1"; }
for f in pipeline-override.sh skills/pre-merge-review/model-record-gate.sh lib/model-record-epic.py; do
  [ -r "$TEST_REPO_ROOT/$f" ] || { fail "S960/0 — $f is missing"; continue; }
  hits="$(code_lines "$TEST_REPO_ROOT/$f" | grep -nE 'skip=Discovery[[:space:]]*\|[[:space:]]*skip=Planning' | head -3)"
  [ -z "$hits" ] || fail "S960/0 — $f still holds a scope list: $hits"
done
hits="$(code_lines "$TEST_REPO_ROOT/lib/model-record-epic.py" | grep -nE "single-session|not-a-work-item" | head -3)"
[ -z "$hits" ] || fail "S960/0 — lib/model-record-epic.py names a scope (the lib's two-class rule is the only definition): $hits"

for fn in po_scope_class rec_override_scope; do
  declare -F "$fn" >/dev/null || fail "S960 — lib/model-record.sh defines no function $fn"
done
declare -F po_scope_class >/dev/null && declare -F rec_override_scope >/dev/null || test_done

# 1. po_scope_class: the class of each accepted scope.
for s in single-session not-a-work-item; do
  got="$(po_scope_class "$s")"; rc=$?
  [ "$rc" -eq 0 ] && [ "$got" = whole ] || fail "S960/1 — po_scope_class $s: want 'whole' exit 0, got '$got' exit $rc"
done
for st in Discovery Planning Test Implementation Review; do
  got="$(po_scope_class "skip=$st")"; rc=$?
  [ "$rc" -eq 0 ] && [ "$got" = skip ] || fail "S960/1 — po_scope_class skip=$st: want 'skip' exit 0, got '$got' exit $rc"
done

# 2. po_scope_class: everything else prints nothing and returns 1.
for s in not-a-work-items Not-a-work-item NOT-A-WORK-ITEM 'not-a-work-item ' ' not-a-work-item' not-a-workitem not_a_work_item \
         single-sessions Single-Session skip= skip=planning skip=Deploy 'skip=Test ' 'skip=Test|skip=Review' skip skip=Test=1 '' ' '; do
  got="$(po_scope_class "$s")"; rc=$?
  [ "$rc" -eq 1 ] && [ -z "$got" ] || fail "S960/2 — po_scope_class '$s': want no output and exit 1, got '$got' exit $rc"
done
po_scope_class >/dev/null 2>&1; [ "$?" -eq 1 ] || fail "S960/2 — po_scope_class with no argument must return 1"

# 3. rec_override_scope: a valid override line prints its scope.
line() { printf '<!-- pipeline-override: decided-by="%s" scope="%s" reason="%s" -->' "$1" "$2" "$3"; }
for s in single-session not-a-work-item skip=Planning skip=Test skip=Review; do
  got="$(rec_override_scope "$(line human "$s" 'a reason')")"; rc=$?
  [ "$rc" -eq 0 ] && [ "$got" = "$s" ] || fail "S960/3 — rec_override_scope for scope $s: want '$s' exit 0, got '$got' exit $rc"
done
# the attribute order is free (the reader is a field walk, A31a)
got="$(rec_override_scope '<!-- pipeline-override: reason="r" scope="not-a-work-item" decided-by="h" -->')"; rc=$?
[ "$rc" -eq 0 ] && [ "$got" = not-a-work-item ] || fail "S960/3 — attribute order: want not-a-work-item exit 0, got '$got' exit $rc"

# 4. rec_override_scope: any other ok line is not valid: exit 1, nothing printed.
invalid() { # label line
  local got rc
  got="$(rec_override_scope "$2")"; rc=$?
  [ "$rc" -eq 1 ] && [ -z "$got" ] || fail "S960/4 — $1: want no output and exit 1, got '$got' exit $rc"
}
invalid blank-decided-by "$(line ' ' not-a-work-item 'r')"
invalid blank-reason "$(line human not-a-work-item '   ')"
invalid blank-both "$(line ' ' single-session ' ')"
invalid unknown-scope "$(line human not-a-work-items 'r')"
invalid wrong-case "$(line human Not-a-work-item 'r')"
invalid empty-scope "$(line human '' 'r')"
invalid skip-unknown-stage "$(line human skip=Deploy 'r')"
invalid no-scope '<!-- pipeline-override: decided-by="h" reason="r" -->'
invalid no-decided-by '<!-- pipeline-override: scope="not-a-work-item" reason="r" -->'
invalid no-reason '<!-- pipeline-override: decided-by="h" scope="not-a-work-item" -->'

test_done
