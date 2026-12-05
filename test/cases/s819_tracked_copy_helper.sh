#!/usr/bin/env bash
# S819 — root copies in the suite take tracked files only, through one helper; untracked local state cannot change a result (#687 AC1, AC2, AC3; A76)
# Covers: F43
#
# Arm A, seam: `test/fixtures/tracked_copy.py SRC DST [--exclude NAME]...
# [--with-git]` and `copy_tracked(src, dst, *, exclude=(), with_git=False)`
# on a scratch git repository. Observed: the exact set of paths in DST, their
# bytes, symlink targets, mode bits, exit status.
# Arm B, seam: the copier-backed cases s534, s548, s587, s593 and s626, run
# from a clone of this checkout (uncommitted tracked edits applied) that also
# holds an untracked `.guardrails/source` symlink to its own root and an
# untracked `.codex/`. Observed: each case's exit status.
# Arm C, seam: source text of the five root copiers named in A76 and of every
# fixture under test/. Observed: no root `copytree` outside the four codex
# fixtures left to #823, and each of the five calls the helper.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

HELPER="$TEST_REPO_ROOT/test/fixtures/tracked_copy.py"

# --- Arm A: the helper on a scratch repository ---------------------------
SRC="$SANDBOX/src"
mkdir -p "$SRC"
git -C "$SRC" init -q -b main
(
  cd "$SRC" || exit 1
  printf 'committed\n' > tracked.txt
  printf 'old\n' > edited.txt
  printf 'gone\n' > deleted.txt
  mkdir -p sub/dir
  printf 'nested\n' > sub/dir/nested.txt
  printf '#!/bin/sh\nexit 0\n' > exec.sh
  chmod 755 exec.sh
  ln -s tracked.txt link-file
  ln -s sub link-dir
  printf 'ignored.txt\n/.guardrails/source\n' > .gitignore
  git add -A
  git commit -q -m base
  # A gitlink (mode 160000) with an empty directory in the work tree.
  mkdir gl
  git update-index --add --cacheinfo "160000,$(git rev-parse HEAD),gl"
  git commit -q -m gitlink
  # Work-tree state after the last commit.
  printf 'new\n' > edited.txt
  rm deleted.txt
  printf 'intent\n' > intent.txt
  git add -N intent.txt
  printf 'ignored\n' > ignored.txt
  printf 'untracked\n' > untracked.txt
  mkdir -p .guardrails .codex
  ln -s "$SRC" .guardrails/source
  printf 'model = "x"\n' > .codex/config.toml
) || fail "S819/A — scratch repository setup failed"

EXPECTED='.gitignore
edited.txt
exec.sh
intent.txt
link-dir
link-file
sub/dir/nested.txt
tracked.txt'

# listing <dir>: every file and symlink under <dir>, relative, sorted;
# `.git` is left out so the with-git arm compares the same work-tree set.
listing() {
  (cd "$1" && find . -path ./.git -prune -o \( -type f -o -type l \) -print | sed 's|^\./||' | LC_ALL=C sort)
}

# check_tree <arm> <dir>: the work-tree part of a copy of $SRC.
check_tree() {
  local arm="$1" d="$2" got
  got="$(listing "$d")"
  [ "$got" = "$EXPECTED" ] || fail "S819/$arm — copied path set differs; got:
$got"
  [ "$(cat "$d/tracked.txt" 2>/dev/null)" = committed ] || fail "S819/$arm — tracked.txt not copied"
  [ "$(cat "$d/edited.txt" 2>/dev/null)" = new ] || fail "S819/$arm — uncommitted edit to edited.txt not carried into the copy"
  [ ! -e "$d/deleted.txt" ] && [ ! -L "$d/deleted.txt" ] || fail "S819/$arm — deleted.txt (deleted in the work tree) was copied"
  [ -x "$d/exec.sh" ] || fail "S819/$arm — mode bits of exec.sh not kept"
  [ -L "$d/link-file" ] && [ "$(readlink "$d/link-file")" = tracked.txt ] \
    || fail "S819/$arm — tracked symlink link-file not copied as a link to tracked.txt"
  [ -L "$d/link-dir" ] && [ "$(readlink "$d/link-dir")" = sub ] \
    || fail "S819/$arm — tracked symlink link-dir not copied as a link to sub"
  [ ! -e "$d/.guardrails" ] && [ ! -L "$d/.guardrails" ] || fail "S819/$arm — untracked .guardrails/source (symlink loop) was copied"
  [ ! -e "$d/.codex" ] || fail "S819/$arm — untracked .codex/ was copied"
  [ ! -e "$d/untracked.txt" ] || fail "S819/$arm — untracked file was copied"
  [ ! -e "$d/ignored.txt" ] || fail "S819/$arm — ignored file was copied"
  [ ! -e "$d/gl" ] || fail "S819/$arm — gitlink gl was copied"
}

