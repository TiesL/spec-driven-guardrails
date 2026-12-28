#!/usr/bin/env bash
# S1349 — docs/threat-model.md lists T1-T7 with check, place and gap, the D219
# limits, the Gitleaks dependency risk, this check's limits, the rule for
# blocking and the accepted existing home paths (#748 AC1, AC9, AC11; A144).
# Also what its SkillSpector section says about file types, limits and the job's
# token (#1171; A152 addendum 3 point 3).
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

# #1171 (A152 addendum 3 point 3): the section on the SkillSpector trial only.
trial, inside = [], False
for l in lines:
    if re.match(r"^##\s", l):
        inside = "skillspector" in l.lower()
    if inside:
        trial.append(l)
trial_blocks, chunk = [], []
for l in trial + [""]:
    if not l.strip() or re.match(r"^\s*([-*+] |\d+\. |#|\|)", l):
        if chunk:
            trial_blocks.append(flat(" ".join(chunk)).strip())
        chunk = []
    if l.strip():
        chunk.append(l)
section = " ".join(trial_blocks)
sentences = [x for b in trial_blocks for x in re.split(r"(?<=\.)\s+", b)]
if not trial:
    print("#1171: no section on the SkillSpector trial")

# The file types, with the result the first run on GitHub showed for each.
results = [b for b in trial_blocks if "reported=yes" in b]
for name, pattern in (("md", r"(?<![\w.])\.md\b"), ("sh", r"(?<![\w.])\.sh\b"),
                      ("tsv", r"(?<![\w.])\.tsv\b"),
                      ("no-extension", r"\bno[- ]extension\b|\bwithout an extension\b"),
                      ("py", r"(?<![\w.])\.py\b"), ("json", r"(?<![\w.])\.json\b")):
    if not any(re.search(pattern, b) for b in results):
        print("#1171: the file type %s is not named with reported=yes" % name)
for b in results:
    named = set(re.findall(r"(?<![\w.])\.([a-z][a-z0-9]{0,7})(?![\w/])", b))
    for other in sorted(named - {"md", "sh", "tsv", "py", "json"}):
        print("#1171: names .%s beside reported=yes, and the first run showed no such type" % other)

# The limits of the block and of the hook.
for pattern, what in (
        (r"\blocal sockets?\b", "services reached through a local socket are outside the block"),
        (r"\bfiles?\b[^.]*\blater step\b|\blater step\b[^.]*\bfiles?\b",
         "files that a later step uses are outside the block"),
        (r"\bcompiled code\b", "unseen: compiled code"),
        (r"\.pth\b|\bstart-?up code\b|\bcode\b[^.]*\bat start-?up\b",
         "unseen: start-up code of a package"),
        (r"\bnew python (process|interpreter)\b", "unseen: a new Python process"),
        (r"\bchild\b[^.]*\b(error output|stderr)\b|\b(error output|stderr)\b[^.]*\bchild\b",
         "unseen: a child process with its own error output"),
        (r"\bno attempt was seen\b|\bnot that there was none\b",
         "a done run says only that no attempt was seen")):
    if not re.search(pattern, section):
        print("#1171: the limit is not named: " + what)
claim = re.search(r"\bscan has no network\b(?! interface)|\bkernel blocks it\b", section)
if claim and not (re.search(r"\blocal sockets?\b", section) and re.search(r"\blater step\b", section)):
    print("#1171: says '%s' without the limits of the block" % claim.group(0))
for x in sentences:
    if re.search(r"\b(attempt|program)", x) and re.search(r"\bends the run\b", x) \
            and not re.search(r"\bsees\b|\bseen\b", x):
        print("#1171: says that any attempt or program start ends the run, not only a seen one: " + x)

# The job has a read-only token; only the scan step gets none.
no_token = re.search(
    r"\bjob\b(?:(?!\bstep\b)[^.;])*?\b(?:gets?|has|holds?|receives?) no (?:token|credential)\b"
    r"|\bno step (?:gets|has|holds|receives|is given) (?:a|an|any) (?:token|credential)\b"
    r"|\b(?:every|each) step\b[^.;]*\b(?:no|without a) (?:token|credential)\b", section)
if no_token:
    print("#1171: says that the job or every step has no token: " + no_token.group(0))

# AC1: nothing planned is shown as in place
for b in blocks:
    if re.search(r"#887", b) and "planned" not in b:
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
