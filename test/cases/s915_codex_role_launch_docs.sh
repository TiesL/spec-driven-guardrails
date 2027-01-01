#!/usr/bin/env bash
# S915 — The launch recipe, its grant, the refused options and the fetch-out are documented once for SDG and adopters; the routing wrapper does not gain the grant (#860; AC1, AC2; F81 boundaries; D860-3)
# Covers: F81, F75
#
# Seam: tracked text. The launch recipe is documented in one fixed place,
# docs/codex-role-launch.md, and not repeated in another doc;
# route-child.sh (F75) contains no writable-root grant. D860-2: the doc also
# states --ignore-rules, both sandbox_workspace_write.exclude_* keys, the
# TMPDIR redirect and why, and that adopters copy them; route-child.sh gains
# none of them. Changed (#1035; A107 addendum 6 §3): the doc also states the
# network and web search settings, the --search refusal, the seven removed token
# variables and the two login variables that stay. Changed (#1238; A189 D1,
# D2): the two feature switches replace mcp_servers={} in the inserted set, and
# the doc states that an MCP server, or a profile or connectors setting, starts
# no child. A107 addendum
# 6, amendment 2: the .env and config.toml refusals, the selection arguments the
# launcher refuses itself, and what stays open. Changed (#1148; A136 L3): the doc
# states how far the live check of the other tool sources goes.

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
    # #1035 (A107 addendum 6 §3).
    ("network setting", r"sandbox_workspace_write\.network_access=false"),
    ("web search setting", r'web_search="disabled"'),
    # #1238 (A189 D1): the two feature switches take the place of mcp_servers={}.
    ("apps switch", r"features\.apps=false"),
    ("plugins switch", r"features\.plugins=false"),
    ("adopters copy the network settings and the switches",
     r"adopter.{0,1100}(features\.apps=false.{0,100}features\.plugins=false|feature switches|four settings)"),
]
need += [
    # #1035 (A107 addendum 6, amendment 2): D1-D3 and the adopter's checks.
    ("the clone's Codex config file", r"\.codex/config\.toml"),
    ("adopters check the Codex files", r"adopter.{0,1500}\.env\b"),
]
for name, rx in need:
    if not re.search(rx, flat, re.I):
        print("missing: " + name)
# Review round 1 and D860-3. Sentence-level checks: a dot followed by a
# non-space (paths, file names) is not a sentence end.
sent = [s for s in re.split(r"\.(?=\s|$)", flat)]
def in_one_sentence(*rxs, text=None):
    for s in (text if text is not None else sent):
        if all(re.search(r, s, re.I) for r in rxs):
            return True
    return False
# #1238 (A189 D1, D2): the inserted set no longer holds mcp_servers, and the two refusals are stated.
blocks = [b for b in re.findall(r"^```[a-z]*\n(.*?)^```", t, re.M | re.S) if re.search(r"--add-dir\s+<", b)]
if not blocks:
    print("missing: the fenced inserted set (with --add-dir <...>)")
elif any("mcp_servers" in b for b in blocks):
    print("the inserted set still holds an mcp_servers setting, which removes nothing")
starts_none = r"\b(refuses|refused|starts no (child|role))\b"
if not in_one_sentence(r"\bMCP servers?\b", starts_none):
    print("missing: a Codex home or clone with an MCP server starts no child")
if not in_one_sentence(r"\bprofiles?\b", r"\bconnectors\b", starts_none):
    print("missing: a profile or connectors setting that could undo the switches starts no child")
if not in_one_sentence(r"\bconfig\b|\bhooks?\b", r"unsandboxed|outside the sandbox|without the sandbox", r"\blater\b|\bafter\b|deferred"):
    print("missing: deferred-execution residual of the .git grant (config or hooks run later by unsandboxed git)")
if not in_one_sentence(r"\buntrusted\b", r"\bclone\b", r"\bgit\b"):
    print("missing: the role clone is untrusted for git after the run")
m = re.search(r"^(#+)\s*After the run: fetch-out\s*$", t, re.M)
if not m:
    print("missing: section After the run: fetch-out")
