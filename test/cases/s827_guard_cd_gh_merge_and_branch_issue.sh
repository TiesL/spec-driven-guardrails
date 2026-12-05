#!/usr/bin/env bash
# S827 — gh pr merge and the branch-creation issue lookup follow a known cd; after a cd the guard cannot follow, gh pr merge is refused and the issue lookup is skipped with a warning (#813 AC1, AC4; Q2)
# Covers: F7
#
# Architect A79 "The guard" (branch creation, gh pr merge) and Q2 as accepted.
# A fake gh records the directory every call runs in (pwd -P). The session
# repository is A (wip/1-x); the cd target is B (feature/work).
# Kill table:
#   merge-session-dir   merge guard gh calls run in the session repo (today) -> .1
#   merge-unknown-pass  gh pr merge after an unknown cd passes (today)       -> .2
#   issue-session-dir   gh issue view runs in the hook's cwd (today)         -> .3
#   issue-unknown-guess lookup runs (anywhere) after an unknown cd           -> .4
#   pattern-dropped     issue-number pattern check skipped after unknown cd  -> .4 control

# Command texts are literal on purpose: the reader and the guard read them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/cd-813-helpers.sh disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/cd-813-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH
cd813_repos
A="$CD813_WIP"
b="$(fresh_project b-repo)"
git -C "$b" commit -q --allow-empty -m start
git -C "$b" checkout -q -b feature/work
B="$(cd "$b" && pwd -P)"

pwdlog="$SANDBOX/gh-pwd.log"

# A gh wrapper that logs "<pwd -P> <args>" and delegates to the merge fake
# (review marker matches, so the merge guard passes in either repository).
# Copied out: fake_gh_bin reuses one path, and .3 builds another fake there.
merge_fake="$(fake_gh_merge_bin match '')"
mkdir -p "$SANDBOX/pwdgh" "$SANDBOX/mergegh"
cp "$merge_fake/gh" "$SANDBOX/mergegh/gh"
merge_fake="$SANDBOX/mergegh"
cat > "$SANDBOX/pwdgh/gh" <<EOF
#!/usr/bin/env bash
printf '%s %s\n' "\$(pwd -P)" "\$*" >> '$pwdlog'
exec '$merge_fake/gh' "\$@"
EOF
chmod +x "$SANDBOX/pwdgh/gh"

# .1 known cd: every merge-guard gh call runs in B
: > "$pwdlog"
gd_pass "S827.1 merge after known cd" "$A" "cd '$B' && gh pr merge 41 --squash" "$SANDBOX/pwdgh"
[ -s "$pwdlog" ] || fail "S827.1 — the merge guard made no gh call"
while IFS= read -r line; do
  case "$line" in
    "$B "*) ;;
    *) fail "S827.1 — a merge-guard gh call ran outside the cd target: $line" ;;
  esac
done < "$pwdlog"

# .2 unknown cd: gh pr merge is refused; other gh commands pass
: > "$pwdlog"
gd_block "S827.2 merge after unknown cd" "$A" 'cd "$TARGET_813" && gh pr merge 41 --squash' "$SANDBOX/pwdgh"
assert_contains "S827.2 names gh pr merge" "gh pr merge" "$GD_ERR"
assert_contains "S827.2 says run without the cd" "without the cd" "$GD_ERR"
gd_block "S827.2 merge after cd -"       "$A" 'cd - && gh pr merge 41' "$SANDBOX/pwdgh"
gd_pass  "S827.2 pr view after unknown"  "$A" 'cd "$TARGET_813" && gh pr view 41' "$SANDBOX/pwdgh"
# control: without a cd the merge passes in the session repository
gd_pass  "S827.2 control merge"          "$A" 'gh pr merge 41 --squash' "$SANDBOX/pwdgh"

# .3 branch creation after a known cd looks the issue up in the target repo
issue_fake="$(fake_gh_bin "printf '%s %s\n' \"\$(pwd -P)\" \"\$*\" >> '$pwdlog'
case \"\$*\" in
  'issue view 7 --json state --jq .state') printf OPEN; exit 0 ;;
esac
exit 1")"
: > "$pwdlog"
gd_pass "S827.3 checkout -b after cd" "$A" "cd '$B' && git checkout -b wip/7-x" "$issue_fake"
grep -q "issue view 7" "$pwdlog" || fail "S827.3 — the issue lookup did not run"
while IFS= read -r line; do
  case "$line" in
    "$B issue view 7"*) ;;
    *"issue view"*) fail "S827.3 — the issue lookup ran outside the cd target: $line" ;;
  esac
done < "$pwdlog"
: > "$pwdlog"
gd_pass "S827.3 switch -c after cd" "$A" "cd '$B' && git switch -c wip/7-x" "$issue_fake"
grep -q "^$B issue view 7" "$pwdlog" || fail "S827.3 — switch -c lookup not in the cd target: $(cat "$pwdlog")"

# .4 branch creation after an unknown cd: no lookup, a visible warning; the
# issue-number pattern check still refuses a branch without a number
: > "$pwdlog"
gd_pass "S827.4 checkout -b after unknown" "$A" 'cd "$TARGET_813" && git checkout -b wip/7-x' "$issue_fake"
assert_contains "S827.4 warns" "warning" "$GD_ERR"
if grep -q "issue view" "$pwdlog"; then
  fail "S827.4 — the issue lookup ran after an unknown cd: $(cat "$pwdlog")"
fi
gd_block "S827.4 no number after unknown" "$A" 'cd "$TARGET_813" && git checkout -b feature/no-number' "$issue_fake"

test_done
