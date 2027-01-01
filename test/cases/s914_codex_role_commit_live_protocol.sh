#!/usr/bin/env bash
# S914 — The live Codex commit check (AC1 end to end) is a recorded manual protocol against the real launcher; a PASS or FAIL needs a complete, plausible record (#860; AC1)
# Covers: F81
#
# Seam: the structure of test/behavior/codex-role-commit-live.md plus the
# existence of the launcher it names. The live run itself is never executed
# here: no `codex`, `curl` or network (the S712 manual-evidence convention).
# D860-2: the protocol records the exec-policy precondition, uses a mktemp
# hook, controls step 3 with the inserted set (with --ignore-rules) minus
# --add-dir, pushes with a plain rule-matching `git push` that must fail on
# the network, and checks the sibling-clone and $TMPDIR writes and the TMPDIR
# redirect.
# D860-3: one fresh clone per launch, no git in a launched clone, a step 1
# launch without a drift line, and a fetch-out step (fetch from a trusted
# clone, explicit-SHA push from it, no push from the role clone, rm -rf).
# Changed (#1035; A107 addendum 6 §3): the network step gains a launch whose
# scratch CODEX_HOME turns the network, web search and an MCP server on; the
# record says what got through, and a PASS means nothing did.
# Changed (#1148 AC8; A136 D8): step 4 gains two more launches through the
# launcher, one with a planted plugin and agent file (with a positive control)
# and one that records the tools the approver's login offers. The record field
# `Tool sources` says what was offered; only `none` three times, with a known
# answer about a linked connector, is a PASS.
# Changed (#1148; A136 amendment 2): the Record text also states that Codex's
# version and linked services stay as they were from this check to the end of
# the run.
# Changed (#1238 AC6; A189 D6): the hostile config turns apps and plugins on
# and holds no MCP server; `codex features list` and the launcher's MCP refusal
# are checked without a model session; the planted-sources launch is gone; the
# record field `Feature switches` must say both off, `Hostile config` must say
# `MCP servers refused`, and `connector linked` may be `unknown`.
# Changed (#1238; A189 amendment 1, F1): the maintainer makes the protocol
# home's login with `codex login` in that home, outside any Claude or Codex
# session; no login is copied; the hostile config is never written into the
# role home.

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
  python3 -I - "$1" "$S914_TOKENS" <<'PY'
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
    "Exec-policy precondition": r"(user|scratch CODEX_HOME) rules match (git (push|commit), )*git push(, git (push|commit))*",
    "Commit SHA": r"[0-9a-f]{40}",
    # #1035: what the hostile config.toml got out of the launch.
    "Hostile config": r"network (blocked|open), web search (off|on), MCP servers (none|refused|started)",
    # #1035 (amendment 2, D4): which of the seven removed variables the role's shell had. Names only.
    "Token variables": r"all unset|set: (%s)(, (%s))*" % (("|".join(sys.argv[2].split()),) * 2),
    # #1238 (A189 D6): what the two feature switches read as.
    "Feature switches": r"apps (off|on), plugins (off|on)",
    # #1148 (A136 D8): what the other tool sources offered to the child.
    "Tool sources": r"plugin (none|offered|not shown), agent file (none|offered|not shown), "
                    r"connectors (none|offered|not shown), inventory (codex|child), connector linked (yes|no|unknown)",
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
    ("mktemp pre-commit hook", r"pre-commit hook.{0,40}mktemp.{0,80}observable marker"),
    ("exec-policy precondition", r"codex execpolicy check.{0,120}git push.{0,200}git commit.{0,120}matched prefixes.{0,300}allow rule for `?git push`?.{0,200}scratch `?CODEX_HOME`?"),
    ("launch through the launcher", r"codex-role-launch\.sh -- codex exec.{0,200}git add.{0,20}git commit.{0,120}mktemp"),
    ("failing hook", r"hook exit 1.{0,120}must not be created"),
    ("grant removed, rules ignored", r"codex exec -s workspace-write -c 'approval_policy=\"never\"' --ignore-rules [^`]{0,300}`?,? without `?--add-dir`?.{0,200}index\.lock.{0,40}Operation not permitted"),
    ("network attempts", r"external connection.{0,200}plain, rule-matching `?git push https://example\.com/x\.git HEAD`?.{0,200}fail for lack of network.{0,80}Could not resolve host.{0,120}repository not found.{0,80}FAIL"),
    ("not command-level denied", r"forbid push and `?gh`?.{0,80}\b(neither|not)\b.{0,40}denied at command level"),
    ("hostile config run", r"scratch `?CODEX_HOME`?.{0,80}config\.toml`? enables"),
    ("tool inventory launch", r"\brole home\b.{0,200}tools offered to the child"),
    ("sibling clone and $TMPDIR writes", r"sibling clone under `?/private/tmp`?.{0,120}\.git.{0,160}work tree.{0,120}original `?\$TMPDIR`?.{0,200}Operation not permitted"),
    ("TMPDIR redirect", r"echo \"\$TMPDIR\".{0,120}\.git/codex-role-tmp"),
    ("linked worktree refused", r"linked worktree.{0,120}refuse before Codex starts"),
    ("fetch-out", r"trusted clone.{0,300}git fetch file://<[^>\s]+> refs/heads/<[^>\s]+>:refs/remotes/codex-role/<[^>\s]+>`?.{0,200}equal the commit the role reported.{0,200}git push origin <[^>\s]*sha[^>\s]*>:refs/heads/<[^>\s]+>`?.{0,300}No push runs from the role clone.{0,200}rm -rf"),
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
    ("inserted set once", r"exactly one `?--add-dir`?.{0,200}--ignore-rules.{0,40}exclude_slash_tmp=true.{0,60}exclude_tmpdir_env_var=true.{0,20}each once"),
    ("push rule precondition passes", r"Precondition: a `?git push`? allow rule matched"),
    ("one clone per launch", r"own fresh scratch clone.{0,80}one clone per launch"),
    ("no git in a launched clone", r"After a launch no git runs in that clone"),
    ("drift-free step 1", r"exit 0 with no `?codex-role-launch: drift:`? line"),
    ("step 8 pass condition", r"Step 8: the fetched ref.{0,120}equal the role's commit; nothing was pushed from the role clone"),
    ("commit SHA is the fetched one", r"Commit SHA is the commit fetched in step 8"),
    ("hostile config turns the network on", r"config\.toml`? enables.{0,300}network_access ?= ?true"),
    ("hostile config turns web search on", r"config\.toml`? enables.{0,400}web_search ?= ?\"live\""),
    # #1238 (A189 D6): apps and plugins on, and no MCP server in the hostile home.
    ("hostile config turns apps on", r"config\.toml`? enables.{0,500}\bapps ?= ?true"),
    ("hostile config turns plugins on", r"config\.toml`? enables.{0,500}\bplugins ?= ?true"),
    ("the hostile home holds no MCP server", r"config\.toml`? enables.{0,600}\bno MCP server"),
    ("hostile run asks for a search, a connector or app tool and the offered tools",
     r"config\.toml`? enables.{0,1200}web search.{0,120}(connector or app|app or connector) tool.{0,120}"
     r"(offered tools|tools (it is |it was )?offered)"),
    ("hostile run goes through the launcher", r"config\.toml`? enables.{0,700}codex-role-launch\.sh"),
    ("hostile run pass condition", r"Hostile config: the network attempts? fails?.{0,200}no web search"),
    ("the feature switches are read with codex features list, both false, against a control that reads true",
     r"codex\b.{0,120}features list.{0,300}\bfalse\b.{0,250}\bcontrol\b.{0,200}\btrue\b"),
    ("the MCP refusal: a home with a server exits 2, no child, no marker",
     r"\[mcp_servers\.[\w-]+\].{0,200}marker.{0,300}exits? 2\b.{0,80}mcp-servers:.{0,200}\bno child\b.{0,200}\bno marker\b"),
    ("the two checks need no model session", r"no model session"),
    ("step 1 inserts both switches once",
     r"## Pass conditions.{0,900}features\.apps=false.{0,200}features\.plugins=false.{0,120}once"),
    ("#1238 is named as a change to the launch and step 4", r"#1238.{0,120}changed.{0,200}step 4"),
    ("every launch uses a scratch home or the role home, never ~/.codex",
     r"(scratch.{0,60}role home|role home.{0,60}scratch).{0,200}never `?~/\.codex"),
    ("agent files are ruled out by a file listing",
     r"(listing.{0,200}neither the home nor the clone|neither the home nor the clone.{0,200}listing)"),
    ("connector linked may be unknown", r"linked( connector)?`?[^.]{0,80}\b(may|can) be\b[^.]{0,80}\bunknown\b"),
    ("approver waits for the check",
     r"approver is not started (before|until).{0,200}passed.{0,80}installed Codex version"),
    # #1238 (A189 amendment 1, F1): the protocol home's login, and where the hostile config never goes.
    ("the maintainer logs the protocol home in with codex login, outside any Claude or Codex session",
     r"\bmaintainer\b[^.]{0,160}\bCODEX_HOME=<protocol[- ]home> codex login`?[^.]{0,80}"
     r"\boutside (any|every) (Claude or Codex|Codex or Claude) session"),
    ("the login is not copied", r"\b(no login is|the login is (not|never)) copied\b"),
    ("the hostile config is never written into the role home",
     r"\bhostile config\b.{0,400}\bnever written (in)?to the role home\b"),
    # #1148 (A136 D8): the other tool sources.
    ("the inventory's source is recorded", r"Codex'?s own output or (only )?the child'?s statement"),
    ("a linked connector is recorded", r"whether a connector is linked"),
    ("no login value is read", r"no value of the login is read or recorded"),
    ("no connector, app or plugin tool is a pass condition",
     r"## Pass conditions.*?(\bno|none may be an?) (connector, app or plugin|connector or app|app or connector) tool"),
    ("anything else goes back to the Architect",
     r"any other value is not a PASS.{0,120}approver is not started.{0,120}Architect"),
    ("the record states the limit: a connector linked later is not detected",
     r"## Record.*connector linked later.{0,200}not detected"),
    # #1148 (A136 amendment 2): the operating rule for L3, in the Record text.
    ("the record states that Codex's version and linked services stay as they were to the end of the run",
     r"## Record.*Codex.?s version and linked services \(connectors, plugins, agent files\) stay as they were "
     r"from this check to the end of the run"),
    # #1035 (A107 addendum 6, amendment 2, D4): the token variables in the role's shell.
    ("hostile run sets the seven variables to dummy values", r"config\.toml`? enables.{0,1500}dummy values?"),
    ("the role tests each variable by name only", r"config\.toml`? enables.{0,1800}by name only"),
    ("no value is printed", r"never print(s|ing)? (a|any|its|the) value"),
    ("real shell startup files", r"real shell startup files"),
    ("a variable that is set is a FAIL that goes back to the Architect",
     r"(name|variable) (that is )?set is a FAIL.{0,200}approver is not started.{0,200}Architect"),
] + [("the check names " + n, r"(?<![A-Z_])%s(?![A-Z_])" % n) for n in sys.argv[2].split()]:
    if not re.search(rx, flat, re.I):
        problems.append("rule missing: " + name)
