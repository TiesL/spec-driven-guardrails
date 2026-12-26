#!/usr/bin/env bash
# S840 — a selected case and its nested runner see the unsharded default.
# Covers: F1, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
runner829_fixture
mkdir -p "$RUNNER829_DIR/nested/test/cases"
cp "$TEST_REPO_ROOT/test/run.sh" "$RUNNER829_DIR/nested/test/run.sh"
# run.sh sources this file (A143 amendment 4); guarded so the copy holds before the file exists.
[ ! -f "$TEST_REPO_ROOT/test/remove-tree.sh" ] || cp "$TEST_REPO_ROOT/test/remove-tree.sh" "$RUNNER829_DIR/nested/test/remove-tree.sh"
printf '#!/usr/bin/env bash\necho NESTED:one\n' > "$RUNNER829_DIR/nested/test/cases/one.sh"
printf '#!/usr/bin/env bash\necho NESTED:two\n' > "$RUNNER829_DIR/nested/test/cases/two.sh"
runner829_case aa "[ -z \"\${TEST_SHARD+x}\" ] || exit 9; /bin/bash '$RUNNER829_DIR/nested/test/run.sh'"
runner829_case bb 'exit 0'
runner829_case cc 'exit 0'
runner829_run outer 0
[ "$(cat "$RUNNER829_DIR/outer.rc")" = 0 ] || fail 'S840 — selected outer case or nested suite failed'
for name in one two; do
  grep -q "^NESTED:$name$" "$RUNNER829_DIR/outer.out" || fail "S840 — nested run omitted $name"
done
grep -q '^Tests: 1 passed\.$' "$RUNNER829_DIR/outer.out" || fail 'S840 — outer summary changed'
test_done
