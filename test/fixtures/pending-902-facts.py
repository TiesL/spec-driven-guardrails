#!/usr/bin/env python3
"""Text seam for #902 and #977: the pending-marker text of skills/write-spec/SKILL.md.

Usage: pending-902-facts.py <skill> <group> [--kill NAME]
Prints the names of the facts of GROUP that the section does not state, one
per line (nothing printed: all stated). --kill NAME first deletes every match
of that fact from the section (the mutation control). Exit 0 always; exit 2
for a usage error or a section that cannot be found.

The section is the pending-marker text: from the line that starts with
"Under a `PRD.md` ID heading" up to the line that starts "**Link 2, recorded".
It is read whitespace-normalized and case-insensitively. Facts are regexes on
named facts (AC1-AC3 of #902), not on one wording.

Other modes (#977, A91 addendum 1):
  pending-902-facts.py <skill> commands
      the `diff` and `cp` command lines the section states, exactly two lines.
  pending-902-facts.py <CHANGELOG.md> ac5-changelog [--kill NAME]
      the AC5 facts (the group below) on the paragraph of the `## v0.13.0`
      section that holds the refresh steps.
  pending-902-facts.py <file> validation <place>
      the commands of the validation step that ends the refresh, one per line:
      "<command>TAB<always|has-check>". `always`: the step gives the command
      with no condition. `has-check`: only under a condition that the project
      has a `check`. This is the one classifier; it is conservative: a clause
      it cannot read as such a condition is `always`. Exit 3: no such step.
  pending-902-facts.py <file> sweep <skill-refresh|changelog-refresh> [--kill NAME]
      the commands of the whole refresh text (the skill's refresh bullet with its
      sub-bullets, the CHANGELOG refresh paragraph) that a project may lack, with no
      condition, one "<command>TAB<status>" each: nothing printed means none. A code
      span that starts with ./ is one, unless it is ./check-traceability.sh . or
      ./check under a condition that the project has a `check`.
  pending-902-facts.py <file> vfacts <place> [--kill NAME]
      the names of the V facts (A91 addendum 1, D3) the step does not state.
      --kill NAME first breaks that fact in the step (the mutation control);
      restore-check puts an unconditional `./check` back into the step.
PLACE and the file it reads: skill (SKILL.md: the bullet that follows the
`cp ... chmod +x ...` bullet), step4 and note3 (ARCHITECTURE.md: the line
after **Step 4, now:** and after **Release-note step (3), now:**), changelog
(CHANGELOG.md: the `## v0.13.0` text from the end of the `cp` command to the
end of the sentence that holds the next `commit`), text (the whole file is the
step, for wordings under test).
"""
import re
import sys

START = "Under a `PRD.md` ID heading"
END = "**Link 2, recorded"
DIFF = "diff -u <guardrails>/templates/check-traceability.sh check-traceability.sh"
CP = ("cp <guardrails>/templates/check-traceability.sh check-traceability.sh"
      " && chmod +x check-traceability.sh")
F = lambda s: re.escape(s)

