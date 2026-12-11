#!/usr/bin/env python3
"""Text seam for #1019 (A92 D5', maintainer decision 32): one rule for an unexported
SPEC_DRIVEN_GUARDRAILS_DIR in the Codex text.

Usage:
  codex-dir-rule-1019.py check ROOT       S1074: one "file: problem" line per problem
  codex-dir-rule-1019.py changelog ROOT   S1075: one "problem" line per problem
  codex-dir-rule-1019.py put ROOT         apply the accepted wording to the two hand-edited
                                          sources and the CHANGELOG entry under ROOT (a scratch
                                          copy); ./generate-workflow-adapters.sh does the rest
  codex-dir-rule-1019.py controls ROOT    mutate a GREEN tree in memory; one "FAIL: ..." line
                                          for each mutation that is not reported by name
Exit 0, except 2 for a usage error or an unreadable file.

The rule (decision 32, Q5 (a)): the variable is exported before the session starts, the
session does not set it, and a session that finds no path stops that step and reports it.
Each region is the paragraph that holds an anchor sentence the fix leaves alone, read with
whitespace collapsed and backticks dropped. Facts are regexes on the facts of the accepted
wording (the phrases the Shared rule in skills/role-contracts/SKILL.md already uses), not
one byte-exact sentence, so a rewrap passes and a lost fact does not. A region that is
missing or found twice is reported, never "nothing to check".
"""
import os
import re
import sys

ROOT_HINT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z\"(*\[])")

CODEX_FILES = ["adapters/codex/INSTRUCTIONS.md", "adapters/codex/AGENTS.md", "AGENTS.md"]
CODEX_ANCHOR = "example in shared skill content maps to"
README = "README.md"
README_ANCHOR = "claude-only skill path examples map to"
SHARED = "skills/role-contracts/SKILL.md"
SHARED_ANCHOR = "run guardrails scripts by their literal path"
CHANGELOG = "CHANGELOG.md"
ALL_FILES = CODEX_FILES + [README, SHARED]

# (name, [patterns]) every pattern must match the region; `kill` removes the first one.
V = r"spec_driven_guardrails_dir"
STOP_FACTS = [
    ("lookup-named", [r"\bdispatch prompt\b", r"\bprintenv " + V + r"\b"]),
    ("stop-that-step", [r"\bstops? that step\b"]),
    ("report-empty-naming-script", [r"\breports? that the variable is empty, naming the script\b"]),
    ("no-other-way", [r"\bnot look for the checkout another way\b"]),
]
CODEX_FACTS = [
    ("exported-before-session", [r"\bexport(ed)?\b[^.;]{0,60}\bbefore\b[^.;]{0,30}\bsession\b"]),
    ("physical-path", [r"\bphysical path of the local \.guardrails/source checkout\b"]),
    ("session-does-not-set-it", [r"\bsession does not set it\b"]),
] + STOP_FACTS

SETTER = r"\b(set|sets|setting|resolve|resolves|map|maps)\b[^.]{0,100}(" + V + r"|\.guardrails/source\b(?!/))"
EXEMPT = r"\bexport(ed)?\b|\b(does|do|must|will) not (set|resolve|map)\b|\bnever (set|resolve|map)\b"
OTHER_LOOKUP = [
    ("readlink", r"\b(readlink|realpath)\b"),
    ("find", r"\bfind\b[^.]{0,30}\.guardrails"),
    ("looks-for-checkout", r"(?<!not )\b(look|search)\w* for the checkout"),
]

# The accepted wording (decision 32), as one paragraph piece each. Positive control only.
INSTR_NEW = (
    "Clone commands and the canonical skills' existing path examples use "
    "`SPEC_DRIVEN_GUARDRAILS_DIR`. It is exported before the session starts, set to "
    "the physical path of the local `.guardrails/source` checkout; the session does "
    "not set it. If a step calls a guardrails script and neither your dispatch prompt "
    "nor `printenv SPEC_DRIVEN_GUARDRAILS_DIR` gives a path, stop that step and "
    "report that the variable is empty, naming the script; do not look for the "
    "checkout another way. "
)
README_NEW = (
    "For shared scripts, export `SPEC_DRIVEN_GUARDRAILS_DIR` before you start the session, "
    "set to the physical path of the local `.guardrails/source` checkout; the session does "
    "not set it. A session that finds no path (none in its dispatch prompt, and `printenv "
    "SPEC_DRIVEN_GUARDRAILS_DIR` prints nothing) stops that step and reports that the "
    "variable is empty, naming the script; it does not look for the checkout another way. "
)
# The segment `put` replaces: from the sentence that holds the instruction up to the anchor
# sentence (the old text and the new text both fit, so `put` is idempotent).
INSTR_SEG = re.compile(r"(Resolve clone commands|Clone commands and the canonical).*?(?=A `\.claude/skills/<name>` example)", re.S)
README_SEG = re.compile(r"For shared scripts,.*?(?=Claude-only skill path examples map to)", re.S)
CHANGELOG_NEW = (
    "- #1019: The Codex instructions no longer tell a session to set\n"
    "  `SPEC_DRIVEN_GUARDRAILS_DIR` to the `.guardrails/source` checkout, which\n"
    "  contradicted step 3 of \"Wrapping up\" (\"If it prints nothing, stop and report\n"
    "  it\"). They now say the variable is exported before the session starts, and a\n"
    "  session that finds no path stops that step and reports it, as the Shared rule\n"
    "  of `role-contracts` already says. The README's Codex setup paragraph says the\n"
    "  same. Claude Code adopters are unaffected. Codex adopters get the change by\n"
    "  re-running `adopt.sh --runtime codex`, which refreshes the managed `AGENTS.md`\n"
    "  block.\n"
)


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def flat(s):
    return norm(s.replace("`", ""))