else:
    rest = t[m.end():]
    n = re.search(r"^#{1,%d}\s" % len(m.group(1)), rest, re.M)
    sec = re.sub(r"\s+", " ", (rest[:n.start()] if n else rest).replace("`", "").replace("**", ""))
    ssent = re.split(r"\.(?=\s|$)", sec)
    for name, rx in [
        ("fetch command", r"git fetch file://<[^>\s]+> refs/heads/<[^>\s]+>:refs/remotes/codex-role/<[^>\s]+>"),
        ("explicit-SHA push", r"git push origin <[^>\s]*sha[^>\s]*>:refs/heads/<[^>\s]+>"),
        ("one clone per launch", r"one clone per launch|fresh clone (for )?(every|each) (Codex )?launch"),
        ("rm -rf removal", r"rm -rf"),
    ]:
        if not re.search(rx, sec, re.I):
            print("missing in fetch-out: " + name)
    if not (in_one_sentence(r"\b97\b", r"drift", text=ssent)
            and in_one_sentence(r"remov|rm -rf", r"without fetch|no fetch|not fetch", text=ssent)
            and re.search(r"security event", sec, re.I)):
        print("missing in fetch-out: drift rule (exit 97: remove without fetching, report a security event)")
# #1035 (A107 addendum 6, amendment 2). D1: .env. D2: config.toml. D3: the
# launcher's own refusal of selection arguments. Then what stays open.
refusal = r"\b(refuses?|refused|starts no (child|role))\b"
if not in_one_sentence(r"\.env\b", refusal, r"\b(assigns?|sets?)\b"):
    print("missing: D1, a .env that sets one of the removed variables starts no child")
if not in_one_sentence(r"shell_environment_policy\.set", refusal):
    print("missing: D2, a config.toml whose shell_environment_policy.set holds one starts no child")
if not in_one_sentence(r"(cannot|can't) be (read|parsed)|unreadable|unparsable", refusal):
    print("missing: D1/D2, a file that cannot be read or parsed starts no child")
if not in_one_sentence(r"model_provider", r"openai_base_url", r"\bexit(s)? (with )?2\b",
                       r"whatever|regardless|every (project|adoption answer)|any (project|adoption answer)"):
    print("missing: D3, the launcher refuses the selection keys with exit 2 whatever the project answers")
if in_one_sentence(r"selection keys|model_provider", r"\bexit(s)? (with )?4\b") \
        or re.search(r"pass(es)?( through)? to route-child\.sh", flat, re.I):
    print("the doc still says the selection keys pass to route-child.sh or end in exit 4")
if not in_one_sentence(r"shell startup file", r"managed", r"\b(not|cannot)\b[^,;]{0,40}\b(stop|prevent|read)"):
    print("missing: what stays open, a shell startup file or an unread managed layer can add a variable")
if not re.search(r"\b(run host|that host|that machine|this host|this machine)\b[^.]{0,40}\bonly\b"
                 r"|\bonly\b[^.]{0,60}\b(run host|that host|that machine|this host|this machine)\b", flat, re.I):
    print("missing: what stays open, the live check shows it for the run host only")
# #1148 (A136 L3): the other tool sources. What the launcher does not refuse,
# and what one live check cannot show.
if not in_one_sentence(r"\bplugins?\b", r"\bagent files?\b",
                       r"\brefuses neither\b|\b(does not|doesn't) (itself )?refuse\b|\bnot refused\b"):
    print("missing: L3, the launcher refuses neither plugins nor agent files")
if not in_one_sentence(r"\bone installed (Codex )?version\b", r"\bone account\b"):
    print("missing: L3, the live check shows one installed version and one account")
if not in_one_sentence(r"\bconnector\b", r"\blater\b", r"\bnot (be )?detected\b"):
    print("missing: L3, a connector linked later is not detected")
for o in ["--yolo", "--not-so-yolo", "--approve-for-me", "--dangerously-bypass-hook-trust",
          "--enable", "--disable", "--search", "--profile", "-p", "--oss", "--local-provider",
          "--ignore-user-config", "resume", "fork", "review", "help"]:
    if not re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(o), flat):
        print("missing refused option: " + o)
