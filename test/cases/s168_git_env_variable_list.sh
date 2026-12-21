#!/usr/bin/env bash
# S168 — lib/git-env.sh clears git's own repo-local list plus a fixed floor, and nothing else.
# Covers: F1
#
# Issue #377, Architect decision A19: `git_local_env_vars` is the union of
# `git rev-parse --local-env-vars` (read at runtime) and a fixed floor, so a
# newer git that adds a name is covered and a git where the command fails
# never clears fewer. Identity, config isolation and the guardrails
# override are never cleared. One copy of the list only, with one bounded
# exception for the fixed per-call history policy of the release_git
# subshell (A19 amendment, A113 D22, #1052): see Case 5.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

# Hermetic outer process (see S165): git's own list, read at runtime.
for _v in $(git rev-parse --local-env-vars 2>/dev/null); do unset "$_v"; done

sandbox_create
trap sandbox_destroy EXIT

library="$TEST_REPO_ROOT/lib/git-env.sh"
if [ ! -f "$library" ]; then
  fail "S168 — lib/git-env.sh does not exist"
  test_done
fi
# shellcheck source=../../lib/git-env.sh
. "$library"

runtime_list="$(git rev-parse --local-env-vars | sort -u)"
[ -n "$runtime_list" ] || { fail "S168 — git rev-parse --local-env-vars printed nothing"; test_done; }

# Prints the names of $1 (a newline list) missing from $2 (a newline list).
missing_from() {
  comm -23 <(printf '%s\n' "$1" | sort -u) <(printf '%s\n' "$2" | sort -u)
}

# --- Case 1: every name git lists is in the library's list. --------------
lib_list="$(git_local_env_vars)"
missing="$(missing_from "$runtime_list" "$lib_list")"
[ -z "$missing" ] || fail "S168 — git_local_env_vars lacks names git lists: $(tr '\n' ' ' <<<"$missing")"

# --- Case 2: the floor holds when git can't answer. ----------------------
fake="$SANDBOX/fakegit"
mkdir -p "$fake"
printf '#!/bin/sh\nexit 1\n' > "$fake/git"
chmod +x "$fake/git"
floor_failing="$(PATH="$fake:$PATH" git_local_env_vars)"
missing="$(missing_from "$runtime_list" "$floor_failing")"
[ -z "$missing" ] || fail "S168 — with a failing git, git_local_env_vars lacks: $(tr '\n' ' ' <<<"$missing")"

printf '#!/bin/sh\necho GIT_DIR\n' > "$fake/git"
floor_degraded="$(PATH="$fake:$PATH" git_local_env_vars)"
missing="$(missing_from "$runtime_list" "$floor_degraded")"
[ -z "$missing" ] || fail "S168 — with a git that lists less, git_local_env_vars lacks: $(tr '\n' ' ' <<<"$missing")"

printf '#!/bin/sh\nprintf "GIT_DIR\\nGIT_FUTURE_LOCAL_VAR\\n"\n' > "$fake/git"
future="$(PATH="$fake:$PATH" git_local_env_vars)"
assert_contains "S168 — a name only a newer git lists is included" "GIT_FUTURE_LOCAL_VAR" "$future"

# --- Case 3: nothing outside the repo-local set is listed. ---------------
for kept in GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL \
            GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM GIT_CONFIG_SYSTEM GIT_EXEC_PATH \
            GIT_SSH GIT_SSH_COMMAND GIT_TERMINAL_PROMPT GIT_TRACE GIT_EDITOR \
            GIT_ALLOW_PROTOCOL CLAUDE_WORKFLOW_GUARDRAILS_OFF HOME PATH; do
  if grep -qx "$kept" <<<"$lib_list"; then
    fail "S168 — git_local_env_vars lists $kept, which must never be cleared"
  fi
done