def rd(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def wr(path, text):
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def paragraphs(raw):
    """(start, end) of each run of non-blank lines."""
    return [(m.start(), m.end()) for m in re.finditer(r"(?:[^\n]+\n?)+", raw)]


def region(raw, anchor):
    """(span, error): the one paragraph whose flat text holds the anchor."""
    hits = [(s, e) for s, e in paragraphs(raw) if anchor in flat(raw[s:e]).lower()]
    if not hits:
        return None, "region-missing: no paragraph holds %r" % anchor
    if len(hits) > 1:
        return None, "region-ambiguous: %d paragraphs hold %r" % (len(hits), anchor)
    return hits[0], None


def fact_problems(text, facts):
    t = flat(text).lower()
    out = []
    for name, pats in facts:
        miss = [p for p in pats if not re.search(p, t)]
        if miss:
            out.append("fact-missing %s (%s)" % (name, miss[0]))
    return out


def other_instruction_problems(text):
    t = flat(text).lower()
    out = []
    for sent in SPLIT.split(flat(text)):
        sent = sent.lower()
        if re.search(SETTER, sent) and not re.search(EXEMPT, sent):
            out.append("other-instruction (%s)" % sent[:90])
    for name, pat in OTHER_LOOKUP:
        m = re.search(pat, t)
        if m:
            out.append("other-instruction %s (%s)" % (name, m.group(0)))
    return out


def check_texts(texts):
    """texts: {path: raw}. Returns a list of 'path: problem' lines."""
    out = []
    regions = {}
    for path, anchor, facts in (
        [(f, CODEX_ANCHOR, CODEX_FACTS) for f in CODEX_FILES]
        + [(README, README_ANCHOR, CODEX_FACTS), (SHARED, SHARED_ANCHOR, STOP_FACTS)]
    ):
        raw = texts.get(path)
        if raw is None:
            out.append("%s: file-missing" % path)
            continue
        span, err = region(raw, anchor)
        if err:
            out.append("%s: %s" % (path, err))
            continue
        text = raw[span[0]:span[1]]
        regions[path] = flat(text)
        for p in fact_problems(text, facts) + other_instruction_problems(text):
            out.append("%s: %s" % (path, p))
    # The two generated copies carry the source paragraph word for word.
    src = regions.get(CODEX_FILES[0])
    for path in CODEX_FILES[1:]:
        if src is not None and path in regions and regions[path] != src:
            out.append("%s: copy-differs from %s" % (path, CODEX_FILES[0]))
    return out


def read_texts(root):
    texts = {}
    for p in ALL_FILES:
        fp = os.path.join(root, p)
        if os.path.isfile(fp):
            texts[p] = rd(fp)
    return texts


# --- CHANGELOG (S1075) ---------------------------------------------------------------
def changelog_section(raw):
    m = re.search(r"^## v0\.13\.0\b.*$", raw, re.M)
    if not m:
        return None
    n = re.search(r"^## ", raw[m.end():], re.M)
    return (m.start(), m.end() + (n.start() if n else len(raw) - m.end()))


def entries(raw):
    """[(start, end, text)] for each bullet that starts '- #1019'."""
    out = []
    for m in re.finditer(r"^- #1019\b.*(?:\n(?!- |\n).*)*", raw, re.M):
        out.append((m.start(), m.end(), m.group(0)))
    return out


def changelog_problems(raw):
    sec = changelog_section(raw)
    if sec is None:
        return ["section-missing: no '## v0.13.0' heading"]
    es = entries(raw)
    if not es:
        return ["entry-missing: no '- #1019' entry in CHANGELOG.md"]
    if len(es) > 1:
        return ["entry-twice: %d '- #1019' entries" % len(es)]
    s, e, text = es[0]
    out = []
    if not (sec[0] <= s < sec[1]):
        out.append("entry-outside-v0.13.0-section")
    t = flat(text).lower()
    if not re.search(r"\bre-?run(ning)?\b[^.]{0,30}adopt\.sh --runtime codex\b|\badopt\.sh --runtime codex\b[^.]{0,30}\bagain\b", t):
        out.append("rerun-missing: the entry does not tell a Codex adopter to re-run adopt.sh --runtime codex")
    if not re.search(r"\bmanaged agents\.md block\b|\bagents\.md block\b", t):
        out.append("block-missing: the entry does not name the managed AGENTS.md block")
    for m in re.finditer(r"adopt\.sh\b(?! --runtime codex\b(?! --))", t):
        out.append("second-action: adopt.sh other than 'adopt.sh --runtime codex' (%s)" % t[m.start():m.start() + 40])
    for name, pat in [
        ("shell-command", r"\b(cp|git|rm|mv|ln|sed|readlink|export)\b"),
        ("adoption-answer", r"changes\.md|workflow-adoption|pending-changes|meaning version"),
    ]:
        m = re.search(pat, t)
        if m:
            out.append("second-action: %s (%s)" % (name, m.group(0)))
    return out


# --- controls --------------------------------------------------------------------------
def kill(text, facts, name):
    t = flat(text)
    for n, pats in facts:
        if n == name:
            new = re.sub(pats[0], " ", t, count=1, flags=re.I)
            if new == t:
                sys.exit("kill %s: the first pattern matched nothing in the region" % name)
            return norm(new)
    sys.exit("unknown fact " + name)


def replace_region(raw, anchor, new):
    span, err = region(raw, anchor)
    if err:
        sys.exit(err)
    return raw[:span[0]] + new + "\n" + raw[span[1]:]


PLANTS = {
    "old-instructions-sentence": "Resolve clone commands and the canonical skills' existing path examples by setting `SPEC_DRIVEN_GUARDRAILS_DIR` to the physical local `.guardrails/source` checkout for this session.",
    "old-readme-sentence": "For shared scripts, resolve the local `.guardrails/source` checkout into `SPEC_DRIVEN_GUARDRAILS_DIR` for the session.",
    "set-it-imperative": "Set `SPEC_DRIVEN_GUARDRAILS_DIR` to the local `.guardrails/source` checkout.",
    "map-source": "Map `.guardrails/source` to the variable.",
    "readlink": "If the variable is empty, run `readlink .guardrails/source` and use the result.",
    "find": "If the variable is empty, find the `.guardrails` checkout under the home directory.",
    "looks-for-checkout": "If it prints nothing, look for the checkout in the project.",
}


def controls(root):
    texts = read_texts(root)
    fails = []
    base = check_texts(texts)
    if base:
        return ["FAIL: the control base is not green: " + "; ".join(base[:3])]

    def expect(label, mutated, path, needle):
        got = [l for l in check_texts(mutated) if l.startswith(path + ": ") and needle in l]
        if not got:
            fails.append("FAIL: %s was not reported as '%s: ...%s'" % (label, path, needle))

    anchors = {f: CODEX_ANCHOR for f in CODEX_FILES}
    anchors[README] = README_ANCHOR
    anchors[SHARED] = SHARED_ANCHOR
    for path in ALL_FILES:
        facts = STOP_FACTS if path == SHARED else CODEX_FACTS
        span, _ = region(texts[path], anchors[path])
        reg = texts[path][span[0]:span[1]]
        for name, _p in facts:
            m = dict(texts)
            m[path] = replace_region(texts[path], anchors[path], kill(reg, facts, name))
            expect("fact %s killed in %s" % (name, path), m, path, "fact-missing " + name)
        for name, sentence in PLANTS.items():
            m = dict(texts)
            m[path] = replace_region(texts[path], anchors[path], flat(reg) + " " + sentence)
            want = "other-instruction"
            expect("plant %s in %s" % (name, path), m, path, want)
        # the anchor sentence gone: the region is reported, not skipped
        m = dict(texts)
        m[path] = replace_region(texts[path], anchors[path],
                                 re.sub(re.escape(anchors[path]), " ", flat(reg), count=1, flags=re.I))
        expect("the anchor sentence removed from %s" % path, m, path, "region-missing")
    # a hand edit of one generated copy only: the copy differs from its source
    for path in CODEX_FILES[1:]:
        span, _ = region(texts[path], CODEX_ANCHOR)
        reg = flat(texts[path][span[0]:span[1]])
        m = dict(texts)
        m[path] = replace_region(texts[path], CODEX_ANCHOR, reg.replace("stop that step", "stop this step", 1))
        expect("one word changed in %s only" % path, m, path, "copy-differs")
    # The Shared rule changed to the other answer is reported.
    m = dict(texts)
    span, _ = region(texts[SHARED], SHARED_ANCHOR)
    m[SHARED] = replace_region(texts[SHARED], SHARED_ANCHOR,
                               flat(texts[SHARED][span[0]:span[1]]).replace("do not look for the checkout another way: stop that step and report that the variable is empty, naming the script.", "map `.guardrails/source` into the variable."))
    expect("the Shared rule given the map answer", m, SHARED, "fact-missing")
    return fails


def put(root):
    for path, seg, new, anchor in (
        ("adapters/codex/INSTRUCTIONS.md", INSTR_SEG, INSTR_NEW, CODEX_ANCHOR),
        (README, README_SEG, README_NEW, README_ANCHOR),
    ):
        fp = os.path.join(root, path)
        raw = rd(fp)
        span, err = region(raw, anchor)
        if err:
            sys.exit("%s: %s" % (path, err))
        para = raw[span[0]:span[1]]
        flatp = norm(para)
        new_para, n = seg.subn(lambda _m: new, flatp, count=1)
        if n != 1:
            sys.exit("%s: the segment to replace was not found" % path)
        wr(fp, raw[:span[0]] + new_para + "\n" + raw[span[1]:])
    fp = os.path.join(root, CHANGELOG)
    raw = rd(fp)
    if not entries(raw):
        sec = changelog_section(raw)
        if sec is None:
            sys.exit("CHANGELOG.md: no v0.13.0 section")
        body = raw[sec[0]:sec[1]]
        last = [m for m in re.finditer(r"^- #\d+.*(?:\n(?!- |\n).*)*\n", body, re.M)][-1]
        at = sec[0] + last.end()
        wr(fp, raw[:at] + CHANGELOG_NEW + raw[at:])


def changelog_controls(root):
    raw = rd(os.path.join(root, CHANGELOG))
    fails = []
    base = changelog_problems(raw)
    if base:
        return ["FAIL: the control base is not green: " + "; ".join(base[:3])]
    es = entries(raw)
    s, e, text = es[0]

    def want(label, mutated, needle):
        if not any(needle in l for l in changelog_problems(mutated)):
            fails.append("FAIL: %s was not reported as '%s'" % (label, needle))

    want("the entry removed", raw[:s] + raw[e:], "entry-missing")
    want("a second entry", raw[:e] + "\n" + text + raw[e:], "entry-twice")
    removed = raw[:s] + raw[e:]
    at = removed.index("\n", changelog_section(removed)[1]) + 1
    moved = removed[:at] + text + "\n" + removed[at:]
    want("the entry moved to the next section", moved, "entry-outside-v0.13.0-section")
    flatt = flat(text)
    for label, old, new, needle in [
        ("the re-run command removed", "adopt.sh --runtime codex", "the installer", "rerun-missing"),
        ("`--runtime claude`", "adopt.sh --runtime codex", "adopt.sh --runtime claude", "rerun-missing"),
        ("`--hooks` added", "adopt.sh --runtime codex", "adopt.sh --runtime codex --hooks", "second-action"),
        ("a bare adopt.sh added", "block.", "block. Then run adopt.sh --user.", "second-action"),
        ("a copy command added", "block.", "block. Then cp the file.", "second-action"),
        ("a CHANGES.md answer asked", "block.", "block. Then answer the CHANGES.md row.", "second-action"),
        ("the managed block not named", "managed AGENTS.md block", "managed file", "block-missing"),
        ("the managed block not named (2)", "AGENTS.md block", "file", "block-missing"),
    ]:
        if old not in flatt:
            fails.append("FAIL: control %r does not apply: %r not in the entry" % (label, old))
            continue
        want(label, raw[:s] + "- #1019: " + norm(flatt.replace(old, new, 1)).split("- #1019: ", 1)[-1] + "\n" + raw[e:], needle)
    return fails


def main(argv):
    if len(argv) != 3 or argv[1] not in ("check", "changelog", "put", "controls", "changelog-controls"):
        print(__doc__, file=sys.stderr)
        return 2
    cmd, root = argv[1], argv[2]
    try:
        if cmd == "check":
            for line in check_texts(read_texts(root)):
                print(line)
        elif cmd == "changelog":
            for line in changelog_problems(rd(os.path.join(root, CHANGELOG))):
                print(line)
        elif cmd == "put":
            put(root)
        elif cmd == "controls":
            for line in controls(root):
                print(line)
        else:
            for line in changelog_controls(root):
                print(line)
    except OSError as e:
        print("unreadable: %s" % e, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
