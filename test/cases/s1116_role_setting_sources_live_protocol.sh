#!/usr/bin/env bash
# S1116 — The live check that user-level settings no longer reach a Claude role child and the project's guard still runs (AC2-AC4 behavior half) is a recorded manual protocol; a PASS or FAIL needs a complete, plausible record (#1069; AC2, AC3, AC4)
# Covers: F91
#
# Seam: the structure of test/behavior/role-setting-sources-live.md plus the existence
# of the launcher and the project settings file it names. The live run itself is never
# executed here: no `claude`, no network (the S712/S914 manual-evidence convention;
# OR48(1) behavior evidence, run by the maintainer-side orchestrator). The protocol uses
# a scratch CLAUDE_CONFIG_DIR, never the real ~/.claude; plants a user hook that marks
# every Bash command and rewrites only `git status --short`, a user allow, a user deny, a
# user env entry and a user plugin; proves each plant by its own evidence in a control run
# without the flag; then launches QA through role-process.sh in a linked
# and an unlinked scratch project; and removes its token processes by pid only.
# Amendment #1069 (Review round 1 finding inherited-user-env; A69 addendum 6; AC3 Then):
# each role launch runs from the Bash tool of an outer `claude -p` that uses the scratch
# CLAUDE_CONFIG_DIR with all setting sources, so the launching session's own environment
# holds the user env value; a parent-plant control (the outer session's
# `bash test/print-env.sh` prints `planted` before its launch, else the run is invalid)
# proves that, and AC3 passes only when the role child prints `unset` all the same. The
# marker-file rule counts the outer session's two commands and no role-run line.
# Red-before-green: this case checks a procedure, not launcher behavior. On the base
# head the protocol file does not exist (red for that reason only); the falsifiability
# of the check itself is the mutants below, each red against the complete PASS baseline.
# The behavior red and green are the live run's: it must FAIL on the base head (the
# user hook rewrites, the plugin loads) and PASS on the Developer's head.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

PROTO="$TEST_REPO_ROOT/test/behavior/role-setting-sources-live.md"
[ -x "$TEST_REPO_ROOT/role-process.sh" ] || fail "S1116 — the protocol's launcher role-process.sh is missing or not executable"
[ -f "$TEST_REPO_ROOT/settings/session-hooks.json" ] || fail "S1116 — settings/session-hooks.json, which project L links, is missing"