# --- Case 4: clear and assert_clear do what they say. --------------------
clear_output="$(
  for v in $lib_list; do export "$v=set-by-S168"; done
  export GIT_AUTHOR_NAME="kept author" CLAUDE_WORKFLOW_GUARDRAILS_OFF=1
  git_local_env_clear
  for v in $lib_list; do
    if [ -n "${!v+x}" ]; then echo "STILL SET $v"; fi
  done
  echo "GIT_AUTHOR_NAME=${GIT_AUTHOR_NAME-<unset>}"
  echo "CLAUDE_WORKFLOW_GUARDRAILS_OFF=${CLAUDE_WORKFLOW_GUARDRAILS_OFF-<unset>}"
  if git_local_env_assert_clear; then echo "assert_clear: ok"; fi
)"
case "$clear_output" in
  *"STILL SET"*) fail "S168 — git_local_env_clear left: $(grep 'STILL SET' <<<"$clear_output" | tr '\n' ' ')" ;;
esac
assert_contains "S168 — git_local_env_clear keeps the identity" "GIT_AUTHOR_NAME=kept author" "$clear_output"
assert_contains "S168 — git_local_env_clear keeps the guardrails override" "CLAUDE_WORKFLOW_GUARDRAILS_OFF=1" "$clear_output"
assert_contains "S168 — git_local_env_assert_clear passes after a clear" "assert_clear: ok" "$clear_output"

assert_output="$(export GIT_INDEX_FILE=/some/index; git_local_env_assert_clear 2>&1; echo "status=$?")"
case "$assert_output" in
  *status=0*) fail "S168 — git_local_env_assert_clear returned 0 with GIT_INDEX_FILE set" ;;
esac
assert_contains "S168 — git_local_env_assert_clear names the variable" "GIT_INDEX_FILE" "$assert_output"

# --- Case 5: one copy of the list (A19 "violated when"). -----------------
# A name only a hand-written copy of the list would contain. The one
# exception (A19 amendment, A113 D22; #1052) is the exact D150 release_git
# subshell, which unsets GIT_CONFIG and GIT_SHALLOW_FILE as a fixed per-call
# history policy and is not a second isolation list. It is bounded:
#   - the complete approved subshell occurs exactly once in
#     hooks/git-guardrails, starting a line;
#   - only that subshell's `unset GIT_CONFIG GIT_SHALLOW_FILE` line is
#     masked; the original sentinel scan runs unchanged on the masked copy of
#     that one file and on every other scanned file as it is.
# Never the whole file, never every unset statement, never the variable.
approved_block="$SANDBOX/approved-release-git.txt"
cat > "$approved_block" <<'BLOCK'
release_git() (
  unset GIT_CONFIG GIT_SHALLOW_FILE
  GIT_NO_REPLACE_OBJECTS=1 GIT_GRAFT_FILE=/dev/null GIT_NO_LAZY_FETCH=1 \
    GIT_ALLOW_PROTOCOL='' git -C "$workdir" "$@"
)
BLOCK

# mask_release_git <approved block file> <hook> <masked copy>: when the
# approved block occurs exactly once, starting a line, writes the hook with
# that block's unset line (and nothing else) replaced by a no-op and exits 0;
# otherwise writes nothing and exits 1.
mask_release_git() {
  python3 -I - "$1" "$2" "$3" <<'PY'
import pathlib, re, sys
block = pathlib.Path(sys.argv[1]).read_bytes()
data = pathlib.Path(sys.argv[2]).read_bytes()
pattern = re.compile(b"^" + re.escape(block), re.M)
if len(pattern.findall(data)) != 1:
    sys.exit(1)
masked = block.replace(b"  unset GIT_CONFIG GIT_SHALLOW_FILE\n", b"  :\n", 1)
pathlib.Path(sys.argv[3]).write_bytes(pattern.sub(lambda match: masked, data, count=1))
PY
}

# s168_scan_file <root> <file>: prints one line per breach of the one-copy
# rule for one of the files S168 scans: `PIN` when the file is
# hooks/git-guardrails and does not hold the approved subshell exactly once
# (it is then scanned unmasked), and `SENTINEL <path>` when the scanned text
# holds a sentinel name outside the masked line.
s168_scan_file() {
  local root="$1" f="$2" scanned masked="$SANDBOX/hook-masked.txt"
  [ -f "$f" ] || return 0
  [ "$f" = "$root/lib/git-env.sh" ] && return 0
  scanned="$f"
  if [ "$f" = "$root/hooks/git-guardrails" ]; then
    rm -f "$masked"
    if mask_release_git "$approved_block" "$f" "$masked"; then
      scanned="$masked"
    else
      echo "PIN"
    fi
  fi
  if grep -q 'GIT_SHALLOW_FILE\|GIT_REPLACE_REF_BASE' "$scanned"; then
    echo "SENTINEL ${f#"$root"/}"
  fi
}