# #1035: which variables the child loses, and which stay.
removed = ["GH_TOKEN", "GITHUB_TOKEN", "GH_ENTERPRISE_TOKEN", "GITHUB_ENTERPRISE_TOKEN", "ANTHROPIC_API_KEY",
           "ANTHROPIC_AUTH_TOKEN", "CLAUDE_CODE_OAUTH_TOKEN"]
for v in removed + ["OPENAI_API_KEY", "CODEX_API_KEY"]:
    if not re.search(r"(?<![A-Z_])%s(?![A-Z_])" % v, flat):
        print("missing variable: " + v)
if not in_one_sentence(r"\b(removed|removes|unset|unsets)\b", r"(?<![A-Z_])GH_TOKEN(?![A-Z_])",
                       r"CLAUDE_CODE_OAUTH_TOKEN"):
    print("missing: the sentence that says the token variables are removed from the child")
if not in_one_sentence(r"\b(stay|stays|kept|keeps|remain|remains)\b", r"OPENAI_API_KEY", r"CODEX_API_KEY"):
    print("missing: the sentence that says OPENAI_API_KEY and CODEX_API_KEY stay")
for k in ["model", "model_reasoning_effort", "model_reasoning_summary", "model_verbosity", "project_doc_max_bytes"]:
    if not re.search(r"(?<![\w.-])%s(?![\w-])" % re.escape(k), flat):
        print("missing -c allowlist key: " + k)
if not re.search(r"allowlist|allow-list|allowed keys|only (these|the following)", flat, re.I):
    print("missing: -c/--config is an allowlist")
PY
}

# The recipe lives in one fixed file. Other docs may name the launcher and link
# to it (A69 addendum 3: docs/model-routing.md does), but must not repeat the
# recipe: s915_repeat_parts lists the recipe's distinctive parts a file carries.
# A bare name or a "never passes --add-dir" mention is not a repeat.
RECIPE=docs/codex-role-launch.md
s915_repeat_parts() {
  python3 -I - "$1" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
for name, rx in [
    ("fetch-out heading", r"^#+\s*After the run: fetch-out\s*$"),
    ("fetch command", r"git fetch file://<[^>\s]+> refs/heads/<[^>\s]+>:refs/remotes/codex-role/<[^>\s]+>"),
    ("grant command", r"--add-dir\s+<"),
    ("--ignore-rules", r"--ignore-rules"),
    ("exclude_slash_tmp", r"exclude_slash_tmp"),
    ("exclude_tmpdir_env_var", r"exclude_tmpdir_env_var"),
    ("codex-role-tmp", r"codex-role-tmp"),
    ("network_access=false", r"network_access=false"),
    ('web_search="disabled"', r'web_search="disabled"'),
    ("mcp_servers={}", r"mcp_servers=\{\}"),
    ("features.apps=false", r"features\.apps=false"),
    ("features.plugins=false", r"features\.plugins=false"),
]:
    if re.search(rx, t, re.M):
        print(name)
PY
}

docs=""
git -C "$R" ls-files --error-unmatch -- "$RECIPE" >/dev/null 2>&1 && docs="$R/$RECIPE"
if [ -z "$docs" ]; then
  fail "S915 — $RECIPE is not a tracked file"
else
  # No other tracked docs/*.md carries the recipe's distinctive parts.
  while IFS= read -r f; do
    [ "$f" = "$RECIPE" ] && continue
    r="$(s915_repeat_parts "$R/$f" | paste -sd, -)"
    [ -z "$r" ] || fail "S915 — $f repeats the recipe ($r); document it once in $RECIPE"
  done < <(git -C "$R" ls-files -- 'docs/*.md')
  # Negative controls: the repeat detector sees each part when another doc
  # carries it, and nothing in a bare name or an --add-dir mention.
  printf 'See codex-role-launch.sh, never passes --add-dir.\n' >"$SANDBOX/r0.md"
  [ -z "$(s915_repeat_parts "$SANDBOX/r0.md")" ] || fail "S915/repeat-clean — a bare name or an --add-dir mention is flagged"
  i=0
  for part in '## After the run: fetch-out' \
    'git fetch file://<role-clone> refs/heads/<wip-branch>:refs/remotes/codex-role/<wip-branch>' \
    'codex-role-launch.sh -- codex exec --add-dir <canonical clone .git>' '--ignore-rules' \
    'sandbox_workspace_write.exclude_slash_tmp=true' 'sandbox_workspace_write.exclude_tmpdir_env_var=true' \
    '.git/codex-role-tmp' 'sandbox_workspace_write.network_access=false' 'web_search="disabled"' \
    'mcp_servers={}' 'features.apps=false' 'features.plugins=false'; do
    i=$((i + 1))
    { cat "$R/docs/model-routing.md"; printf '\n%s\n' "$part"; } >"$SANDBOX/r$i.md"
    [ -n "$(s915_repeat_parts "$SANDBOX/r$i.md")" ] || fail "S915/repeat-$i — a doc repeating [$part] is still accepted"
  done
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
  # Negative controls (D860-3): each mutant must be rejected. They run once
  # the doc itself passes, so a mutation always removes a present statement.
  [ -n "$p" ] || python3 -I - "$docs" "$SANDBOX" <<'PY'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
