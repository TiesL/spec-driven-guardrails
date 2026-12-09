#!/usr/bin/env python3
"""Text seam for #977 AC7 and AC8: the `## v0.13.0` section of CHANGELOG.md.

Usage:
  changelog-977-facts.py <CHANGELOG.md> generated <path>...
      the violations of the AC8 facts, one per line "#NNN: <fact>: <detail>" (nothing
      printed: none). <path>... are the files the generator writes (the oracle, which
      the case reads from a run of the generator, never from this file).
  changelog-977-facts.py controls generated
      runs the facts on wordings that must pass and wordings that must not (the
      mutation controls of S1043); prints one "FAIL: ..." line per control that went
      the wrong way, exit 1; nothing and exit 0 when all hold.
Exit 2: usage error or text that cannot be found.

The AC8 facts compare the code spans of a phrase with a set a generator run computed
(A91 addendum 2, D1 (2)). The Codex passage of AC7 is not read here: codex_unit locates
it, and test/fixtures/prose-pins-977.py pins its text (A91 addendum 2, D2).
"""
import re
import sys

HEADING = "## v0.13.0"
SPAN = re.compile(r"`([^`]*)`")


def norm(text):
    return " ".join(text.split())


# --- The section, its entries and its adopter paragraph --------------------

def section_lines(text):
    out, on = [], False
    for line in text.split("\n"):
        if line.startswith("## "):
            if on:
                break
            on = line == HEADING or line.startswith(HEADING + " ")
            continue
        if on:
            out.append(line)
    return out


def paragraphs(lines):
    out, cur = [], []
    for line in lines + [""]:
        if line.strip():
            cur.append(line)
        elif cur:
            out.append(cur)
            cur = []
    return out


def entries(lines):
    """The `- #NNN` entries of the section: {"#763": whitespace-normalized text}."""
    res, key = {}, None
    for para in paragraphs(lines):
        if not para[0].startswith("- "):
            continue
        for line in para:
            m = re.match(r"- (#[0-9]+)\b", line)
            if m:
                key = m.group(1)
                res[key] = line[2:].strip()
            elif line.startswith("- "):
                key = None
            elif key is not None:
                res[key] += " " + line.strip()
    return {k: norm(v) for k, v in res.items()}


def adopter_text(lines):
    """The text of the section outside the bullet entries."""
    return norm(" ".join(" ".join(p) for p in paragraphs(lines) if not p[0].startswith("- ")))


def cut(text, clauses):
    """Split TEXT at sentence ends, and at ';' when CLAUSES, never inside a code span."""
    out, start, in_span, i, n = [], 0, False, 0, len(text)
    while i < n:
        c = text[i]
        if c == "`":
            in_span = not in_span
        elif not in_span:
            end = None
            if c in ".!?" and (i + 1 == n or text[i + 1].isspace() or text[i + 1] == ")"):
                end = i + 2 if i + 1 < n and text[i + 1] == ")" else i + 1
            elif clauses and c == ";":
                end = i + 1
            if end is not None:
                out.append(text[start:end].strip())
                start, i = end, end - 1
        i += 1
    if text[start:].strip():
        out.append(text[start:].strip())
    return out


# --- The Codex passage of the adopter paragraph (AC7), located and not read -----

CODEX_FIRST = "Codex adopters ("
CODEX_LAST = "activation: unverified"


def codex_unit(path):
    """The whitespace-normalized passage of the v0.13.0 adopter paragraph from the sentence
    that begins `Codex adopters (` to the sentence that holds `activation: unverified`
    (A91 addendum 2, D2); None when either sentence is not there."""
    with open(path, encoding="utf-8") as handle:
        sentences = cut(adopter_text(section_lines(handle.read())), False)
    first = next((i for i, s in enumerate(sentences) if s.startswith(CODEX_FIRST)), None)
    if first is None:
        return None
    last = next((i for i in range(first, len(sentences)) if CODEX_LAST in sentences[i]), None)
    return None if last is None else norm(" ".join(sentences[first:last + 1]))


# --- AC8: what the entries call generated copies ---------------------------