FACTS = {
    # AC1 (a)
    "a-commit-time-only": r"(only|just)[^.]{0,60}commit time|commit time[^.]{0,30}only",
    "a-flag": r"\./check-traceability\.sh --allow-pending",
    "a-ci-rejects": r"\bCI\b[^.]{0,80}(reject|refus|not accept|never accept)|(reject|refus)[^.]{0,80}\bCI\b",
    "a-other-runs-reject": r"(promotion|CI|merge)[^.]{0,120}(reject|refus)",
    # AC1 (b)
    "b-never-overwrites": r"adopt\.sh[^.]{0,80}(never|not|won't|does not)[^.]{0,20}overwrit",
    "b-needs-refresh": r"check-traceability\.sh[^.]{0,200}(refresh|current template|up to date|update)|(refresh|update)[^.]{0,120}check-traceability\.sh",
    # AC1 (c)
    "c-adopt-no-check-commit": r"adopt\.sh[^.]{0,60}(does not|doesn't|never)[^.]{0,20}(create|scaffold|write|add)[^.]{0,30}check-commit",
    "c-path-reaches-flag": r"check-commit[^.]{0,200}--allow-pending",
    # AC1 existing sentences stay
    "keep-strict-rejects": r"strict checks reject (it|the marker|this marker|a marker) even after coverage exists",
    "keep-qa-deletes": r"QA deletes the marker in the commit that adds the scenarios covering that heading",
    # AC2 (#902) and AC5 (#977): what the refresh text already tells the adopter.
    # The validation step that ends it is judged by the V facts below, not here.
    "r-diff-step": F(DIFF),
    "r-cp-step": F(CP),
    "r-diff-shows-local-edits": r"\bshows? (your |the )?local edits",
    "r-cp-replaces": r"\b(replaces?|overwrites?) (the|your) (copy|file)",
    "r-header-pointer": r"header",
    "r-discards-local-edits": r"discard\w*[^.]{0,30}local edits",
    "r-can-turn-red": r"(green|pass)[^.]{0,80}\bred\b|can (fail|be red|turn red)",
    "r-reads-stricter": r"\bstricter\b",
    "r-guardrails-defined": r"<guardrails>[^.]{0,80}(checkout|clone)|(checkout|clone)[^.]{0,80}<guardrails>",
    # AC3
    "k-not-scaffolded": r"check-commit[^.]{0,80}(not|never|isn't)[^.]{0,20}(scaffold|created|create)|(does not|doesn't|never)[^.]{0,20}(create|scaffold)[^.]{0,30}check-commit",
    "k-no-template": r"(no|not (from|a)) template|nothing to refresh|cannot be refreshed|can't be refreshed|not refreshable",
    "k-project-change": r"(create|write|add)\w* or (edit|change|update)|(edit|change|update)\w* or (create|write|add)|your own",
    "k-reference-repo": r"(this|the guardrails) repo(sitory)?'?s? [^.]{0,10}check-commit|reference[^.]{0,200}check-commit|check-commit[^.]{0,200}reference",
    "k-branch-top-of-check": r"(top|start|beginning) of [^.]{0,3}check",
    "k-forward-call": r"(forward|pass)\w* (it|the flag|`?--allow-pending`?)|(call|line)[^.]{0,40}(forward|pass)",
    "k-flag-order": r"(directly|right|immediately) after `?--no-tests`?",
    "k-first-argument": r"first argument",
    "k-executable": r"executable",
    "k-no-check-commit-note": r"(without|no|missing)[^.]{0,20}`?check-commit`?[^.]{0,200}(note|never pass|not accept)",
    # hygiene: holds today and must keep holding
    "h-no-line-numbers": None,
    "h-no-spec-ids": None,
    "h-old-sentence-gone": None,
}
GROUPS = {
    "ac1": ["a-commit-time-only", "a-flag", "a-ci-rejects", "a-other-runs-reject",
            "b-never-overwrites", "b-needs-refresh", "c-adopt-no-check-commit",
            "c-path-reaches-flag", "keep-strict-rejects", "keep-qa-deletes",
            "h-old-sentence-gone"],
    "ac2": ["r-diff-step", "r-cp-step", "r-diff-shows-local-edits", "r-cp-replaces",
            "r-header-pointer", "r-discards-local-edits", "r-can-turn-red",
            "r-reads-stricter", "r-guardrails-defined"],
    # The same clauses as ac2 where the CHANGELOG paragraph states them; the
    # paragraph does not point to the script's header and never did.
    "ac5-changelog": ["r-diff-step", "r-cp-step", "r-diff-shows-local-edits",
                      "r-cp-replaces", "r-discards-local-edits", "r-can-turn-red",
                      "r-reads-stricter", "r-guardrails-defined"],
    "ac3": ["k-not-scaffolded", "k-no-template", "k-project-change",
            "k-reference-repo", "k-branch-top-of-check", "k-forward-call",
            "k-flag-order", "k-first-argument", "k-executable",
            "k-no-check-commit-note"],
    "hygiene": ["h-no-line-numbers", "h-no-spec-ids"],
}


def section(path):
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith(START)), None)
    end = next((i for i, l in enumerate(lines) if l.startswith(END)), None)
    if start is None or end is None or end <= start:
        # The Developer may restructure; the section is still bounded by the
        # surrounding headings. Fall back to the Link 2 lead, else give up.
        sys.stderr.write("pending section not found\n")
        sys.exit(2)
    return " ".join(" ".join(lines[start:end]).split())


def present(name, text):
    if name == "h-no-line-numbers":
        return re.search(r"\bcheck:[0-9]|:[0-9]+-[0-9]+\b", text) is None
    if name == "h-no-spec-ids":
        return re.search(r"\bA[0-9]{2}\b|\bS[0-9]{2,}\b|\bD[0-9]\b", text) is None
    if name == "h-old-sentence-gone":
        return "Only `check-commit` accepts this marker" not in text
    return re.search(FACTS[name], text, re.I) is not None


def commands(path):
    """Print the diff and cp command lines the section states, else exit 3."""
    text = section(path)
    for cmd in (DIFF, CP):
        if cmd not in text:
            sys.stderr.write("the skill does not state: " + cmd + "\n")
            return 3
        print(cmd)
    return 0