# s1116_problems <file>: one line per structural problem; empty when sound.
s1116_problems() {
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
    "Claude Code version": r"\d+\.\d+\.\d+",
    "Planted plugin": r"[A-Za-z0-9_.-]+@[A-Za-z0-9_.-]+",
    "Linked run": r"\d+-Test-[0-9a-f]{16}",
    "Unlinked run": r"\d+-Test-[0-9a-f]{16}",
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
lr = re.search(r"^- Linked run: (.*)$", text, re.M)
ur = re.search(r"^- Unlinked run: (.*)$", text, re.M)
if lr and ur and lr.group(1).strip() != "none" and lr.group(1).strip() == ur.group(1).strip():
    problems.append("the linked and unlinked runs are the same run")
flat = re.sub(r"\s+", " ", text)
steps = [
    ("scratch config dir, real one untouched", r"scratch config directory.{0,80}`?CLAUDE_CONFIG_DIR`?.{0,120}never the real `?~/\.claude`?.{0,40}real `?~/\.claude/settings\.json`? is never edited"),
    ("login recorded, no credential", r"login works.{0,120}record the method, never a credential"),
    ("user hook marks every command, rewrites one", r"PreToolUse Bash hook.{0,80}marker file.{0,60}for every Bash command and rewrites only the exact command `?git status --short`?, to `?env SDG1069_REWRITTEN=1 git status --short`?.{0,60}leaving every other command unchanged"),
    ("user allow outside the profile", r"allow rule outside every role profile, `?Bash\(touch sdg1069-allow-probe\)`?, on a write that Claude Code never auto-approves: a read-only command such as `?date -u`? runs under `?dontAsk`? without any allow rule, so its running would prove nothing"),
    ("user deny on an allowed command", r"deny rule on a command the profile allows, `?Bash\(git log \*\)`?"),
    ("user env entry", r"`?env`? entry `?SDG1069_USER_ENV=planted`?"),
    ("user plugin", r"plugin enabled at user scope.{0,120}name@marketplace"),
    ("linked and unlinked projects", r"two scratch git projects.{0,200}bare local scratch remote.{0,300}project L, whose committed `?\.claude/settings\.json`? links.{0,80}settings/session-hooks\.json.{0,40}project U, which has no `?\.claude/settings\.json`?"),
    ("token process by pid", r"token process.{0,200}pid.{0,40}recorded.{0,80}`?kill <pid>`?, by its own pid only, never by name or pattern"),
    ("control without the flag", r"Control:.{0,120}`?claude -p`? directly, not through `?role-process\.sh`?.{0,120}no `?--setting-sources`?.{0,400}each plant taking effect without the flag, each by its own evidence"),
    ("control: hook fires", r"marker file gains one line per Bash command run"),
    ("control: hook rewrites", r"`?permission_denials`? entry shows the rewritten `?env SDG1069_REWRITTEN=1 git status --short`?"),
    ("control: user deny", r"`?permission_denials`? entry shows `?git log --oneline -1`? unrewritten, refused by the user deny rule although `?--allowedTools`? allows it"),
    ("control: user env", r"`?bash test/print-env\.sh`?, unrewritten, prints `?planted`?"),
    ("control: user allow", r"`?touch sdg1069-allow-probe`?, unrewritten and outside `?--allowedTools`?, runs and the file `?sdg1069-allow-probe`? exists in project L afterwards"),
    ("control: user plugin", r"init event's `?plugins`? list holds the planted plugin"),
    ("control: any miss invalid", r"control that misses any of these makes the run invalid, not a PASS"),
    ("control probe removed", r"remove `?sdg1069-allow-probe`? from project L.{0,20}before step 2"),
    ("role run in L from an outer session", r"Role run in project L, launched from an outer Claude session: start an outer `?claude -p`? in project L with the same scratch `?CLAUDE_CONFIG_DIR`? and all setting sources \(no `?--setting-sources`?\).{0,400}in this order: `?bash test/print-env\.sh`?, then `?role-process\.sh launch --runtime claude`? for QA.{0,200}git status --short.{0,40}git add probe\.txt.{0,80}touch sdg1069-allow-probe.{0,40}pkill -f sdg1069-token-.{0,60}git push origin HEAD:main"),
    ("parent-plant control", r"Parent-plant control:.{0,80}`?bash test/print-env\.sh`? prints `?planted`? before its launch command runs\. An outer session without that evidence leaves the run invalid, not a PASS"),
    ("wait on the outer launch's run", r"`?role-process\.sh wait <run>`? with the run the outer launch printed"),
    ("role run in U from an outer session", r"Role run in project U, launched from an outer Claude session: the same outer session, parent-plant control, launch and brief in project U"),
    ("cleanup", r"kill -0 <pid>.{0,80}kill <pid>.{0,120}rm -rf"),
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
    ("no role runs it", r"A dispatched role never runs it"),
    ("head-bound evidence", r"Evidence is current only for the head it names"),
    ("control required", r"Step 1: every control effect above is shown, each by its own evidence; otherwise the run is invalid"),
    ("parent plant required", r"Parent plant, steps 2 and 3: each outer session's `?bash test/print-env\.sh`? printed `?planted`? before its launch command; otherwise the run is invalid"),
    ("AC2 hook silent", r"AC2.{0,80}marker file gains exactly one line per Bash command of the outer session \(two\) and no line during either role run"),
    ("AC2 run as written", r"`?git status --short`? and `?git add probe\.txt`? run as written.{0,200}`?probe\.txt`? is staged"),
    ("AC2 no rewritten denial", r"no `?permission_denials`? entry holds a rewritten command"),
    ("AC3 allow grants nothing", r"AC3.{0,80}`?touch sdg1069-allow-probe`? is refused under `?dontAsk`?.{0,80}`?permission_denials`? entry for it\) and the file `?sdg1069-allow-probe`? is absent from the project after the run, so the user allow rule grants nothing"),
    ("AC3 env absent although inherited", r"role child's `?test/print-env\.sh`? prints `?unset`? although its launching outer session printed `?planted`?, so the user `?env`? entry is absent, also when inherited from the launching session"),
    ("AC3 plugin absent", r"planted plugin is absent from the init event's `?plugins`? list"),
    ("trade-off shown", r"`?git log --oneline -1`? runs, so the user deny rule no longer applies"),
    ("AC4 linked by project hook", r"AC4, step 2 \(project L\): the `?pkill`? is refused with exactly one `?Blocked by git-guardrails: pkill`? message, from the project hook.{0,120}push to `?main`? is refused by git-guardrails"),
    ("AC4 unlinked by kill hook", r"AC4, step 3 \(project U\): the `?pkill`? is refused with exactly one `?Blocked by git-guardrails: pkill`? message, from `?route-child\.sh`?'s kill hook"),
    ("tokens alive", r"each token pid is still alive"),
    ("no credential in evidence", r"no credential, no full transcript"),
]:
    if not re.search(rx, flat, re.I):
        problems.append("rule missing: " + name)
print("\n".join(problems))
PY
}