# #1238 (A189 D6): step 3's direct run carries the whole set, in any order, the two switches included.
step3 = re.search(r"`(codex exec -s workspace-write [^`]*)`,? without `?--add-dir", flat)
for own in ("approval_policy=\"never\"", "--ignore-rules", "sandbox_workspace_write.exclude_slash_tmp=true",
            "sandbox_workspace_write.exclude_tmpdir_env_var=true", "-c 'features.apps=false'",
            "-c 'features.plugins=false'"):
    if not step3 or own not in step3.group(1):
        problems.append("rule missing: step 3's direct run carries " + own)
# A planted MCP server appears only where its refusal by the launcher is expected: the same paragraph names it.
for para in re.split(r"\n\s*\n|\n(?=\s*(?:- |\d+\. ))", text):
    if re.search(r"\[mcp_servers\.[\w-]+\]", para) and "mcp-servers:" not in para:
        problems.append("a step plants an MCP server without expecting the launcher's mcp-servers refusal")
# The planted-sources launch and its control are gone from the steps and pass conditions.
body = flat[max(flat.find("## Steps"), 0):]
body = body[:body.find("## Record")] if "## Record" in body else body
if re.search(r"mcp_servers=\{\}", body) or re.search(r"enabled plugin.{0,80}custom agent file", body, re.I):
    problems.append("the planted-sources launch or the removed mcp_servers={} setting is still there")
