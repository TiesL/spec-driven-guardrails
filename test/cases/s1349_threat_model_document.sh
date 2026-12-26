#!/usr/bin/env bash
# S1349 — docs/threat-model.md lists T1-T7 with check, place and gap, the D219
# limits, the Gitleaks dependency risk, this check's limits, the rule for
# blocking and the accepted existing home paths (#748 AC1, AC9, AC11; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

doc="$TEST_REPO_ROOT/docs/threat-model.md"
if [ ! -f "$doc" ]; then
  fail "S1349 — docs/threat-model.md does not exist"
  test_done
fi

python3 - "$doc" > "$SANDBOX/problems" <<'PARSE'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
lines = text.split("\n")

def flat(s):
    return re.sub(r"\s+", " ", s.replace("**", "").replace("`", "")).lower()

# Blocks: a paragraph, a list item, a heading or a table row.
blocks, current = [], []
def close():
    if current:
        blocks.append(flat(" ".join(current)).strip())
        del current[:]
for l in lines:
    if not l.strip():
        close()
    elif re.match(r"^\s*([-*+] |\d+\. |#|\|)", l) or re.match(r"^\s*\**(who is hurt|check|where it runs|not covered)\b", l, re.I):
        close()
        current.append(l)
    else:
        current.append(l)
close()

# One section per threat: a heading that starts with T<n>.
sections, name, level = {}, None, 0
for l in lines:
    h = re.match(r"^(#+)\s+(.*)$", l)
    if h:
        t = re.match(r"T([1-7])\b", h.group(2))
        if t:
            name, level = t.group(1), len(h.group(1))
            if name in sections:
                print("T%s has two headings" % name)
            sections[name] = []
            continue
        if name and len(h.group(1)) <= level:
            name = None
    if name:
        sections[name].append(l)

labels = ["who is hurt", "check", "where it runs", "not covered"]
def parts(body):
    found, label = {}, None
    for l in body:
        m = re.match(r"^\s*(?:[-*+] )?\**(who is hurt|check|where it runs|not covered)\b\**\s*:\**(.*)$", l, re.I)
        if m:
            label = m.group(1).lower()
            found[label] = m.group(2)
        elif label:
            found[label] += " " + l
    return {k: flat(v).strip() for k, v in found.items()}

entries = {}
for n in "1234567":
    if n not in sections:
        print("no heading for threat T" + n)
        continue
    entries[n] = parts(sections[n])
    for label in labels:
        if not entries[n].get(label):
            print("T%s has no '%s:' line with content" % (n, label))
    where = entries[n].get("where it runs", "")
    if where and not re.search(r"pre-push|github|\bci\b|review|release|nowhere|none", where):
        print("T%s 'where it runs' names none of pre-push, GitHub on push, CI, per Review, per release or nowhere" % n)

# What each threat is about, so the seven are the ones of the issue.
about = {"1": r"(password|secret|key|token)", "2": r"(home path|e-mail)", "3": r"(agent|skill|comment)",
         "4": r"(hook|skill|setting|script)", "5": r"(command|script)", "6": r"workflow", "7": r"(key|file)"}
for n, pattern in about.items():
    if n in sections and not re.search(pattern, flat(" ".join(sections[n]))):
        print("T%s does not name its subject (%s)" % (n, pattern))

everything = flat(text)
def need(pattern, what):
    if not re.search(pattern, everything):
        print("missing: " + what)

# AC1: the D219 limits
need(r"secret scanning", "secret scanning")
need(r"push protection", "push protection")
need(r"this repository", "that they hold for this repository only")
need(r"adopter", "that adopters do not have them")
need(r"(anonymous|noreply)", "the anonymous address")
need(r"new commits", "that the address default is for new commits only")
need(r"not confirmed", "that the account's e-mail block is not confirmed")
need(r"most recent commit", "that the e-mail block looks only at the most recent commit")
need(r"\btags?\b", "that tags are not covered or documented")
# AC1: the dependency risk
need(r"security patches only", "Gitleaks gets security patches only")
need(r"betterleaks", "the successor Betterleaks")
# A144 Decision 6 item 3: this check's limits
for word in ("added lines", "after the push", "comments", "history", "binary", "windows"):
    need(word, "this check's limit: " + word)
# AC9
need(r"at least 20 merged pull requests", "AC9: at least 20 merged pull requests")
need(r"at most (1|one) false alarm", "AC9: at most 1 false alarm")
need(r"planted samples", "AC9: the planted samples still caught")
need(r"own work item", "AC9: recorded and built as its own work item")
need(r"maintainer[^.]{0,40}(decide|decision)", "AC9: the maintainer decides")

# AC11: one section names both accepted locations, with the reason
files = ("architecture.md", "docs/completion-live-evidence.json")
chunks = [flat(c) for c in re.split(r"(?m)^#+\s", text)]
both = [c for c in chunks if all(f in c for f in files)]
if not both:
    print("AC11: no section names both ARCHITECTURE.md and docs/completion-live-evidence.json")
else:
    accepted = " ".join(both)
    for f in files:
        accepted = accepted.replace(f, " ")
    for pattern, what in ((r"\bknown\b", "that they are known"), (r"\baccepted\b", "that they are accepted"),
                          (r"\b12512\b", "the ARCHITECTURE.md line"), (r"\b29\b", "the line the JSON paths start at"),
                          (r"\bevidence\b", "the reason: recorded evidence is not edited"),
                          (r"\bhistory\b", "the reason: the public history keeps the name anyway")):
        if not re.search(pattern, accepted):
            print("AC11: the section on the two locations does not say " + what)
# AC11: no home path text, plain or dash-encoded. The roots are joined here so
# that this file holds no path.
roots = "(?:%s|%s)" % ("Us" "ers", "ho" "me")
for n, l in enumerate(lines, 1):
    if re.search(r"/%s/\w|(?<![\w.-])-%s-\w" % (roots, roots), l):
        print("AC11: line %d holds home path text" % n)

# AC1: nothing planned is shown as in place
for b in blocks:
<<<<<<< HEAD
    if re.search(r"skillspector|#1169|#1171|#887", b) and "planned" not in b:
=======
    if re.search(r"zizmor|skillspector|#1170|#1171|#887", b) and "planned" not in b:
>>>>>>> origin/main
        print("names a planned item without saying 'planned': " + b[:80])
for n, e in entries.items():
    if re.search(r"betterleaks|semgrep|codeql|actionlint", e.get("check", "") + e.get("where it runs", "")):
        print("T%s names a tool that is not in place as its check" % n)
PARSE
[ $? -eq 0 ] || fail "S1349 — the document could not be read"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "S1349 — $problem"
done < "$SANDBOX/problems"

test_done
