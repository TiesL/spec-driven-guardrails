#!/usr/bin/env python3
"""Text seam for #902: the pending-marker text of skills/write-spec/SKILL.md.

Usage: pending-902-facts.py <skill> <group> [--kill NAME]
Prints the names of the facts of GROUP that the section does not state, one
per line (nothing printed: all stated). --kill NAME first deletes every match
of that fact from the section (the mutation control). Exit 0 always; exit 2
for a usage error or a section that cannot be found.

The section is the pending-marker text: from the line that starts with
"Under a `PRD.md` ID heading" up to the line that starts "**Link 2, recorded".
It is read whitespace-normalized and case-insensitively. Facts are regexes on
named facts (AC1-AC3 of #902), not on one wording.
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
    # AC2
    "r-diff-step": F(DIFF),
    "r-cp-step": F(CP),
    "r-check-step": r"`\./check`|run \./check",
    "r-header-pointer": r"header",
    "r-discards-local-edits": r"discard\w*[^.]{0,30}local edits",
    "r-can-turn-red": r"(green|pass)[^.]{0,80}\bred\b|can (fail|be red|turn red)",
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
    "ac2": ["r-diff-step", "r-cp-step", "r-check-step", "r-header-pointer",
            "r-discards-local-edits", "r-can-turn-red", "r-guardrails-defined"],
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


def main(argv):
    if len(argv) == 3 and argv[2] == "commands":
        return commands(argv[1])
    if len(argv) < 3:
        sys.stderr.write(__doc__)
        return 2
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
