#!/usr/bin/env bash
# S915 — The launch recipe and its grant are documented once for SDG and adopters; the routing wrapper does not gain the grant (#860; AC1, AC2; F81 boundaries)
# Covers: F81, F75
#
# Seam: tracked text. The launch recipe is named in one place under docs/;
# route-child.sh (F75) contains no writable-root grant. D860-2: the doc also
# states --ignore-rules, both sandbox_workspace_write.exclude_* keys, the
# TMPDIR redirect and why, and that adopters copy them; route-child.sh gains
# none of them.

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
    ("exec-policy flag", r"--ignore-rules"),
    ("why rules are ignored", r"(allow rule|exec-?policy|\.rules).{0,200}(bypass|outside the sandbox)"),
    ("slash-tmp key", r"sandbox_workspace_write\.exclude_slash_tmp=true"),
    ("TMPDIR key", r"sandbox_workspace_write\.exclude_tmpdir_env_var=true"),
    ("temp roots not writable", r"/tmp.{0,200}TMPDIR.{0,200}\bnot\b.{0,40}writable|\bnot\b.{0,40}writable.{0,200}/tmp.{0,200}TMPDIR"),
    ("why: clones live under /tmp", r"clones?.{0,120}/tmp|/tmp.{0,120}clones?"),
    ("TMPDIR redirect", r"TMPDIR.{0,120}\.git/codex-role-tmp"),
    ("redirect removed with the clone", r"codex-role-tmp.{0,200}(removed|deleted|goes away).{0,80}clone"),
    ("adopters copy the inserted set", r"adopter.{0,400}cop(y|ies).{0,300}--ignore-rules.{0,300}(both|exclude_slash_tmp)"),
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
  # Negative control (D860-2): the same text without --ignore-rules is caught.
  python3 -I - "$docs" "$SANDBOX/m2.md" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
open(sys.argv[2], "w").write(t.replace("--ignore-rules", "--rules"))
PY
  [ -n "$(s915_doc_problems "$SANDBOX/m2.md")" ] || fail "S915/mutant-rules — --ignore-rules removed and still accepted"
fi

# F75 keeps routing only: no writable-root grant in the routing wrapper.
grep -n -- '--add-dir\|writable_roots' "$R/route-child.sh" >/dev/null \
  && fail "S915 — route-child.sh carries a writable-root grant (F75 must not gain it)"
# Nor the D860-2 inserted parts: they belong to the launch, not to routing.
grep -n -- '--ignore-rules\|exclude_slash_tmp\|exclude_tmpdir_env_var\|codex-role-tmp' "$R/route-child.sh" >/dev/null \
  && fail "S915 — route-child.sh carries a D860-2 launch setting (F75 must not gain it)"

test_done
