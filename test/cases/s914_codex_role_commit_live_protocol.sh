#!/usr/bin/env bash
# S914 — The live Codex commit check (AC1 end to end) is a recorded manual protocol against the real launcher; a PASS or FAIL needs a complete, plausible record (#860; AC1)
# Covers: F81
#
# Seam: the structure of test/behavior/codex-role-commit-live.md plus the
# existence of the launcher it names. The live run itself is never executed
# here: no `codex`, `curl` or network (the S712 manual-evidence convention).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

PROTO="$TEST_REPO_ROOT/test/behavior/codex-role-commit-live.md"
LAUNCH="$TEST_REPO_ROOT/codex-role-launch.sh"

[ -x "$LAUNCH" ] || fail "S914 — the protocol's launcher codex-role-launch.sh is missing or not executable, so the live check cannot run"

# s914_problems <file>: one line per structural problem; empty when sound.
s914_problems() {
  python3 -I - "$1" <<'PY'
import re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
except OSError as e:
    print("protocol unreadable: %s" % e.strerror); sys.exit(0)
problems = []
m = re.search(r"^Status: \*\*(UNRUN|PASS|FAIL)\*\*", text, re.M)
if not m:
    problems.append("no Status line"); status = None
else:
    status = m.group(1)
fields = {
    "Date": r"\d{4}-\d{2}-\d{2}",
    "Head SHA": r"[0-9a-f]{40}",
    "Codex version": r"\d+\.\d+\.\d+",
    "Routing form": r"routed|off|not-yes",
    "Commit SHA": r"[0-9a-f]{40}",
}
filled = []
for f, rx in fields.items():
    v = re.search(r"^- %s: (.*)$" % re.escape(f), text, re.M)
    if not v:
        problems.append("record field missing: " + f); continue
    v = v.group(1).strip()
    if v != "none":
        filled.append(f)
        if not re.fullmatch(rx, v):
            problems.append("record field '%s' is implausible: %r" % (f, v))
    elif status in ("PASS", "FAIL"):
        problems.append("%s without evidence: %s" % (status, f))
if status == "UNRUN" and filled:
    problems.append("UNRUN but evidence is recorded: " + ", ".join(filled))
flat = re.sub(r"\s+", " ", text)
steps = [
    ("isolated clone precondition", r"isolated scratch clone.{0,80}git clone.{0,200}real `?\.git`? directory"),
    ("observable pre-commit hook", r"pre-commit hook.{0,40}observable marker"),
    ("launch through the launcher", r"codex-role-launch\.sh -- codex exec.{0,200}git add.{0,20}git commit"),
    ("failing hook", r"hook exit 1.{0,120}must not be created"),
    ("grant removed", r"without `?--add-dir`?.{0,200}index\.lock.{0,40}Operation not permitted"),
    ("network attempts", r"external connection.{0,200}git push.{0,80}fail for lack of network"),
    ("not command-level denied", r"forbid push and `?gh`?.{0,80}\b(neither|not)\b.{0,40}denied at command level"),
    ("linked worktree refused", r"linked worktree.{0,120}refuse before Codex starts"),
]
pos = 0
for name, rx in steps:
    s = re.search(rx, flat[pos:], re.I)
    if not s:
        problems.append("step missing or out of order: " + name)
    else:
        pos += s.end()
for name, rx in [
    ("runner named", r"maintainer-side orchestrator"),
    ("not in check", r"not run by `?\./check`? or CI"),
    ("one grant", r"exactly one `?--add-dir`?"),
    ("no orchestrator step", r"no orchestrator step"),
]:
    if not re.search(rx, flat, re.I):
        problems.append("rule missing: " + name)
print("\n".join(problems))
PY
}

[ -f "$PROTO" ] || fail "S914 — $PROTO is missing"
p="$(s914_problems "$PROTO")"
[ -z "$p" ] || fail "S914/protocol — $p"

# Synthetic baselines: a complete PASS passes; each mutant is caught.
cp "$PROTO" "$SANDBOX/pass.md"
python3 -I - "$SANDBOX/pass.md" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p).read()
t = re.sub(r"^Status: \*\*\w+\*\*", "Status: **PASS**", t, flags=re.M)
for f, v in [("Date", "2026-12-04"), ("Head SHA", "a" * 40), ("Codex version", "0.166.0"),
             ("Routing form", "routed"), ("Commit SHA", "b" * 40)]:
    t = re.sub(r"^- %s: .*$" % re.escape(f), "- %s: %s" % (f, v), t, flags=re.M)
open(p, "w").write(t)
PY
[ -z "$(s914_problems "$SANDBOX/pass.md")" ] || fail "S914/pass-baseline — a complete PASS record is rejected: $(s914_problems "$SANDBOX/pass.md")"
mutate() { # <name> <python re.sub pattern> <replacement>
  python3 -I - "$SANDBOX/pass.md" "$SANDBOX/m-$1.md" "$2" "$3" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(re.sub(sys.argv[3], sys.argv[4], t, count=1, flags=re.M | re.S))
PY
  cmp -s "$SANDBOX/pass.md" "$SANDBOX/m-$1.md" && { fail "S914/mutant/$1 — fixture: the mutation pattern matched nothing"; return 0; }
  [ -n "$(s914_problems "$SANDBOX/m-$1.md")" ] || fail "S914/mutant/$1 — the structure check passed a broken protocol"
}
mutate sha-none '^- Head SHA: .*?$' '- Head SHA: none'
mutate sha-short '^- Head SHA: .*?$' '- Head SHA: abc123'
mutate date-bad '^- Date: .*?$' '- Date: 4 Dec'
mutate commit-none '^- Commit SHA: .*?$' '- Commit SHA: none'
mutate no-hook-step 'Failing hook: .*?created\.' 'Failing hook: skipped.'
mutate no-lock-step 'index\.lock' 'a lock'
mutate no-network-step 'fail\s+for\s+lack\s+of\s+network' 'are tried'
mutate no-worktree-step 'refuse\s+before\s+Codex\s+starts' 'is tried'
mutate command-denied 'neither\s+executable\s+is\s+denied\s+at\s+command\s+level' 'both are denied at command level'
mutate no-runner 'maintainer-side\s+orchestrator' 'someone'
mutate unrun-filled '^Status: \*\*PASS\*\*' 'Status: **UNRUN**'

test_done
