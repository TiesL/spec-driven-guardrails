#!/usr/bin/env bash
# S274 — syntax-aware bounded lint: each of ten faults fails the lint alone, and check runs the lint on the whole tree (#429; #1165 AC6)
# Covers: F27, F40
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create; trap sandbox_destroy EXIT
# Tracked files only (A76): untracked local state cannot reach the lint tree.
sandbox_copy_tracked tree >/dev/null || fail "tracked copy of the repo failed"
TREE="$SANDBOX/tree"
# The lint alone, as `check` runs it; the whole tree goes through the existing `check` Interface three times only.
lint() { PYTHONDONTWRITEBYTECODE=1 python3 "$TREE/lib/one-definition-lint.py" "$TREE" > "$SANDBOX/lint-output" 2>&1; lint_rc=$?; }
full_check() { CHECK_SKIP_SHELLCHECK=1 PYTHONPYCACHEPREFIX="$SANDBOX/pycache" /bin/bash "$TEST_REPO_ROOT/check" --no-tests "$TREE" > "$SANDBOX/lint-output" 2>&1; lint_rc=$?; }
green() { lint; [ "$lint_rc" = 0 ] || fail "baseline lint: $(tail -20 "$SANDBOX/lint-output")"; }
check_green() { full_check; [ "$lint_rc" = 0 ] || fail "baseline check: $(tail -20 "$SANDBOX/lint-output")"; }
# witness <category> <path>: the last run has exactly one diagnostic for that category and path.
witness() {
 grep -F "one-definition: $1" "$SANDBOX/lint-output" >/dev/null || fail "category $1 not reached"
 witness_count="$(grep -cF "one-definition: $1: $2:" "$SANDBOX/lint-output")"
 [ "$witness_count" = 1 ] || fail "scratch inspection counter for $2 is $witness_count, expected1"
}
red() {
 lint
 [ "$lint_rc" -ne 0 ] || fail "lint missed $1 in $2"
 witness "$1" "$2"
}
# fault <arm>: plants one of the four arms in its own file, named in $file.
fault() {
 case "$1" in
 pattern) file=scratch-429.sh; printf '%s\n' '#!/bin/bash' 'p="model-record:[[:blank:]]*stage=(Review)"' > "$TREE/$file";;
 matcher) file=scratch-429-matcher.sh; printf '%s\n' '#!/bin/bash' "grep -E 'model-record' input" > "$TREE/$file";;
 helper) file=scratch-429-helper.sh; printf '%s\n' '#!/bin/bash' 'live_text() { :; }' > "$TREE/$file";;
 effort) file=skills/role-contracts/429-instruction.md; printf '%s\n' 'Pass `--effort` to the emitter.' > "$TREE/$file";;
 extensionless) file=scratch-429; printf '%s\n' '#!/bin/bash' 'live_text() { :; }' > "$TREE/$file";;
 esac
}
remove() { rm "$TREE/$1" || fail "could not remove the planted $1"; }

check_green
# `check` runs the lint over the whole tree and shows all of it: five faults in five files, and it is the only error.
planted=()
for arm in pattern matcher helper effort extensionless; do
 fault "$arm"; planted+=("$arm:$file")
done
full_check
[ "$lint_rc" -ne 0 ] || fail "check passed a tree with five planted faults"
for entry in "${planted[@]}"; do
 arm="${entry%%:*}"; category="$arm"
 [ "$arm" != extensionless ] || category=helper
 witness "$category" "${entry#*:}"
done
grep -qxF 'check: 1 error(s) found.' "$SANDBOX/lint-output" \
 || fail "check does not report the lint as its one error: $(grep -E 'ERROR|error\(s\)' "$SANDBOX/lint-output" | tr '\n' ' ')"
for entry in "${planted[@]}"; do remove "${entry#*:}"; done
green

# Each fault alone, through the lint, green again after each.
for arm in pattern matcher helper effort; do
 fault "$arm"
 # A skipped-file control would be falsely green; red() requires path/category.
 red "$arm" "$file"
 remove "$file"
 green
done
# Helper ownership applies to executable shell files without an extension too.
fault extensionless
red helper "$file"
remove "$file"
green
# Actual matcher syntax and helper definitions, rather than token presence.
for code in "awk '/model-record/' input" "sed '/model-record/d' input" "[[ \$body =~ 'model-record' ]]" 'md_strip_fences() { :; }' 'rr_rounds() { :; }'; do
 printf '%s\n' '#!/bin/bash' "$code" > "$TREE/scratch-429.sh"
 case "$code" in *'()'*) category=helper;; *) category=matcher;; esac
 red "$category" scratch-429.sh
 remove scratch-429.sh
 green
done
printf '%s\n' '#!/bin/bash' "printf '%s\\n' 'model-record: missing Review'" '# Example: grep model-record input' > "$TREE/scratch-429.sh"
printf '%s\n' 'Example only:' '```bash' "grep 'model-record' example" '```' 'The ignored --effort flag is historical.' > "$TREE/429-example.md"
check_green
grep -F 'this lint can be evaded' "$SANDBOX/lint-output" >/dev/null || fail 'lint limit not stated'
test_done
