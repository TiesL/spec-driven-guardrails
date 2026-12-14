#!/usr/bin/env bash
# S1117 — The adopter notice and A69 state that a launched Claude role process loads only the project's settings, the trade-off, the user CLAUDE.md and rules side effect and the version requirement (#1069; AC7, AC5 ARCHITECTURE half)
# Covers: F91
#
# Seam: the text of CHANGELOG.md and ARCHITECTURE.md, read by an inline checker.
# CHANGELOG.md (OR42, A20 rule, A69 addendum 5 "Docs and notice"): exactly one bullet,
# in any section (so the check survives the move from `## Unreleased` into a release
# section), starts with `#1069`; whitespace-flattened and without backticks it names
# `--setting-sources project`, user settings, the trade-off (user deny rules and hooks),
# the side effect (the user's CLAUDE.md and rules, the brief) and the version requirement.
# ARCHITECTURE.md: the section headed `A69 addendum 5` names the same facts and keeps
# "not a security boundary" (green already on QA's head: Planning wrote it; this is a
# preservation check). Controls: a sample #1069 bullet passes; each fact removed from it,
# the entry removed and a second entry are each reported.
# Red on QA's head: CHANGELOG.md has no #1069 entry.
# Amendment #1069 (AC5, AC7; A69 addendum 6, Review round 1 finding inherited-user-env): the
# bullet also names the user/local `env` loss (`env`, `settings.local.json`, `shell profile`:
# such a value no longer reaches a role child and belongs in the shell profile), with a
# removal control; and the section headed `A69 addendum 6` names the same fact (a preservation
# check: Planning wrote it at 6aac307). Red on QA's head: the bullet lacks the clause.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# s1117 <mode> <file>: mode changelog or a69; prints one line per problem.
s1117() {
  python3 -I - "$1" "$2" <<'PY'
import re, sys
mode, path = sys.argv[1], sys.argv[2]
try:
    text = open(path, encoding="utf-8").read()
except OSError as e:
    print("unreadable: %s" % e.strerror); sys.exit(0)
FACTS = [
    ("flag", ["--setting-sources project"]),
    ("user-settings", ["user", "settings"]),
    ("trade-off", ["deny", "hook"]),
    ("side-effect", ["CLAUDE.md", "rules", "brief"]),
    ("version", ["version", "accept OR support OR 2.1."]),
]
# #1069 inherited-user-env (A69 addendum 6): the user/local env loss and where such a value belongs
ENV_FACTS = [("user-env", ["env", "settings.local.json", "shell profile"])]
def has(term, s):
    return any(t.lower() in s.lower() for t in term.split(" OR "))
def flat(s):
    return re.sub(r"\s+", " ", s.replace("`", "")).strip()
if mode == "changelog":
    bullets, cur = [], None
    for line in text.split("\n"):
        if line.startswith("- "):
            cur = [line[2:]]; bullets.append(cur)
        elif line.startswith("#") or (line and not line.startswith(" ")):
            cur = None
        elif cur is not None and line.strip():
            cur.append(line)
    entries = [flat(" ".join(b)) for b in bullets if flat(" ".join(b)).startswith("#1069")]
    if len(entries) != 1:
        print("entry: %d bullets start with #1069, expected 1" % len(entries)); sys.exit(0)
    body = entries[0]
    FACTS = FACTS + ENV_FACTS
elif mode == "a69env":
    m = re.search(r"^#{3,4} A69 addendum 6\b.*?(?=^#{2,4} )", text, re.M | re.S)
    if not m:
        print("section: no A69 addendum 6 heading"); sys.exit(0)
    body = flat(m.group(0))
    FACTS = ENV_FACTS
else:
    m = re.search(r"^#{3,4} A69 addendum 5\b.*?(?=^#{2,4} )", text, re.M | re.S)
    if not m:
        print("section: no A69 addendum 5 heading"); sys.exit(0)
    body = flat(m.group(0))
    if "not a security boundary" not in body.lower():
        print("a69: lacks 'not a security boundary'")
for label, terms in FACTS:
    missing = [t for t in terms if not has(t, body)]
    if missing:
        print("%s: %s lacks %s" % (label, mode, ", ".join(missing)))
PY
}