SEP = r"(?:\s*,\s*and\s+|\s*,\s*|\s+and\s+|\s+or\s+|\s*&\s*)"
RUN = r"@C[0-9]+@(?:" + SEP + r"@C[0-9]+@)*"
COPIES = re.compile(r"generated\s+(?:copy|copies|files?)\b", re.I)
COUNT = {"two": 2, "three": 3, "four": 4, "five": 5, "2": 2, "3": 3, "4": 4, "5": 5}
ENTRY_FACTS = {  # what each entry still says (AC8: everything else stays)
    "#763": [("p-763-names-its-scenarios", r"S996-S1001"), ("p-763-defines-ci-is-green", r"CI is green")],
    "#903": [("p-903-names-its-scenarios", r"S1002-S1007"), ("p-903-glosses-d6", r"\bD6\b")],
    "#762": [("p-762-names-its-scenarios", r"S1010-S1019"), ("p-762-literal-path-rule", r"literal-path")],
}


def mask(text):
    spans = []

    def put(match):
        spans.append(norm(match.group(1)))
        return "@C%d@" % (len(spans) - 1)

    return SPAN.sub(put, text), spans


def phrases(masked):
    """Every phrase that calls files generated copies: (named copies, source, count),
    the copies and the source as indexes of the code spans of MASKED."""
    out = []
    for sentence in cut(masked, False):
        for m in COPIES.finditer(sentence):
            before, after = sentence[:m.start()], sentence[m.end():]
            named, source, count = [], None, None
            c = re.search(r"\b(two|three|four|five|[2-5])\s+$", before, re.I)
            if c:
                count = COUNT[c.group(1).lower()]
            s = re.search(r"(@C[0-9]+@)\s*(?:\(\s*)?(?:with|plus|and|\+)\s+(?:its\s+|their\s+|the\s+)?"
                          r"(?:(?:two|three|four|five|[2-5])\s+)?$", before, re.I)
            if s:
                source = int(s.group(1)[2:-1])
            o = re.match(r"\s+of\s+(@C[0-9]+@)", after)
            if o:
                source = int(o.group(1)[2:-1])
            a = re.match(r"\s*(?:are|is|:|—|-|\()?\s*(" + RUN + ")", after)
            if a:
                named = [int(i) for i in re.findall(r"@C([0-9]+)@", a.group(1))]
            b = re.search("(" + RUN + r")\s*\)?\s*(?:are|is|as)\s+(?:the\s+|its\s+)?"
                          r"(?:(?:two|three|four|five|[2-5])\s+)?$", before, re.I)
            if b:
                named = [int(i) for i in re.findall(r"@C([0-9]+)@", b.group(1))]
            out.append((named, source, count))
    return out


def generated_violations(text, written):
    lines = section_lines(text)
    found = entries(lines)
    if not found:
        return None
    written, out = set(written), []
    for key in sorted(found):
        masked, spans = mask(found[key])
        named_all = set()
        for named, source, count in phrases(masked):
            named_all.update(named)
            for i in named:
                if spans[i] not in written:
                    out.append("%s: g2-named-copy-is-not-generated: `%s`" % (key, spans[i]))
            if count is not None and count != len(written):
                out.append("%s: g3-count-differs: says %d, the generator writes %d" % (key, count, len(written)))
            if source is not None and spans[source] in written:
                out.append("%s: g4-generated-file-called-the-source: `%s`" % (key, spans[source]))
        if key in ENTRY_FACTS:
            if not any(s == "policy/WORKFLOW.md" for i, s in enumerate(spans) if i not in named_all):
                out.append("%s: g1-source-not-named: `policy/WORKFLOW.md` is not named outside a list of copies" % key)
            for name, pattern in ENTRY_FACTS[key]:
                if not re.search(pattern, found[key]):
                    out.append("%s: %s: the entry no longer says it" % (key, name))
    if not re.search(r"changed `adapters/codex/AGENTS\.md`", adopter_text(lines)) or not any(
            "stale" in s and "adapters/codex/AGENTS.md" in s and "`AGENTS.md`" in s
            for s in cut(adopter_text(lines), False)):
        out.append("adopter paragraph: p-codex-agents-md-stale: the sentence that names `adapters/codex/AGENTS.md` "
                   "as the file whose change makes the `AGENTS.md` block stale is gone")
    return out


# --- The mutation controls --------------------------------------------------

GEN = ["WORKFLOW.md", "adapters/codex/AGENTS.md", "AGENTS.md"]
CODEX_TAIL = ("Codex adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`: until then "
              "their managed `AGENTS.md` block is reported stale, because #762, #763 and #903 changed "
              "`adapters/codex/AGENTS.md`.")
E763 = ("- #763: Step 4 of \"Wrapping up\" in `policy/WORKFLOW.md` defines \"CI is green\" for a pull request that "
        "reports no CI checks. %s carry the same sentence (S996-S1001).")