d = sys.argv[2]
def section_removed(s):
    m = re.search(r"^(#+)\s*After the run: fetch-out\s*$", s, re.M)
    if not m:
        return s
    rest = s[m.end():]
    n = re.search(r"^#{1,%d}\s" % len(m.group(1)), rest, re.M)
    return s[:m.start()] + (rest[n.start():] if n else "")
muts = {
    "untrusted": re.sub(r"(?i)\buntrusted\b", "used", t),
    "section": section_removed(t),
    "drift-rule": re.sub(r"(?i)security event", "note", re.sub(r"\b97\b", "a status", t)),
    "yolo": t.replace("--yolo", "--y"),
    "allowlist": re.sub(r"(?i)allowlist|allow-list", "list", t).replace("model_verbosity", "verbosity"),
    "dotenv": t.replace(".env", ".envfile"),
    "policy-set": t.replace("shell_environment_policy", "shell_policy"),
    "local-provider": t.replace("--local-provider", "--lp"),
    "startup": re.sub(r"(?i)startup(\s+)file", r"profile\1file", t),
    "pass-through": t + "\nF75's selection keys (model_provider) pass to route-child.sh, which refuses them with exit 4.\n",
    "agent-files": re.sub(r"(?i)\bagent(\s+)file", r"profile\1file", t),
    "one-account": re.sub(r"(?i)\bone(\s+)account", r"any\1account", t),
    "later-connector": re.sub(r"(?i)\bnot(\s+)(be\s+)?detected", r"\1detected", t),
    "apps-switch": t.replace("features.apps=false", "features.apps=true"),
    "mcp-setting-back": t.replace("--add-dir <", "-c 'mcp_servers={}' \\\n  --add-dir <"),
    "mcp-refusal": re.sub(r"\bMCP(\s+)server", r"other\1server", t),
    "connectors-refusal": re.sub(r"\bconnectors\b", "links", t),
}
for k, v in muts.items():
    open("%s/m-%s.md" % (d, k), "w", encoding="utf-8").write(v)
PY
  for m in untrusted section drift-rule yolo allowlist dotenv policy-set local-provider startup pass-through \
    agent-files one-account later-connector apps-switch mcp-setting-back mcp-refusal connectors-refusal; do
    [ -z "$p" ] || break
    cmp -s "$docs" "$SANDBOX/m-$m.md" && { fail "S915/mutant-$m — fixture: the mutation changed nothing"; continue; }
    [ -n "$(s915_doc_problems "$SANDBOX/m-$m.md")" ] || fail "S915/mutant-$m — the mutated doc is still accepted"
  done
fi

# F75 keeps routing only: no writable-root grant in the routing wrapper.
grep -n -- '--add-dir\|writable_roots' "$R/route-child.sh" >/dev/null \
  && fail "S915 — route-child.sh carries a writable-root grant (F75 must not gain it)"
# Nor the D860-2 inserted parts: they belong to the launch, not to routing.
grep -n -- '--ignore-rules\|exclude_slash_tmp\|exclude_tmpdir_env_var\|codex-role-tmp' "$R/route-child.sh" >/dev/null \
  && fail "S915 — route-child.sh carries a D860-2 launch setting (F75 must not gain it)"

test_done