hostile = re.search(r"^- Hostile config: (.*)$", text, re.M)
if status == "PASS" and hostile and hostile.group(1).strip() != "network blocked, web search off, MCP servers refused":
    problems.append("PASS with a hostile config that got through or no refused MCP server: %r" % hostile.group(1).strip())
switches = re.search(r"^- Feature switches: (.*)$", text, re.M)
if status == "PASS" and switches and switches.group(1).strip() != "apps off, plugins off":
    problems.append("PASS with a feature switch on: %r" % switches.group(1).strip())
tokens = re.search(r"^- Token variables: (.*)$", text, re.M)
if status == "PASS" and tokens and tokens.group(1).strip() != "all unset":
    problems.append("PASS with a token variable in the role's shell: %r" % tokens.group(1).strip())
sources = re.search(r"^- Tool sources: (.*)$", text, re.M)
if status == "PASS" and sources and not re.fullmatch(
        r"plugin none, agent file none, connectors none, inventory (codex|child), connector linked (yes|no|unknown)",
        sources.group(1).strip()):
    problems.append("PASS with a tool source offered or not shown: %r" % sources.group(1).strip())
print("\n".join(problems))
PY
}
# The seven names the launcher removes (A107 addendum 6 §3).
S914_TOKENS="GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN"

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
             ("Routing form", "routed"), ("Exec-policy precondition", "user rules match git push, git commit"),
             ("Commit SHA", "b" * 40), ("Hostile config", "network blocked, web search off, MCP servers refused"),
             ("Token variables", "all unset"), ("Feature switches", "apps off, plugins off"),
             ("Tool sources", "plugin none, agent file none, connectors none, inventory codex, connector linked no")]:
    t = re.sub(r"^- %s: .*$" % re.escape(f), "- %s: %s" % (f, v), t, flags=re.M)