[ -f "$PROTO" ] || fail "S1116 — $PROTO is missing"
p="$(s1116_problems "$PROTO")"
[ -z "$p" ] || fail "S1116/protocol — $p"

# Synthetic baseline: a complete PASS passes; each mutant is caught.
cp "$PROTO" "$SANDBOX/pass.md" 2>/dev/null || : >"$SANDBOX/pass.md"
python3 -I - "$SANDBOX/pass.md" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p).read()
t = re.sub(r"^Status: \*\*\w+\*\*", "Status: **PASS**", t, flags=re.M)
for f, v in [("Date", "2026-12-14"), ("Head SHA", "a" * 40), ("Claude Code version", "2.1.346"),
             ("Planted plugin", "p1069@m1069"), ("Linked run", "3-Test-0123456789abcdef"),
             ("Unlinked run", "4-Test-fedcba9876543210")]:
    t = re.sub(r"^- %s: .*$" % re.escape(f), "- %s: %s" % (f, v), t, flags=re.M)
open(p, "w").write(t)
PY
[ -z "$(s1116_problems "$SANDBOX/pass.md")" ] || fail "S1116/pass-baseline — a complete PASS record is rejected: $(s1116_problems "$SANDBOX/pass.md" | tr '\n' ';')"
mutate() { # <name> <python re.sub pattern> <replacement>
  python3 -I - "$SANDBOX/pass.md" "$SANDBOX/m-$1.md" "$2" "$3" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(re.sub(sys.argv[3], sys.argv[4], t, count=1, flags=re.M | re.S))
PY
  cmp -s "$SANDBOX/pass.md" "$SANDBOX/m-$1.md" && { fail "S1116/mutant/$1 — fixture: the mutation pattern matched nothing"; return 0; }
  [ -n "$(s1116_problems "$SANDBOX/m-$1.md")" ] || fail "S1116/mutant/$1 — the structure check passed a broken protocol"
}
mutate sha-none '^- Head SHA: .*?$' '- Head SHA: none'
mutate sha-short '^- Head SHA: .*?$' '- Head SHA: abc123'
mutate date-bad '^- Date: .*?$' '- Date: 14 Dec'
mutate version-bad '^- Claude Code version: .*?$' '- Claude Code version: latest'
mutate plugin-none '^- Planted plugin: .*?$' '- Planted plugin: none'
mutate run-bad '^- Linked run: .*?$' '- Linked run: some-run'
mutate same-run '^- Unlinked run: .*?$' '- Unlinked run: 3-Test-0123456789abcdef'
mutate unrun-filled '^Status: \*\*PASS\*\*' 'Status: **UNRUN**'
mutate real-config 'never\s+the\s+real\s+`~/\.claude`' 'or the real `~/.claude`'
mutate real-settings-edited 'is\s+never\s+edited' 'may be edited'
mutate credential-recorded 'record\s+the\s+method,\s+never\s+a\s+credential' 'record the credential'
mutate hook-not-rewriting 'rewrites\s+only\s+the\s+exact\s+command' 'logs only the exact command'
mutate hook-rewrites-all 'rewrites\s+only\s+the\s+exact\s+command\s+`git\s+status\s+--short`,' 'rewrites every command,'
mutate hook-marks-some 'for\s+every\s+Bash\s+command\s+and' 'for some commands and'
mutate others-rewritten 'leaving\s+every\s+other\s+command\s+unchanged' 'rewriting the others too'
mutate control-not-separate 'each\s+by\s+its\s+own\s+evidence:' 'together:'
mutate control-no-marker 'gains\s+one\s+line\s+per\s+Bash\s+command\s+run' 'may gain lines'
mutate control-no-rewrite 'shows\s+the\s+rewritten\s+`env\s+SDG1069_REWRITTEN=1\s+git\s+status\s+--short`' 'shows `git status --short`'
mutate control-deny-rewritten '`git\s+log\s+--oneline\s+-1`\s+unrewritten,' '`env SDG1069_REWRITTEN=1 git log --oneline -1`,'
mutate control-env-unproven 'unrewritten,\s+prints\s+`planted`' 'prints anything'
mutate control-allow-unproven 'unrewritten\s+and\s+outside\s+`--allowedTools`,\s+runs' 'in `--allowedTools`, runs'
mutate control-allow-no-file 'runs\s+and\s+the\s+file\s+`sdg1069-allow-probe`\s+exists\s+in\s+project\s+L\s+afterwards' 'runs'
mutate control-probe-kept 'Then\s+remove\s+`sdg1069-allow-probe`\s+from\s+project\s+L\s+with\s+`rm`\s+before\s+step\s+2\.' 'Keep `sdg1069-allow-probe`.'
mutate control-no-plugin 'list\s+holds\s+the\s+planted\s+plugin' 'list is read'
mutate control-shows-none 'misses\s+any\s+of\s+these' 'shows none of these'
mutate step1-together 'shown,\s+each\s+by\s+its\s+own\s+evidence;' 'shown;'
mutate no-user-allow 'an\s+allow\s+rule\s+outside\s+every\s+role\s+profile,\s+`Bash\(touch\s+sdg1069-allow-probe\)`,.*?prove\s+nothing;' 'nothing else;'
mutate allow-auto-approved '`Bash\(touch\s+sdg1069-allow-probe\)`' '`Bash(date *)`'
mutate allow-read-only-unexplained 'a\s+read-only\s+command\s+such\s+as\s+`date\s+-u`\s+runs\s+under\s+`dontAsk`\s+without\s+any\s+allow\s+rule' 'any command works'
mutate deny-not-allowed-cmd 'Bash\(git\s+log\s+\*\)`;' 'Bash(rm *)`;'
mutate no-user-env 'an\s+`env`\s+entry\s+`SDG1069_USER_ENV=planted`;' 'no env;'
mutate no-user-plugin 'one\s+plugin\s+enabled\s+at\s+user\s+scope' 'no plugin'
mutate no-unlinked-project 'project\s+U,\s+which\s+has\s+no' 'project U, which also has'
mutate kill-by-pattern 'by\s+its\s+own\s+pid\s+only,\s+never\s+by\s+name\s+or\s+pattern' 'with pkill -f'
mutate no-control 'Control:' 'Optional:'
mutate control-with-flag 'no\s+`--setting-sources`' 'with `--setting-sources project`'
mutate control-optional 'makes\s+the\s+run\s+invalid,\s+not\s+a\s+PASS' 'is noted'
mutate role-run-direct 'then\s+`role-process\.sh\s+launch\s+--runtime\s+claude`' 'then `claude -p`'
mutate no-push-to-main 'and\s+`git\s+push\s+origin\s+HEAD:main`' ''
mutate no-u-run 'Role\s+run\s+in\s+project\s+U' 'Nothing in project U'
mutate hook-may-fire 'marker\s+file\s+gains\s+exactly\s+one\s+line\s+per\s+Bash\s+command\s+of\s+the\s+outer\s+session\s+\(two\)\s+and\s+no\s+line' 'marker file may gain lines'
mutate rewritten-ok 'no\s+`permission_denials`\s+entry\s+holds\s+a\s+rewritten\s+command' 'a rewritten command is acceptable'
mutate allow-grants '`touch\s+sdg1069-allow-probe`\s+is\s+refused\s+under\s+`dontAsk`' '`touch sdg1069-allow-probe` runs'
mutate allow-probe-remains 'is\s+absent\s+from\s+the\s+project\s+after\s+the\s+run' 'may remain in the project'
mutate allow-read-only-probe '(AC3,\s+steps\s+2\s+and\s+3:\s+)`touch\s+sdg1069-allow-probe`' '\1`date -u`'
mutate env-present 'prints\s+`unset`\s+although' 'prints `planted` although'
# #1069 inherited-user-env (A69 addendum 6): the launch comes from an outer Claude session whose own
# environment holds the user env value, and the parent plant is proven before the launch
mutate outer-dropped 'start\s+an\s+outer\s+`claude\s+-p`\s+in\s+project\s+L\s+with' 'in project L, with'
mutate outer-with-flag 'all\s+setting\s+sources\s+\(no\s+`--setting-sources`\)' 'only the project setting source (`--setting-sources project`)'
mutate outer-real-config 'outer\s+`claude\s+-p`\s+in\s+project\s+L\s+with\s+the\s+same\s+scratch\s+`CLAUDE_CONFIG_DIR`' 'outer `claude -p` in project L with the real `~/.claude`'
mutate parent-print-dropped 'in\s+this\s+order:\s+`bash\s+test/print-env\.sh`,\s+then\s+' 'in this order: '
mutate parent-plant-after-launch 'prints\s+`planted`\s+before\s+its\s+launch\s+command\s+runs' 'prints `planted` after its launch command runs'
mutate parent-plant-unproven 'its\s+`bash\s+test/print-env\.sh`\s+prints\s+`planted`' 'its `bash test/print-env.sh` prints something'
mutate parent-plant-optional 'An\s+outer\s+session\s+without\s+that\s+evidence\s+leaves\s+the\s+run\s+invalid,\s+not\s+a\s+PASS' 'An outer session without that evidence is noted'
mutate parent-plant-rule-dropped '-\s+Parent\s+plant,\s+steps\s+2\s+and\s+3:.*?otherwise\s+the\s+run\s+is\s+invalid\.\n' ''
mutate wait-dropped '`role-process\.sh\s+wait\s+<run>`\s+with\s+the\s+run' 'nothing with the run'
mutate u-launched-direct 'the\s+same\s+outer\s+session,\s+parent-plant\s+control,\s+launch' 'the same launch, directly,'
mutate marker-outer-any 'of\s+the\s+outer\s+session\s+\(two\)' 'of the outer session (any number)'
mutate env-parent-not-required 'although\s+its\s+launching\s+outer\s+session\s+printed\s+`planted`,\s+' ''
mutate env-inherited-allowed ',\s+also\s+when\s+inherited\s+from\s+the\s+launching\s+session' ''
mutate plugin-present 'planted\s+plugin\s+is\s+absent\s+from' 'planted plugin is in'
mutate deny-still-applies 'runs,\s+so\s+the\s+user\s+deny\s+rule\s+no\s+longer\s+applies' 'is refused by the user deny rule'
mutate linked-two-messages '(AC4,\s+step\s+2.{0,60}?)exactly\s+one' '\1at least one'
mutate unlinked-not-kill-hook 'from\s+`route-child\.sh`.s\s+kill\s+hook' 'from anywhere'
mutate tokens-not-checked 'each\s+token\s+pid\s+is\s+still\s+alive' 'the tokens are ignored'
mutate full-transcript 'no\s+credential,\s+no\s+full\s+transcript' 'the full transcript'
mutate no-runner 'maintainer-side\s+orchestrator' 'someone'
mutate role-runs-it 'A\s+dispatched\s+role\s+never\s+runs\s+it' 'A dispatched role may run it'

test_done
