#!/usr/bin/env python3
"""Text seam for #902 and #977: the pending-marker text of skills/write-spec/SKILL.md.

Usage: pending-902-facts.py <skill> <group> [--kill NAME | --add NAME]
Prints the names of the facts of GROUP that the section does not state, one
per line (nothing printed: all stated). --kill NAME first deletes every match
of that fact from the section (the mutation control). --add NAME first appends
a contradicting clause to the section (the plant control of the two guards:
empty-ci-negated, old-ci-sentence; #1018). Exit 0 always; exit 2 for a usage
error or a section that cannot be found.

The section is the pending-marker text: from the line that starts with
"Under a `PRD.md` ID heading" up to the line that starts "**Link 2, recorded".
It is read whitespace-normalized and case-insensitively. Facts are regexes on
named facts (AC1-AC3 of #902), not on one wording. They detect that a clause was
deleted, never what a clause says (A91 addendum 2, D1): the validation step is
not read here, it is pinned (test/fixtures/prose-pins-977.py).

Other modes (#977, A91 addendum 2):
  pending-902-facts.py <skill> commands
      the `diff` and `cp` command lines the section states, exactly two lines.
  pending-902-facts.py <CHANGELOG.md> ac5-changelog [--kill NAME]
      the AC5 facts (the group below) on the paragraph of the `## v0.13.0`
      section that holds the refresh steps.
  pending-902-facts.py <file> sweep <skill-refresh|changelog-refresh> [--add NAME]
      the code spans that start with ./ in the whole refresh text (the skill's
      refresh bullet with its sub-bullets, the CHANGELOG refresh paragraph) once
      the pinned validation unit is removed from it, other than
      `./check-traceability.sh .`, one per line: nothing printed means none (AC3).
      A hit refutes; a miss proves only that no such span is there. --add NAME
      first appends a clause to the text outside the unit (the mutation control):
      restore-check adds an unconditional `./check`, third-command adds
      `./check-commit`. Exit 3: no such text, or the unit is not part of it.
Locators (read by prose-pins-977.py through PLACES): skill (SKILL.md: the bullet
that follows the `cp ... chmod +x ...` bullet), step4 and note3 (ARCHITECTURE.md:
the text after **Step 4, now:** and after **Release-note step (3), now:**) and
changelog (CHANGELOG.md: the `## v0.13.0` text from the end of the `cp` command to
the end of the sentence that holds the next `commit`).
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
    # #1018: what the text says about the three states of CI. The script tests
    # -z "${CI:-}": unset and empty are the same state, a non-empty value is not.
    # Presence of the clause and absence of its negation; never the exact wording.
    "a-ci-nonempty": r"non-?empty `?CI`?",
    "a-empty-ci-unset": r"(?<!non-)\bempty `?CI`?[^.]{0,40}\b(counts?|treated|taken|read|handled|same)\b[^.]{0,30}\b(unset|not set)\b",
    "h-empty-ci-not-negated": None,
    "h-old-ci-sentence-gone": None,
    # AC1 existing sentences stay
    "keep-strict-rejects": r"strict checks reject (it|the marker|this marker|a marker) even after coverage exists",
    "keep-qa-deletes": r"QA deletes the marker in the commit that adds the scenarios covering that heading",
    # AC2 (#902) and AC5 (#977): what the refresh text already tells the adopter.
    # The validation step that ends it is pinned by prose-pins-977.py, not read here.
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
            "h-old-sentence-gone", "a-ci-nonempty", "a-empty-ci-unset",
            "h-empty-ci-not-negated", "h-old-ci-sentence-gone"],
    # The three states of CI (#1018 AC1), read by S990 and S994.
    "ci": ["a-ci-rejects", "a-ci-nonempty", "a-empty-ci-unset",
           "h-empty-ci-not-negated", "h-old-ci-sentence-gone"],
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
    if name == "h-empty-ci-not-negated":
        return re.search(r"(?<!non-)\bempty `?CI`?[^.]{0,40}(\bnot\b|\bnever\b|n't)[^.]{0,20}\b(count|treat|unset|same)", text, re.I) is None
    if name == "h-old-ci-sentence-gone":
        return re.search(r"\ba set `?CI`?", text, re.I) is None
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


# --- The units and the refresh texts (#977, A91 addendum 1 and 2) -----------

SCRIPT = "./check-traceability.sh ."
BULLET = re.compile(r"^(\s*)(?:[-*+]|[0-9]+[.)])\s+")
SPAN = re.compile(r"`([^`]*)`")
PLACEHOLDER = re.compile(r"@C([0-9]+)@")
COMMIT = re.compile(r"(?<![-\w])commit(?:s|ted)?\b", re.I)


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
    m = COMMIT.search(masked)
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


PLANTED = {  # the plant controls of the two #1018 guards: a clause added to the section
    "empty-ci-negated": " An empty `CI` does not count as unset.",
    "old-ci-sentence": " A set `CI` environment variable keeps it rejected.",
}

ADDED = {  # the controls of the sweep: a clause added outside the unit
    "restore-check": " ; then run `./check`.",
    "third-command": " ; then run `./check-commit`.",
}


def sweep(text, unit_text, added=""):
    """The code spans that start with ./ in TEXT outside UNIT_TEXT (and ADDED), other than
    the script command, in order, once each. None when the unit is not part of the text."""
    if unit_text not in text:
        return None
    outside = text.replace(unit_text, " ", 1) + added
    out = []
    for span in SPAN.findall(outside):
        span = norm(span)
        if span.startswith("./") and span != SCRIPT and span not in out:
            out.append(span)
    return out


PLACES = {
    "skill": lambda path: skill_unit(path),
    "step4": lambda path: arch_unit(path, "**Step 4, now:**"),
    "note3": lambda path: arch_unit(path, "**Release-note step (3), now:**"),
    "changelog": lambda path: changelog_unit(path),
}


REFRESH = {  # name -> (the refresh text, its validation unit)
    "skill-refresh": (lambda path: skill_refresh(path), lambda path: skill_unit(path)),
    "changelog-refresh": (lambda path: changelog_paragraph(path), lambda path: changelog_unit(path)),
}


def main(argv):
    if len(argv) == 3 and argv[2] == "commands":
        return commands(argv[1])
    if len(argv) < 3:
        sys.stderr.write(__doc__)
        return 2
    if argv[2] == "sweep":
        if len(argv) not in (4, 6) or argv[3] not in REFRESH or (len(argv) == 6 and (
                argv[4] != "--add" or argv[5] not in ADDED)):
            sys.stderr.write(__doc__)
            return 2
        text, unit_text = (get(argv[1]) for get in REFRESH[argv[3]])
        if not text or not unit_text:
            sys.stderr.write("the refresh text or its validation unit (%s) was not found in %s\n" % (argv[3], argv[1]))
            return 3
        hits = sweep(text, unit_text, ADDED[argv[5]] if len(argv) == 6 else "")
        if hits is None:
            sys.stderr.write("the validation unit is not part of the refresh text (%s) in %s\n" % (argv[3], argv[1]))
            return 3
        for hit in hits:
            print(hit)
        return 0
    if argv[2] == "ac5-changelog":
        text = changelog_paragraph(argv[1])
        if text is None:
            sys.stderr.write("the refresh paragraph of the v0.13.0 section was not found\n")
            return 2
    elif argv[2] in GROUPS:
        text = section(argv[1])
    else:
        sys.stderr.write(__doc__)
        return 2
    names = GROUPS[argv[2]]
    if len(argv) == 5 and argv[3] == "--kill":
        if FACTS[argv[4]] is not None:
            text = re.sub(FACTS[argv[4]], " ", text, flags=re.I)
    if len(argv) == 5 and argv[3] == "--add":
        if argv[4] not in PLANTED:
            sys.stderr.write(__doc__)
            return 2
        text += PLANTED[argv[4]]
    for n in names:
        if not present(n, text):
            print(n)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