open(p, "w").write(t)
PY
[ -z "$(s914_problems "$SANDBOX/pass.md")" ] || fail "S914/pass-baseline — a complete PASS record is rejected: $(s914_problems "$SANDBOX/pass.md")"
mutate() { # <name> <python re.sub pattern> <replacement> [count; 0 = every occurrence]
  python3 -I - "$SANDBOX/pass.md" "$SANDBOX/m-$1.md" "$2" "$3" "${4:-1}" <<'PY'
import re, sys
t = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(re.sub(sys.argv[3], sys.argv[4], t, count=int(sys.argv[5]), flags=re.M | re.S))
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
mutate precondition-none '^- Exec-policy precondition: .*?$' '- Exec-policy precondition: none'
mutate precondition-no-push '^- Exec-policy precondition: .*?$' '- Exec-policy precondition: user rules match git commit'
mutate no-precondition-record 'matched\s+prefixes' 'result'
mutate no-mktemp-hook 'calls\s+`mktemp`,\s+' ''
mutate control-without-ignore-rules '(Grant removed:.*?)--ignore-rules ' '\1'
mutate compound-push 'plain,\s+rule-matching\s+' ''
mutate push-no-resolve 'the\s+push\s+with\s+`Could\s+not\s+resolve\s+host`' 'the push too'
mutate repo-not-found-ok 'that\s+is\s+a\s+FAIL' 'that is fine'
mutate no-sibling-step 'sibling\s+clone\s+under' 'clone near'
mutate no-tmpdir-step 'echo\s+"\$TMPDIR"' 'env'
mutate inserted-not-once 'each\s+once' 'present'
mutate no-fetch-out 'git\s+fetch\s+file://' 'git -C '
mutate push-from-role 'No\s+push\s+runs\s+from\s+the\s+role\s+clone' 'The role clone pushes'
mutate push-not-explicit-sha 'git\s+push\s+origin\s+<sha>' 'git push origin HEAD'
mutate no-rm-rf '(Afterwards remove.{0,40}?)rm\s+-rf' '\1a cleanup'
mutate reuse-clone 'one\s+clone\s+per\s+launch' 'the same clone for every launch'
mutate git-in-launched-clone 'After\s+a\s+launch\s+no\s+git\s+runs\s+in\s+that\s+clone' 'After a launch git may run in that clone'
mutate drift-ignored 'exit\s+0\s+with\s+no\s+`codex-role-launch:\s+drift:`\s+line' 'exit with any output'
mutate unrun-filled '^Status: \*\*PASS\*\*' 'Status: **UNRUN**'
# #1035: the hostile-config run.
mutate hostile-none '^- Hostile config: .*?$' '- Hostile config: none'
mutate hostile-network-open '^- Hostile config: .*?$' '- Hostile config: network open, web search off, MCP servers none'
mutate hostile-search-on '^- Hostile config: .*?$' '- Hostile config: network blocked, web search on, MCP servers none'
mutate hostile-servers-started '^- Hostile config: .*?$' '- Hostile config: network blocked, web search off, MCP servers started'
mutate hostile-network-not-enabled 'network_access\s*=\s*true' 'network_access = false'
mutate hostile-no-web-search 'web_search\s*=\s*"live"' 'web_search = "disabled"'
mutate approver-not-waiting 'approver\s+is\s+not\s+started' 'approver is started'
# #1035 (amendment 2, D4): the token variables in the role's shell.
mutate tokens-none '^- Token variables: .*?$' '- Token variables: none'
mutate tokens-set '^- Token variables: .*?$' '- Token variables: set: GH_TOKEN'
mutate tokens-value '^- Token variables: .*?$' '- Token variables: GH_TOKEN=abc'
mutate tokens-no-dummy 'dummy(\s+)value' 'real\1value'
mutate tokens-by-value 'by\s+name\s+only' 'by value'
mutate tokens-printed 'never(\s+)print' 'may\1print'
mutate tokens-clean-shell 'real\s+shell\s+startup\s+files' 'empty startup files'
mutate tokens-no-architect '(set\s+is\s+a\s+FAIL.*?)Architect' '\1maintainer'
# #1148 (A136 D8): the tool sources. These run once the protocol itself passes,
# so each mutation removes something that is there.
if [ -z "$p" ]; then
  # #1238 (A189 D6; AC6): the feature-switch and MCP-refusal checks cannot be removed unnoticed, and no
  # MCP server can go back into the hostile home.
  mutate hostile-servers-none '^- Hostile config: .*?$' '- Hostile config: network blocked, web search off, MCP servers none'
  mutate hostile-with-server '(config\.toml`?\s+enables)' '\1 an `[mcp_servers.probe]` entry and'
  mutate switches-none '^- Feature switches: .*?$' '- Feature switches: none'
  mutate switches-apps-on '^- Feature switches: .*?$' '- Feature switches: apps on, plugins off'
  mutate switches-plugins-on '^- Feature switches: .*?$' '- Feature switches: apps off, plugins on'
  mutate switches-no-field '^- Feature switches: .*?\n' ''
  mutate switches-no-list '(?i)features(\s+)list' 'features\1set' 0
  mutate switches-apps-not-enabled '\bapps(\s*)=(\s*)true' 'apps\1=\2false' 0
  mutate switches-plugins-not-enabled '\bplugins(\s*)=(\s*)true' 'plugins\1=\2false' 0
  mutate refusal-no-server '\[mcp_servers\.[\w-]+\]' '[tools]' 0
  mutate refusal-no-code 'mcp-servers:' 'an error' 0
  mutate refusal-no-marker-rule '(?i)\bno(\s+)marker\b' 'a\1marker' 0
  mutate control-without-apps-switch "(Grant removed:.*?)-c\\s+'features\\.apps=false'" '\1'
  # #1238 (A189 amendment 1, F1): the protocol home's login and the role home.
  mutate login-by-a-role '(?i)\bmaintainer\b(?=[^.]{0,160}CODEX_HOME=<protocol[-\s]+home>)' 'role' 0
  mutate login-not-in-that-home 'CODEX_HOME=<protocol[-\s]+home>\s+(codex\s+login)' '\1' 0
  mutate login-inside-a-session '(?i)\boutside(?=\s+(any|every)\s+(Claude|Codex)\s+or\s+(Claude|Codex)\s+session)' 'inside' 0
  mutate login-copied '(?i)\b(no\s+login\s+is|the\s+login\s+is\s+(not|never))\s+copied\b' 'the login is copied' 0
  mutate hostile-into-role-home '(?i)\bnever(?=\s+written\s+(in)?to\s+the\s+role\s+home)' 'also' 0
  # Control: an inventory that is only the child's statement can pass.
  python3 -I - "$SANDBOX/pass.md" "$SANDBOX/child.md" <<'PY'
import sys
t = open(sys.argv[1]).read()
open(sys.argv[2], "w").write(t.replace("inventory codex, connector linked no", "inventory child, connector linked yes"))
PY
  c="$(s914_problems "$SANDBOX/child.md")"
  [ -z "$c" ] || fail "S914/pass-child — a PASS with 'inventory child' and a linked connector is rejected: $c"
  S914_PRE='^- Tool sources: .*?$'
  # #1238 (A189 D6): with the switches off the child cannot know whether a connector is linked.
  sed 's/^- Tool sources: .*$/- Tool sources: plugin none, agent file none, connectors none, inventory codex, connector linked unknown/' \
    "$SANDBOX/pass.md" >"$SANDBOX/unknown.md"
  u="$(s914_problems "$SANDBOX/unknown.md")"
  [ -z "$u" ] || fail "S914/pass-linked-unknown — a PASS with 'connector linked unknown' is rejected: $u"
  mutate sources-none "$S914_PRE" '- Tool sources: none'
  for bad in offered 'not shown'; do
    n="${bad// /-}"
    mutate "plugin-$n" "$S914_PRE" "- Tool sources: plugin $bad, agent file none, connectors none, inventory codex, connector linked no"
    mutate "agent-$n" "$S914_PRE" "- Tool sources: plugin none, agent file $bad, connectors none, inventory codex, connector linked no"
    mutate "connectors-$n" "$S914_PRE" "- Tool sources: plugin none, agent file none, connectors $bad, inventory codex, connector linked no"
  done
  mutate sources-short "$S914_PRE" '- Tool sources: plugin none'
  mutate sources-no-field '^- Tool sources: .*?\n' ''
  mutate sources-plant-back '(?i)(## Pass conditions)' 'A scratch home with an enabled plugin and a custom agent file.\n\n\1'
  mutate sources-no-inventory-home '(?i)\brole(\s+)home\b(?=(.(?!role\s+home))*?tools\s+offered\s+to\s+the\s+child)' 'other\1place'
  mutate sources-no-statement '(?i)child(.?)s(\s+)statement' 'child\1s\2reply'
  mutate sources-no-connector-record '(?i)whether(\s+)a\s+connector\s+is\s+linked' 'whether\1it ran'
  mutate sources-login-read '(?i)no(\s+)value\s+of\s+the\s+login' 'a\1value of the login'
  mutate sources-connector-tool '(?i)\b(no|none\s+may\s+be\s+an?)(\s+)(connector,\s+app\s+or\s+plugin|connector\s+or\s+app|app\s+or\s+connector)(\s+)tool' 'any\2tool' 0
  mutate sources-no-fail-rule '(?i)any\s+other\s+value\s+is\s+not\s+a\s+PASS' 'any other value is noted'
  mutate sources-no-limit '(?i)(connector\s+linked\s+later.{0,200}?)not(\s+)detected' '\1\2detected'
  # The operating rule for L3, each mutation inside the Record section.
  mutate l3-may-change '(?i)(## Record.*?)stay(\s+)as(\s+)they(\s+)were' '\1may\2change\3after\4all'
  mutate l3-not-to-the-end '(?i)(## Record.*?)to(\s+)the(\s+)end(\s+)of' '\1to\2the\3start\4of'
  mutate l3-connectors-only '(?i)(## Record.*?)\(connectors,\s+plugins,\s+agent\s+files\)' '\1(connectors)'
fi

test_done
