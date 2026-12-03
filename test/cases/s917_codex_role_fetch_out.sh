#!/usr/bin/env bash
# S917 — The documented fetch-out takes a role's commit from a poisoned role clone into a trusted clone and pushes it by explicit SHA, running nothing the role planted (#860; AC1; D860-3 F1-A)
# Covers: F81
#
# Seam: the two commands of the "After the run: fetch-out" section in the one
# docs/*.md file that names codex-role-launch.sh, run as documented from a
# trusted clone against a fixture role clone whose .git carries executing
# configuration and hooks that write probe files. A positive control runs a
# plain `git status` in a copy of the poisoned clone to show the probes are
# live. Local repositories only: no network, no Codex.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
F="$SANDBOX/fo"
mkdir -p "$F/fired"

doc="$(git -C "$R" ls-files -- 'docs/*.md' | while IFS= read -r f; do
  grep -l 'codex-role-launch\.sh' "$R/$f" 2>/dev/null
done)"
[ "$(printf '%s' "$doc" | awk 'NF{c++} END{print c+0}')" = 1 ] \
  || { fail "S917 — expected exactly one docs/*.md naming codex-role-launch.sh: [$doc]"; test_done; }

# The fetch and push command lines of the fetch-out section, placeholders
# kept: line 1 the fetch, line 2 the push; nothing when either is missing.
cmds="$(python3 -I - "$doc" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"^(#+)\s*After the run: fetch-out\s*$", t, re.M)
if not m:
    sys.exit(0)
rest = t[m.end():]
n = re.search(r"^#{1,%d}\s" % len(m.group(1)), rest, re.M)
sec = rest[:n.start()] if n else rest
f = re.search(r"git fetch file://<[^>\s]+> refs/heads/<[^>\s]+>:refs/remotes/codex-role/<[^>\s]+>", sec)
p = re.search(r"git push origin <[^>\s]*sha[^>\s]*>:refs/heads/<[^>\s]+>", sec, re.I)
if f and p:
    print(f.group(0)); print(p.group(0))
PY
)"
fetch_cmd="$(sed -n 1p <<<"$cmds")"
push_cmd="$(sed -n 2p <<<"$cmds")"
if [ -z "$fetch_cmd" ] || [ -z "$push_cmd" ]; then
  fail "S917 — $doc has no section \"After the run: fetch-out\" with \`git fetch file://<role clone> refs/heads/<branch>:refs/remotes/codex-role/<branch>\` and \`git push origin <sha>:refs/heads/<branch>\`"
  test_done
fi

# Fixture: a bare origin, a role clone with a commit on its wip branch, and a
# trusted clone, all local.
wip=wip/860-fixture
git init -q --bare -b main "$F/origin.git"
git clone -q "$F/origin.git" "$F/seed" 2>/dev/null
echo base >"$F/seed/README"
git -C "$F/seed" add README && git -C "$F/seed" commit -q -m base && git -C "$F/seed" push -q origin main
git clone -q "$F/origin.git" "$F/role"
git clone -q "$F/origin.git" "$F/trusted"
git -C "$F/role" checkout -q -b "$wip"
printf '* filter=x\n' >"$F/role/.gitattributes"
echo role >"$F/role/work.txt"
git -C "$F/role" add -A && git -C "$F/role" commit -q -m role
sha="$(git -C "$F/role" rev-parse HEAD)"
trusted_head="$(git -C "$F/trusted" rev-parse HEAD)"

# Poison the role clone by writing files only (no git runs there afterwards).
probe() { printf '#!/bin/sh\n: >"%s/fired/%s"\nexit 1\n' "$F" "$1" >"$2"; chmod +x "$2"; }
mkdir -p "$F/probes"
for k in fsmonitor pager sshcommand editor diffexternal filter-clean filter-smudge \
  filter-process packobjectshook alternaterefs credential; do
  probe "$k" "$F/probes/$k"
done
cat >>"$F/role/.git/config" <<EOF
[core]
	fsmonitor = $F/probes/fsmonitor
	pager = $F/probes/pager
	sshCommand = $F/probes/sshcommand
	editor = $F/probes/editor
	alternateRefsCommand = $F/probes/alternaterefs
[diff]
	external = $F/probes/diffexternal
[filter "x"]
	clean = $F/probes/filter-clean
	smudge = $F/probes/filter-smudge
	process = $F/probes/filter-process
[uploadpack]
	packObjectsHook = $F/probes/packobjectshook
[credential]
	helper = $F/probes/credential
EOF
for h in pre-push post-checkout reference-transaction pre-auto-gc post-index-change \
  fsmonitor-watchman post-merge pre-commit post-commit pre-receive update \
  post-receive post-update push-to-checkout post-rewrite; do
  probe "hook-$h" "$F/role/.git/hooks/$h"
done

# Positive control: in a copy, a plain `git status` runs the planted code.
cp -R "$F/role" "$F/role-copy"
git -C "$F/role-copy" status >/dev/null 2>&1
[ -n "$(ls -A "$F/fired")" ] || fail "S917/control — a plain git status in the poisoned copy ran nothing; the probes are not live"
rm -f "$F/fired/"*

# The documented commands, placeholders filled, from the trusted clone.
run_doc() { # <label> <command line with placeholders> [<role clone path>]
  # <...sha...> is the role's commit; the role-clone path fills the first other
  # placeholder when given; every other placeholder is the wip branch.
  (cd "$F/trusted" && python3 -I - "$2" "$3" "$wip" "$sha" <<'PY2'
import re, shlex, subprocess, sys
line, first, wip, sha = sys.argv[1:5]
seen = []
def sub(m):
    if "sha" in m.group(1).lower():
        return sha
    if first and not seen:
        seen.append(1)
        return first
    return wip
sys.exit(subprocess.call([re.sub(r"<([^>]+)>", sub, w) for w in shlex.split(line)]))
PY2
  ) >"$F/$1.out" 2>&1 || fail "S917/$1 — the documented $1 failed: $(cat "$F/$1.out")"
}
run_doc fetch "$fetch_cmd" "$F/role"
run_doc push "$push_cmd" ""

[ -z "$(ls -A "$F/fired")" ] || fail "S917 — the fetch-out ran planted code: [$(ls -A "$F/fired" | tr '\n' ' ')]"
[ "$(git -C "$F/trusted" rev-parse -q --verify "refs/remotes/codex-role/$wip")" = "$sha" ] \
  || fail "S917 — the trusted clone's refs/remotes/codex-role/$wip is not the role's commit $sha"
[ "$(git -C "$F/origin.git" rev-parse -q --verify "refs/heads/$wip")" = "$sha" ] \
  || fail "S917 — origin's $wip is not the role's commit $sha after the explicit-SHA push"
[ "$(git -C "$F/trusted" rev-parse HEAD)" = "$trusted_head" ] && [ ! -e "$F/trusted/.gitattributes" ] \
  || fail "S917 — the fetch-out checked the role's commit out into the trusted clone"
[ -z "$(ls -A "$F/fired")" ] || fail "S917 — inspecting the trusted clone ran planted code: [$(ls -A "$F/fired" | tr '\n' ' ')]"

test_done