# s168_scan <root>: the breaches among every file S168 scans under <root>;
# nothing when the rule holds.
s168_scan() {
  local root="$1" f
  for f in "$root"/hooks/* "$root"/lib/*.sh "$root/test/lib.sh" \
           "$root/test/run.sh" "$root/check"; do
    s168_scan_file "$root" "$f"
  done
}

real_scan="$(s168_scan "$TEST_REPO_ROOT")"
case "$real_scan" in
  *PIN*) fail "S168 — hooks/git-guardrails does not hold the approved release_git subshell exactly once (A113 D22)" ;;
esac
while IFS= read -r scan_line; do
  case "$scan_line" in
    "SENTINEL "*) fail "S168 — ${scan_line#SENTINEL } holds a second copy of the repo-local variable list" ;;
  esac
done <<<"$real_scan"

# The mask changes exactly one line of the real hook: no wider exemption.
real_masked="$SANDBOX/real-hook-masked.txt"
if mask_release_git "$approved_block" "$TEST_REPO_ROOT/hooks/git-guardrails" "$real_masked"; then
  changed="$(diff "$TEST_REPO_ROOT/hooks/git-guardrails" "$real_masked" | grep -c '^[<>]')"
  [ "$changed" = 2 ] || fail "S168 — masking the approved block changed $changed lines of the hook, not exactly the one unset line"
fi

# --- Case 5 controls: the exception is exactly one block, nothing wider. ---
# Each control breaks the rule one way in a scratch copy of the scanned files
# and expects the scan of that file to report that breach. The real tree is
# never edited, and the unbroken copy must scan clean first, so a control
# cannot fail through a copy error.
scratch_base="$SANDBOX/s168-base"
scratch="$SANDBOX/s168-tree"
mkdir -p "$scratch_base/hooks" "$scratch_base/lib" "$scratch_base/test"
cp "$TEST_REPO_ROOT"/hooks/* "$scratch_base/hooks/"
cp "$TEST_REPO_ROOT"/lib/*.sh "$scratch_base/lib/"
cp "$TEST_REPO_ROOT/test/lib.sh" "$TEST_REPO_ROOT/test/run.sh" "$scratch_base/test/"
[ ! -f "$TEST_REPO_ROOT/check" ] || cp "$TEST_REPO_ROOT/check" "$scratch_base/check"
cp -R "$scratch_base" "$scratch"
[ -z "$(s168_scan "$scratch")" ] || fail "S168 — control setup: the unbroken scratch copy does not scan clean"

# restore_scratch <relative file>: back to the unbroken copy of one file.
restore_scratch() {
  cp "$scratch_base/$1" "$scratch/$1"
}

# edit_scratch <relative file> <old text> <new text>: replaces <old text>,
# which must occur exactly once, so a control never passes without applying.
edit_scratch() {
  python3 -I - "$scratch/$1" "$2" "$3" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
text = path.read_text()
if text.count(sys.argv[2]) != 1:
    sys.exit(1)
path.write_text(text.replace(sys.argv[2], sys.argv[3]))
PY
}

# expect_breach <label> <relative file> <wanted line> <unwanted line or none>:
# the scan of the broken file reports the wanted line and not the unwanted one.
expect_breach() {
  local label="$1" rel="$2" wanted="$3" unwanted="$4" result
  result="$(s168_scan_file "$scratch" "$scratch/$rel")"
  if ! grep -qxF "$wanted" <<<"$result"; then
    fail "S168 — control '$label': the scan did not report '$wanted' (got: $(tr '\n' ' ' <<<"$result"))"
  elif [ "$unwanted" != none ] && grep -qxF "$unwanted" <<<"$result"; then
    fail "S168 — control '$label': the scan reported '$unwanted' as well"
  fi
  restore_scratch "$rel"
}

hook=hooks/git-guardrails
hook_unset='  unset GIT_CONFIG GIT_SHALLOW_FILE'

# A sentinel in any other scanned file still fails. The two names alternate
# over the files, so each name is tried in many of them.
n=0
for f in "$scratch_base"/hooks/* "$scratch_base"/lib/*.sh "$scratch_base/test/lib.sh" \
         "$scratch_base/test/run.sh" "$scratch_base/check"; do
  [ -f "$f" ] || continue
  rel="${f#"$scratch_base"/}"
  case "$rel" in lib/git-env.sh|"$hook") continue ;; esac
  n=$((n + 1))
  name=GIT_SHALLOW_FILE
  [ $((n % 2)) -eq 0 ] && name=GIT_REPLACE_REF_BASE
  printf '\n# %s\n' "$name" >> "$scratch/$rel"
  expect_breach "$name in $rel" "$rel" "SENTINEL $rel" PIN
done

# A sentinel elsewhere in the hook still fails: another function, a comment,
# and a second copy of the very unset line, outside the approved block.
for name in GIT_SHALLOW_FILE GIT_REPLACE_REF_BASE; do
  printf '\nother_function() {\n  unset %s\n}\n' "$name" >> "$scratch/$hook"
  expect_breach "$name unset in another hook function" "$hook" "SENTINEL $hook" PIN
  printf '\n# %s\n' "$name" >> "$scratch/$hook"
  expect_breach "$name in a hook comment" "$hook" "SENTINEL $hook" PIN
done
printf '\nother_function() {\n%s\n}\n' "$hook_unset" >> "$scratch/$hook"
expect_breach "duplicate unset line in another hook function" "$hook" "SENTINEL $hook" PIN
edit_scratch "$hook" "release_git() (" $'unset GIT_CONFIG GIT_SHALLOW_FILE\nrelease_git() (' \
  || fail "S168 — control setup: could not insert a duplicate unset before the approved block"
expect_breach "duplicate unset statement just before the approved block" "$hook" "SENTINEL $hook" PIN

# A changed, expanded, duplicated or missing approved block fails the pin.
edit_scratch "$hook" "$hook_unset" "$hook_unset"$'\n'"$hook_unset" \
  || fail "S168 — control setup: could not duplicate the unset inside the approved block"
expect_breach "duplicate unset inside the approved block" "$hook" PIN none
edit_scratch "$hook" "$hook_unset" "$hook_unset GIT_REPLACE_REF_BASE" \
  || fail "S168 — control setup: could not expand the unset inside the approved block"
expect_breach "expanded unset inside the approved block" "$hook" PIN none
edit_scratch "$hook" "$hook_unset" "$hook_unset"$'\n  unset GIT_REPLACE_REF_BASE' \
  || fail "S168 — control setup: could not add a second unset inside the approved block"
expect_breach "second unset statement inside the approved block" "$hook" PIN none
edit_scratch "$hook" "$hook_unset" '  unset GIT_SHALLOW_FILE GIT_CONFIG' \
  || fail "S168 — control setup: could not reorder the unset inside the approved block"
expect_breach "reordered unset inside the approved block" "$hook" PIN none
edit_scratch "$hook" "GIT_NO_LAZY_FETCH=1" "GIT_NO_LAZY_FETCH=0" \
  || fail "S168 — control setup: could not change a line of the approved block"
expect_breach "changed approved block" "$hook" PIN none
edit_scratch "$hook" "GIT_ALLOW_PROTOCOL='' " "" \
  || fail "S168 — control setup: could not drop a clause of the approved block"
expect_breach "approved block without its protocol clause" "$hook" PIN none
edit_scratch "$hook" "release_git() (" "release_git_renamed() (" \
  || fail "S168 — control setup: could not rename the approved block"
expect_breach "missing approved block (renamed)" "$hook" PIN none
edit_scratch "$hook" "$hook_unset"$'\n' "" \
  || fail "S168 — control setup: could not remove the unset from the approved block"
expect_breach "approved block without its unset line" "$hook" PIN none
edit_scratch "$hook" "release_git() (" "  release_git() (" \
  || fail "S168 — control setup: could not indent the approved block"
expect_breach "approved block not at the start of a line" "$hook" PIN none
{ printf '\n'; cat "$approved_block"; } >> "$scratch/$hook"
expect_breach "second copy of the whole approved block" "$hook" PIN none

test_done