# --- The validation step that ends the refresh (#977, A91 addendum 1) -------

SCRIPT = "./check-traceability.sh ."
CHECK = "./check"
V_FACTS = ["v1-script-always", "v2-check-has-check", "v3-fix-and-commit",
           "v4-no-other-command"]
BULLET = re.compile(r"^(\s*)(?:[-*+]|[0-9]+[.)])\s+")
SPAN = re.compile(r"`([^`]*)`")
PLACEHOLDER = re.compile(r"@C([0-9]+)@")

# A clause that says the project has a `check`. Commas and semicolons end it, so
# "if your project has one, run that too" is read up to the comma. Anything this
# does not read stays `always`; a clause about something else ("if it fails")
# and a negated one ("if your project has no check") are never read as one.
_LEAD = r"\b(?:if|when|whenever|where|wherever|provided|in case|as long as)\b"
_HAS = (r"\b(?:has|have|having|had|owns?|keeps?|uses?|defines?|maintains?|provides?|"
        r"includes?|contains?|carr(?:y|ies)|ships?|wrote|written|created?|creates?|"
        r"there is|there's)\b")
_EXISTS = (r"\b(?:exists?|existing|is present|are present|is available|is there|"
           r"is in place|is executable)\b")
_REF = r"(?:\bone\b|\bchecks?\b|@C[0-9]+@)"
_NEGATED = r"\b(?:no|not|none|never|without|lacks?|lacking|missing)\b|n't"
CONDITIONS = [
    re.compile(_LEAD + r"[^,;]*?" + _HAS + r"[^,;]*?" + _REF, re.I),
    re.compile(_LEAD + r"[^,;]*?" + _REF + r"[^,;]*?" + _EXISTS, re.I),
    re.compile(_LEAD + r"[^,;]*?\bit\b[^,;]*?" + _EXISTS, re.I),
    re.compile(r"\b(?:if|when|where)\s+(?:present|available|any)\b", re.I),
]
V3_FIX = re.compile(r"\bfix\b[^;.]{0,60}?\b(?:names?|named|reports?|reported|prints?|"
                    r"printed|shows?|shown|finds?|found|flags?|flagged|says?|lists?|"
                    r"findings?)\b", re.I)
V3_COMMIT = re.compile(r"(?<![-\w])commit(?:s|ted)?\b", re.I)


def norm(text):
    return " ".join(text.split())


def mask(text):
    """Replace each code span with @C<n>@ so no period or space inside a span can
    end or join a clause. Returns (masked text, spans in order)."""
    spans = []

    def put(match):
        spans.append(norm(match.group(1)))
        return "@C%d@" % (len(spans) - 1)

    return SPAN.sub(put, text), spans


def unmask(text, spans):
    return PLACEHOLDER.sub(lambda m: "`" + spans[int(m.group(1))] + "`", text)


def clause_ranges(masked):
    """Offsets of the clauses of a masked text: split at ; ( ) and at a sentence
    end (a period, ! or ? followed by a space or the end)."""
    out, start = [], 0
    for m in re.finditer(r"[;()]|[.!?](?=\s|$)", masked):
        out.append((start, m.start()))
        start = m.end()
    out.append((start, len(masked)))
    return out


def conditions(masked, spans):
    """The conditions on the project having a `check`: (start, end, covered), the
    offsets in the masked text and the mentions (placeholder offset, span index) that
    the condition covers. A condition before a command covers the commands after it
    in the clause; one after the commands covers the nearest one before it; a command
    named inside the condition is covered."""
    found = []
    for cs, ce in clause_ranges(masked):
        clause = masked[cs:ce]
        mentions = [(m.start(), int(m.group(1))) for m in PLACEHOLDER.finditer(clause)]
        for rx in CONDITIONS:
            for m in rx.finditer(clause):
                if re.search(_NEGATED, m.group(0), re.I):
                    continue
                inside = [(p, n) for p, n in mentions if m.start() <= p < m.end()]
                if any(spans[n] != CHECK for _, n in inside):
                    continue
                after = [(p, n) for p, n in mentions if p >= m.end()]
                before = [(p, n) for p, n in mentions if p < m.start()]
                if after:
                    covered = inside + after
                elif inside:
                    covered = inside
                elif before:
                    covered = [before[-1]]
                else:
                    covered = []
                found.append((cs + m.start(), cs + m.end(),
                              [(cs + p, n) for p, n in covered]))
    return found