p="$(s1117 changelog "$TEST_REPO_ROOT/CHANGELOG.md")"
[ -z "$p" ] || fail "S1117/changelog — $(printf '%s' "$p" | tr '\n' ';')"
p="$(s1117 a69 "$TEST_REPO_ROOT/ARCHITECTURE.md")"
[ -z "$p" ] || fail "S1117/a69 — $(printf '%s' "$p" | tr '\n' ';')"
p="$(s1117 a69env "$TEST_REPO_ROOT/ARCHITECTURE.md")"
[ -z "$p" ] || fail "S1117/a69-addendum-6 — $(printf '%s' "$p" | tr '\n' ';')"

# --- controls on a scratch changelog ----------------------------------------------------------------
SAMPLE='- #1069: Claude role processes that `role-process.sh` launches now start with
  `--setting-sources project`, so user-level settings no longer reach them. User deny
  rules and user hooks no longer protect a role process, and the user'"'"'s `CLAUDE.md` and
  `~/.claude/rules` no longer reach it, so the brief must carry what a role has to
  follow. An `env` value set only in the user'"'"'s settings or `.claude/settings.local.json`
  no longer reaches a role child either; it belongs in the shell profile. Needs a Claude Code version that accepts `--setting-sources` (2.1.334 or later);
  an older one fails the run.'
good="$SANDBOX/CHANGELOG.md"
printf '# Changelog\n\n## Unreleased\n\n%s\n- #9999: Another entry.\n\n## v0.13.0 — x (2026-12-11)\n\n- #531: Old.\n' "$SAMPLE" >"$good"
p="$(s1117 changelog "$good")"
[ -z "$p" ] || fail "S1117/control-sample-passes — the sample entry is reported: $(printf '%s' "$p" | tr '\n' ';')"
plant() { # <label> <expected problem prefix> <python statement on t>
  python3 -I - "$good" "$SANDBOX/bad.md" "$3" <<'PY'
import sys
t = open(sys.argv[1]).read()
exec(sys.argv[3])
open(sys.argv[2], "w").write(t)
PY
  cmp -s "$good" "$SANDBOX/bad.md" && { fail "S1117/control-$1-made — the plant changed nothing"; return 0; }
  grep -q "^$2" <<<"$(s1117 changelog "$SANDBOX/bad.md")" || fail "S1117/control-$1 — the plant is not reported as '$2': $(s1117 changelog "$SANDBOX/bad.md" | tr '\n' ';')"
}
plant no-flag flag 't = t.replace("`--setting-sources project`", "a new flag")'
plant no-user user-settings 't = t.replace("user-level settings", "some settings").replace("User deny", "Deny").replace("user hooks", "hooks").replace("the user'"'"'s", "the")'
plant no-deny trade-off 't = t.replace("User deny\n  rules and ", "")'
plant no-hooks trade-off 't = t.replace("and user hooks ", "")'
plant no-claude-md side-effect 't = t.replace("`CLAUDE.md` and\n  ", "")'
plant no-brief side-effect 't = t.replace("so the brief must carry what a role has to\n  follow", "so be careful")'
plant no-version version 't = t.replace("Needs a Claude Code version that accepts `--setting-sources` (2.1.334 or later);\n  an older one fails the run.", "")'
plant no-user-env user-env 't = t.replace("An `env` value set only in the user'"'"'s settings or `.claude/settings.local.json`\n  no longer reaches a role child either; it belongs in the shell profile. ", "")'
plant entry-removed entry 't = t.replace("- #1069:", "- #1070:")'
plant second-entry entry 't = t.replace("- #9999: Another entry.", "- #1069: A second note.")'
plant entry-in-prose entry 't = t.replace("- #1069:", "Note #1069:")'

test_done