if [ ! -f "$HELPER" ]; then
  fail "S819/A — test/fixtures/tracked_copy.py is missing (A76 helper)"
else
  # A1: CLI default — tracked only, working-tree content, no .git.
  python3 "$HELPER" "$SRC" "$SANDBOX/a1" 2>"$SANDBOX/a1.err"; st=$?
  [ "$st" = 0 ] || fail "S819/A1 — CLI exit $st: $(cat "$SANDBOX/a1.err")"
  check_tree A1 "$SANDBOX/a1"
  [ ! -e "$SANDBOX/a1/.git" ] || fail "S819/A1 — .git copied without --with-git"

  # A2: a GIT_DIR pointing at another repository does not redirect the list.
  OTHER="$SANDBOX/other"; mkdir -p "$OTHER"; git -C "$OTHER" init -q -b main
  printf 'other\n' > "$OTHER/only-in-other.txt"
  git -C "$OTHER" add -A; git -C "$OTHER" commit -q -m other
  GIT_DIR="$OTHER/.git" GIT_WORK_TREE="$OTHER" GIT_INDEX_FILE="$OTHER/.git/index" \
    python3 "$HELPER" "$SRC" "$SANDBOX/a2" 2>"$SANDBOX/a2.err"; st=$?
  [ "$st" = 0 ] || fail "S819/A2 — CLI exit $st under GIT_DIR: $(cat "$SANDBOX/a2.err")"
  check_tree A2 "$SANDBOX/a2"

  # A3: --with-git copies .git as well; the copy is the same repository state.
  python3 "$HELPER" "$SRC" "$SANDBOX/a3" --with-git 2>"$SANDBOX/a3.err"; st=$?
  [ "$st" = 0 ] || fail "S819/A3 — CLI --with-git exit $st: $(cat "$SANDBOX/a3.err")"
  check_tree A3 "$SANDBOX/a3"
  [ -d "$SANDBOX/a3/.git" ] || fail "S819/A3 — --with-git did not copy .git"
  [ "$(git -C "$SANDBOX/a3" rev-parse HEAD 2>/dev/null)" = "$(git -C "$SRC" rev-parse HEAD)" ] \
    || fail "S819/A3 — copied .git does not resolve the source HEAD"

  # A4: --exclude NAME leaves that name out, the rest is unchanged.
  python3 "$HELPER" "$SRC" "$SANDBOX/a4" --exclude sub 2>"$SANDBOX/a4.err"; st=$?
  [ "$st" = 0 ] || fail "S819/A4 — CLI --exclude exit $st: $(cat "$SANDBOX/a4.err")"
  got="$(listing "$SANDBOX/a4")"
  want="$(printf '%s\n' "$EXPECTED" | grep -v '^sub/')"
  [ "$got" = "$want" ] || fail "S819/A4 — --exclude sub path set differs; got:
$got"

  # A5: an existing empty destination is filled (s274 and s412 copy into one).
  mkdir -p "$SANDBOX/a5"
  python3 "$HELPER" "$SRC" "$SANDBOX/a5" 2>"$SANDBOX/a5.err"; st=$?
  [ "$st" = 0 ] || fail "S819/A5 — CLI into an existing directory exit $st: $(cat "$SANDBOX/a5.err")"
  check_tree A5 "$SANDBOX/a5"

  # A6: the Python interface gives the same result.
  python3 - "$TEST_REPO_ROOT/test/fixtures" "$SRC" "$SANDBOX/a6" "$SANDBOX/a6g" <<'PY' 2>"$SANDBOX/a6.err"