def classify(text):
    """(ordered distinct commands, {command: always|has-check}) for the code spans of
    a validation step. A command is has-check only if every mention is covered by a
    condition on the project having a `check`."""
    masked, spans = mask(text)
    covered = set()
    for _, _, cov in conditions(masked, spans):
        covered.update(cov)
    mentions = [(m.start(), int(m.group(1))) for m in PLACEHOLDER.finditer(masked)]
    order, status = [], {}
    for pos, n in mentions:
        cmd = spans[n]
        if cmd not in status:
            order.append(cmd)
            status[cmd] = "has-check"
        if (pos, n) not in covered:
            status[cmd] = "always"
    return order, status


def v_missing(text):
    """The V facts of A91 addendum 1 (D3) that the step text does not state."""
    order, status = classify(text)
    masked, _ = mask(text)
    stated = {
        "v1-script-always": status.get(SCRIPT) == "always",
        "v2-check-has-check": status.get(CHECK) == "has-check",
        "v3-fix-and-commit": V3_FIX.search(masked) is not None
        and V3_COMMIT.search(masked) is not None,
        "v4-no-other-command": set(order) == {SCRIPT, CHECK},
    }
    return [name for name in V_FACTS if not stated[name]]


def kill_v(text, name):
    """Break one V fact in a step text (the mutation control)."""
    masked, spans = mask(text)
    if name == "v1-script-always":
        masked = PLACEHOLDER.sub(lambda m: "" if spans[int(m.group(1))] == SCRIPT
                                 else m.group(0), masked)
    elif name == "v2-check-has-check":
        for s, e, _ in sorted(conditions(masked, spans), reverse=True):
            masked = masked[:s] + masked[e:]
    elif name == "v3-fix-and-commit":
        masked = V3_COMMIT.sub("", V3_FIX.sub("", masked))
    elif name == "v4-no-other-command":
        return text + " ; then run `./check-commit`."
    elif name == "restore-check":
        # Its own clause, so that no condition of the step can reach it.
        return text + " ; then run `./check`."
    else:
        sys.stderr.write("unknown mutation: " + name + "\n")
        sys.exit(2)
    return unmask(masked, spans)


def items(lines):
    """Group the lines of a list into items: [indent, [lines]]; a blank line is None."""
    out = []
    for line in lines:
        m = BULLET.match(line)
        if m:
            out.append([len(m.group(1)), [line]])
        elif not line.strip():
            out.append(None)
        elif out and out[-1] is not None and len(line) - len(line.lstrip()) > out[-1][0]:
            out[-1][1].append(line)
        else:
            out.append([-1, [line]])
    return out


def skill_unit(path):
    """The bullet that follows the `cp ... chmod +x ...` bullet inside the
    pending-marker section, without its bullet marker; None if there is none."""
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith(START)), None)
    end = next((i for i, l in enumerate(lines) if l.startswith(END)), None)
    if start is None or end is None or end <= start:
        sys.stderr.write("pending section not found\n")
        sys.exit(2)
    grouped = items(lines[start:end])
    for i, item in enumerate(grouped):
        if item is None or item[0] < 0 or CP not in norm(" ".join(item[1])):
            continue
        j = i + 1
        while j < len(grouped) and grouped[j] is None:
            j += 1
        if j < len(grouped) and grouped[j] is not None and grouped[j][0] == item[0]:
            return BULLET.sub("", norm(" ".join(grouped[j][1])), count=1)
        return None
    return None


def arch_unit(path, label):
    """The text after a bold label on its line in ARCHITECTURE.md (the addendum)."""
    for line in open(path, encoding="utf-8").read().split("\n"):
        if line.startswith(label):
            return norm(line[len(label):])
    return None


def changelog_section(path, heading):
    """The lines of the first `## ` section whose heading starts with HEADING."""
    out, on = [], False
    for line in open(path, encoding="utf-8").read().split("\n"):
        if line.startswith("## "):
            if on:
                break
            on = line == heading or line.startswith(heading + " ")
            continue
        if on:
            out.append(line)
    return out


def changelog_unit(path):
    """The `## v0.13.0` text from the end of the cp command to the next `commit`,
    and on to the end of the sentence that holds it, so that a command added to that
    sentence after the word is still read."""
    text = norm(" ".join(changelog_section(path, "## v0.13.0")))
    at = text.find(CP)
    if at < 0:
        return None
    rest = text[at + len(CP):]
    if rest.startswith("`"):
        rest = rest[1:]
    masked, spans = mask(rest)
    m = V3_COMMIT.search(masked)
    if not m:
        return None
    stop = re.search(r"[.!?](?=\s|$)", masked[m.end():])
    cut = m.end() + (stop.end() if stop else len(masked) - m.end())
    return norm(unmask(masked[:cut], spans))