E903 = ("- #903: `policy/WORKFLOW.md` names no repository-only term in D6. %s carry the same change (S1002-S1007).")
E762 = ("- #762: `skills/role-contracts/SKILL.md` adds two shared rules. `skills/pre-merge-review/SKILL.md` and %s "
        "follow the literal-path rule (S1010-S1019).")
COPIES_OK = "The generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`"
WORDINGS_OK = {
    "the copies named after the source": (COPIES_OK, COPIES_OK, "`policy/WORKFLOW.md` (with its three generated copies)"),
    "the source and its copies": ("`policy/WORKFLOW.md` and its generated copies `WORKFLOW.md`, `AGENTS.md` and "
                                  "`adapters/codex/AGENTS.md`",) * 2 + ("`policy/WORKFLOW.md` and its three generated copies",),
    "copies named before the verb": ("`AGENTS.md` and `WORKFLOW.md` are generated copies of `policy/WORKFLOW.md`, as is "
                                     "`adapters/codex/AGENTS.md`; they",) * 2
    + ("`policy/WORKFLOW.md` (the source of the three generated copies)",),
}


def build(e763, e903, e762):
    return "\n".join([
        "## Unreleased", "", "## v0.13.0 — x (2026-12-09)", "",
        E763 % e763, E903 % e903, E762 % e762, "",
        "Claude Code adopters need no action. " + CODEX_TAIL, ""])


def generated_controls():
    out = []
    for name, (a, b, c) in WORDINGS_OK.items():
        got = generated_violations(build(a, b, c), GEN)
        if got != []:
            out.append("FAIL: the accepted wording '%s' is read as: %s" % (name, "; ".join(got or ["unreadable"])))
    src = "`policy/WORKFLOW.md` (with its three generated copies)"
    fail = {
        "policy/WORKFLOW.md among the copies of #763": (
            build("The generated copies `AGENTS.md`, `policy/WORKFLOW.md` and `adapters/codex/AGENTS.md`", COPIES_OK, src),
            ["#763: g2-"]),
        "policy/WORKFLOW.md among the copies of #903": (
            build(COPIES_OK, "The generated copies `AGENTS.md`, `policy/WORKFLOW.md` and `adapters/codex/AGENTS.md`", src),
            ["#903: g2-"]),
        "the original WORKFLOW.md has three generated copies (#762)": (
            build(COPIES_OK, COPIES_OK, "`WORKFLOW.md` (with the three generated copies)"),
            ["#762: g1-", "#762: g4-"]),
        "a count of two": (build(COPIES_OK, COPIES_OK, "`policy/WORKFLOW.md` (with its two generated copies)"),
                           ["#762: g3-"]),
        "a count of four": (build("The four generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`",
                                  COPIES_OK, src), ["#763: g3-"]),
        "a file that is no copy": (build(COPIES_OK, "The generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md`, "
                                         "`AGENTS.md` and `lib/workflow-adapters.py`", src), ["#903: g2-"]),
        "the source is named nowhere in #763": (
            build(COPIES_OK, COPIES_OK, src).replace("in `policy/WORKFLOW.md` defines", "in the workflow defines"),
            ["#763: g1-"]),
        "the scenario references of #903 gone": (
            build(COPIES_OK, COPIES_OK, src).replace(" (S1002-S1007)", ""), ["#903: p-903-names-its-scenarios"]),
        "the Codex sentence gone": (
            build(COPIES_OK, COPIES_OK, src).replace(CODEX_TAIL, "Codex adopters should re-run."),
            ["adopter paragraph: p-codex-agents-md-stale"]),
    }
    for name, (text, want) in fail.items():
        got = generated_violations(text, GEN) or []
        if len(got) != len(want) or not all(any(g.startswith(w) for g in got) for w in want):
            out.append("FAIL: control '%s' is read as [%s], expected one violation each of [%s]"
                       % (name, "; ".join(got), " ".join(want)))
    return out


# --- Command line -----------------------------------------------------------

def main(argv):
    if len(argv) == 3 and argv[1] == "controls" and argv[2] == "generated":
        failed = generated_controls()
        if failed:
            print("\n".join(failed))
        return 1 if failed else 0
    if len(argv) >= 3 and argv[2] == "generated":
        try:
            text = open(argv[1], encoding="utf-8").read()
        except OSError as err:
            sys.stderr.write("cannot read %s: %s\n" % (argv[1], err))
            return 2
        got = generated_violations(text, argv[3:])
        if got is None:
            sys.stderr.write("the v0.13.0 section has no entries\n")
            return 2
        if got:
            print("\n".join(got))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