import sys
sys.path.insert(0, sys.argv[1])
from tracked_copy import copy_tracked
copy_tracked(sys.argv[2], sys.argv[3])
copy_tracked(sys.argv[2], sys.argv[4], with_git=True)
PY
  st=$?
  [ "$st" = 0 ] || fail "S819/A6 — copy_tracked() raised: $(tail -3 "$SANDBOX/a6.err")"
  check_tree A6 "$SANDBOX/a6"
  [ ! -e "$SANDBOX/a6/.git" ] || fail "S819/A6 — copy_tracked() copied .git by default"
  [ -d "$SANDBOX/a6g/.git" ] || fail "S819/A6 — copy_tracked(with_git=True) did not copy .git"

  # A7: a source that is not a git work tree is an error, with no fallback copy.
  PLAIN="$SANDBOX/plain"; mkdir -p "$PLAIN"; printf 'x\n' > "$PLAIN/file.txt"
  python3 "$HELPER" "$PLAIN" "$SANDBOX/a7" 2>"$SANDBOX/a7.err"; st=$?
  [ "$st" != 0 ] || fail "S819/A7 — non-git source exited 0"
  [ -s "$SANDBOX/a7.err" ] || fail "S819/A7 — non-git source printed nothing on stderr"
  [ ! -e "$SANDBOX/a7/file.txt" ] || fail "S819/A7 — non-git source was copied anyway (silent fallback)"
  python3 - "$TEST_REPO_ROOT/test/fixtures" "$PLAIN" "$SANDBOX/a7p" <<'PY' 2>/dev/null
import sys
sys.path.insert(0, sys.argv[1])
from tracked_copy import copy_tracked
try:
    copy_tracked(sys.argv[2], sys.argv[3])
except Exception:
    sys.exit(0)
sys.exit(1)
PY
  st=$?
  [ "$st" = 0 ] || fail "S819/A7 — copy_tracked() on a non-git source did not raise"
  [ ! -e "$SANDBOX/a7p/file.txt" ] || fail "S819/A7 — copy_tracked() on a non-git source copied anyway"

  # A8: a source that is a subdirectory of a work tree (not its top) is refused.
  python3 "$HELPER" "$SRC/sub" "$SANDBOX/a8" 2>"$SANDBOX/a8.err"; st=$?
  [ "$st" != 0 ] || fail "S819/A8 — subdirectory of a work tree exited 0"
  [ -s "$SANDBOX/a8.err" ] || fail "S819/A8 — subdirectory source printed nothing on stderr"
  [ ! -e "$SANDBOX/a8/dir/nested.txt" ] && [ ! -e "$SANDBOX/a8/nested.txt" ] \
    || fail "S819/A8 — subdirectory source was copied anyway"
  python3 - "$TEST_REPO_ROOT/test/fixtures" "$SRC/sub" "$SANDBOX/a8p" <<'PY' 2>/dev/null
import sys
sys.path.insert(0, sys.argv[1])
from tracked_copy import copy_tracked
try:
    copy_tracked(sys.argv[2], sys.argv[3])
except Exception:
    sys.exit(0)
sys.exit(1)
PY
  st=$?
  [ "$st" = 0 ] || fail "S819/A8 — copy_tracked() on a subdirectory source did not raise"
  [ ! -e "$SANDBOX/a8p/dir/nested.txt" ] || fail "S819/A8 — copy_tracked() on a subdirectory source copied anyway"

  # A9: a directory already at a tracked file's destination path fails the copy;
  # the file is not written inside it.
  mkdir -p "$SANDBOX/a9/tracked.txt"
  python3 "$HELPER" "$SRC" "$SANDBOX/a9" 2>"$SANDBOX/a9.err"; st=$?
  [ "$st" != 0 ] || fail "S819/A9 — CLI exited 0 with a directory at tracked.txt"
  [ -s "$SANDBOX/a9.err" ] || fail "S819/A9 — directory collision printed nothing on stderr"
  [ ! -e "$SANDBOX/a9/tracked.txt/tracked.txt" ] || fail "S819/A9 — tracked.txt was nested inside the existing directory"
  mkdir -p "$SANDBOX/a9p/tracked.txt"
  python3 - "$TEST_REPO_ROOT/test/fixtures" "$SRC" "$SANDBOX/a9p" <<'PY' 2>/dev/null
