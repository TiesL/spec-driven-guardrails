#!/usr/bin/env bash
# S915 — The launch recipe and its grant are documented once for SDG and adopters; the routing wrapper does not gain the grant (#860; AC1, AC2; F81 boundaries)
# Covers: F81, F75
#
# Seam: tracked text. The launch recipe is named in one place under docs/;
# route-child.sh (F75) contains no writable-root grant.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"

# s915_doc_problems <file>: one line per missing statement; empty when the
# file documents the launch.
s915_doc_problems() {
  python3 -I - "$1" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
flat = re.sub(r"\s+", " ", t.replace("`", "").replace("**", ""))
need = [
    ("launcher command", r"codex-role-launch\.sh -- codex exec"),
    ("grant flag", r"--add-dir"),
    ("sandbox mode", r"workspace-write"),
    ("clone .git only", r"\.git directory"),
    ("linked worktrees refused", r"linked worktree[^.]{0,120}\b(refuse|refused|refuses)\b"),
    ("network stays blocked", r"network[^.]{0,60}\b(blocked|disabled)\b"),
    ("role rules forbid push and gh", r"forbid[^.]{0,40}push[^.]{0,20}gh|push[^.]{0,20}gh[^.]{0,60}forbid"),
    ("not denied at command level", r"(not|neither)[^.]{0,60}command level|command level[^.]{0,60}\bnot\b"),
    ("adopters opt in", r"adopter[^.]{0,200}(own launch|own command|copy)"),
]
for name, rx in need:
    if not re.search(rx, flat, re.I):
        print("missing: " + name)
PY
}

docs="$(git -C "$R" ls-files -- 'docs/*.md' | while IFS= read -r f; do
  grep -l 'codex-role-launch\.sh' "$R/$f" 2>/dev/null
done)"
n="$(printf '%s' "$docs" | awk 'NF{c++} END{print c+0}')"
if [ "$n" != 1 ]; then
  fail "S915 — expected exactly one docs/*.md naming codex-role-launch.sh, found $n: [$docs]"
else
  p="$(s915_doc_problems "$docs")"
  [ -z "$p" ] || fail "S915/$docs — $p"
  # Negative control: the same text without the worktree sentence is caught.
  python3 -I - "$docs" "$SANDBOX/m.md" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w").write(re.sub(r"(?i)linked worktree", "checkout", t))
PY
  [ -n "$(s915_doc_problems "$SANDBOX/m.md")" ] || fail "S915/mutant — the worktree statement removed and still accepted"
fi

# F75 keeps routing only: no writable-root grant in the routing wrapper.
grep -n -- '--add-dir\|writable_roots' "$R/route-child.sh" >/dev/null \
  && fail "S915 — route-child.sh carries a writable-root grant (F75 must not gain it)"

test_done