def skill_refresh(path):
    """The refresh bullet of the skill ("A current check-traceability.sh") with its
    sub-bullets: the parent of the cp bullet and every item under it."""
    lines = open(path, encoding="utf-8").read().split("\n")
    start = next((i for i, l in enumerate(lines) if l.startswith(START)), None)
    end = next((i for i, l in enumerate(lines) if l.startswith(END)), None)
    if start is None or end is None or end <= start:
        sys.stderr.write("pending section not found\n")
        sys.exit(2)
    grouped = items(lines[start:end])
    for i, item in enumerate(grouped):
        if item is None or item[0] < 0 or CP not in norm(" ".join(item[1])):
            continue
        p = i
        while p > 0 and (grouped[p] is None or grouped[p][0] >= item[0]):
            p -= 1
        if grouped[p] is None or grouped[p][0] < 0 or grouped[p][0] >= item[0]:
            p = i
        parts = [norm(" ".join(grouped[p][1]))]
        for later in grouped[p + 1:]:
            if later is not None and later[0] <= grouped[p][0]:
                break
            if later is not None:
                parts.append(norm(" ".join(later[1])))
        return " ".join(parts)
    return None


def changelog_paragraph(path):
    """The paragraph of the `## v0.13.0` section that holds the cp command."""
    para = []
    for line in changelog_section(path, "## v0.13.0") + [""]:
        if line.strip():
            para.append(line)
            continue
        text = norm(" ".join(para))
        if CP in text:
            return text
        para = []
    return None


def sweep(text):
    """The commands of a refresh text that a project may lack, with no condition: a
    code span that starts with ./ and is neither ./check-traceability.sh . nor a ./check
    under a condition that the project has a `check`. One "<command>TAB<status>" each."""
    order, status = classify(text)
    return [cmd + "\t" + status[cmd] for cmd in order
            if cmd.startswith("./") and cmd != SCRIPT
            and not (cmd == CHECK and status[cmd] == "has-check")]


PLACES = {
    "skill": lambda path: skill_unit(path),
    "step4": lambda path: arch_unit(path, "**Step 4, now:**"),
    "note3": lambda path: arch_unit(path, "**Release-note step (3), now:**"),
    "changelog": lambda path: changelog_unit(path),
    "text": lambda path: norm(sys.stdin.read() if path == "-" else open(path, encoding="utf-8").read()),
}


REFRESH = {
    "skill-refresh": lambda path: skill_refresh(path),
    "changelog-refresh": lambda path: changelog_paragraph(path),
}


def unit(path, place):
    if place not in PLACES:
        sys.stderr.write("unknown place: %s (one of %s)\n" % (place, " ".join(sorted(PLACES))))
        sys.exit(2)
    text = PLACES[place](path)
    if not text or not SPAN.search(text):
        sys.stderr.write("the validation step of %s was not found in %s\n" % (place, path))
        sys.exit(3)
    return text


def main(argv):
    if len(argv) == 3 and argv[2] == "commands":
        return commands(argv[1])
    if len(argv) < 3:
        sys.stderr.write(__doc__)
        return 2
    if argv[2] in ("validation", "vfacts"):
        if len(argv) < 4:
            sys.stderr.write(__doc__)
            return 2
        text = unit(argv[1], argv[3])
        if argv[2] == "validation":
            order, status = classify(text)
            for cmd in order:
                print(cmd + "\t" + status[cmd])
            return 0
        if len(argv) == 6 and argv[4] == "--kill":
            text = kill_v(text, argv[5])
        for name in v_missing(text):
            print(name)
        return 0
    if argv[2] == "sweep":
        if len(argv) < 4 or argv[3] not in REFRESH:
            sys.stderr.write(__doc__)
            return 2
        text = REFRESH[argv[3]](argv[1])
        if not text:
            sys.stderr.write("the refresh text of %s was not found in %s\n" % (argv[3], argv[1]))
            return 3
        if len(argv) == 6 and argv[4] == "--kill":
            text = kill_v(text, argv[5])
        for line in sweep(text):
            print(line)
        return 0
    if argv[2] == "ac5-changelog":
        text = changelog_paragraph(argv[1])
        if text is None:
            sys.stderr.write("the refresh paragraph of the v0.13.0 section was not found\n")
            return 2
    else:
        text = section(argv[1])
    names = GROUPS[argv[2]]
    if len(argv) == 5 and argv[3] == "--kill":
        if FACTS[argv[4]] is not None:
            text = re.sub(FACTS[argv[4]], " ", text, flags=re.I)
    for n in names:
        if not present(n, text):
            print(n)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