import sys
sys.path.insert(0, sys.argv[1])
from tracked_copy import copy_tracked
try:
    copy_tracked(sys.argv[2], sys.argv[3])
except Exception:
    sys.exit(0)
sys.exit(1)
PY
  st=$?
  [ "$st" = 0 ] || fail "S819/A9 — copy_tracked() did not raise on a directory at tracked.txt"
  [ ! -e "$SANDBOX/a9p/tracked.txt/tracked.txt" ] || fail "S819/A9 — copy_tracked() nested tracked.txt inside the existing directory"
fi

# --- Arm B: the copier-backed cases with untracked local state -----------
REPO="$SANDBOX/repo"
head_sha="$(git -C "$TEST_REPO_ROOT" rev-parse HEAD 2>/dev/null)"
if [ -z "$head_sha" ] \
  || ! git clone -q --no-checkout "$TEST_REPO_ROOT" "$REPO" 2>"$SANDBOX/b.err" \
  || ! git -C "$REPO" checkout -q --detach "$head_sha" 2>>"$SANDBOX/b.err"; then
  fail "S819/B — could not clone the checkout under test: $(cat "$SANDBOX/b.err")"
else
  # Carry uncommitted edits to tracked (and intent-to-add) files.
  git -C "$TEST_REPO_ROOT" diff --binary HEAD > "$SANDBOX/wt.patch"
  if [ -s "$SANDBOX/wt.patch" ]; then
    git -C "$REPO" apply --index --whitespace=nowarn "$SANDBOX/wt.patch" 2>>"$SANDBOX/b.err" \
      || fail "S819/B — uncommitted edits did not apply to the clone: $(cat "$SANDBOX/b.err")"
  fi
  mkdir -p "$REPO/.guardrails" "$REPO/.codex"
  ln -s "$REPO" "$REPO/.guardrails/source"
  printf 'model = "x"\n' > "$REPO/.codex/config.toml"
  for c in s534_stage_selection s548_stage_selection s587_release_review \
    s593_temporary_panel s626_merge_risk_skill_own_file; do
    bash "$REPO/test/cases/$c.sh" > "$SANDBOX/b-$c.log" 2>&1; st=$?
    [ "$st" = 0 ] || fail "S819/B — $c fails with an untracked .guardrails/source symlink and .codex/ (exit $st): $(grep -m2 -E 'FAIL|Error' "$SANDBOX/b-$c.log" | cut -c1-160)"
  done
fi

# --- Arm C: no root copier carries its own copy -------------------------
for f in test/cases/s274_one_definition_lint.sh test/cases/s412_role_stage_dispatch.sh \
  test/fixtures/stage-selection-647.py test/fixtures/temporary-panel-645.py \
  test/fixtures/merge-risk-646.py; do
  p="$TEST_REPO_ROOT/$f"
  [ -f "$p" ] || { fail "S819/C — $f is missing"; continue; }
  grep -Eq 'tracked_copy|sandbox_copy_tracked' "$p" || fail "S819/C — $f does not use the tracked-copy helper"
done
grep -nE 'copytree[(]' "$TEST_REPO_ROOT/test/cases/s274_one_definition_lint.sh" >/dev/null \
  && fail "S819/C — s274 still copies the root with copytree"
grep -nE 'copytree[(][[:space:]]*source[[:space:]]*,' "$TEST_REPO_ROOT/test/cases/s412_role_stage_dispatch.sh" >/dev/null \
  && fail "S819/C — s412 still overlays the root with copytree"
# Every fixture: a whole-root copytree only in the four codex fixtures (#823).
roots="$(grep -rnE 'copytree[(][[:space:]]*ROOT[[:space:]]*[,)]' "$TEST_REPO_ROOT/test" 2>/dev/null \
  | sed "s|^$TEST_REPO_ROOT/||" \
  | grep -vE '^test/fixtures/codex-(455|507|544|594)\.py:')"
[ -z "$roots" ] || fail "S819/C — root copytree outside the tracked-copy helper:
$roots"

test_done
