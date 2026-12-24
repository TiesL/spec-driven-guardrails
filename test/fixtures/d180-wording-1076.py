#!/usr/bin/env python3
"""Text pins for D180's three contract wordings (#1076, AC13-AC15; A119 addendum 1 E14).

Usage:
  d180-wording-1076.py check TREE        print one problem per line (nothing = pass)
  d180-wording-1076.py build GITROOT OUT write the satisfiable tree: the three files at the base
                                         commit with E14's four edits applied (the positive control)

The three files are skills/role-contracts/ORCHESTRATOR.md, SKILL.md and orchestrator-rules.tsv.
The edits are written out here (copied from E14 and E13's JSON, never read from the pair file or
from the candidate), so this seam trusts neither the pair file of S1215 nor the whole-file freezes
of S849 and S725. Problem lines start with the name of the check that raised them. A test fixture,
not a test: run with python3 -I. Exit 0, except 2 for a usage error.
"""
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
OR = "skills/role-contracts/ORCHESTRATOR.md"
SK = "skills/role-contracts/SKILL.md"
TSV = "skills/role-contracts/orchestrator-rules.tsv"
BASE = "0627a25f1190cf88d75898d486c8225030a5fd31"   # the base of #1076: main when A119 was written

CLAUSE = "and the integration branch merged into the shared WIP branch, as the profile permits"

# E14 items 1-4: (old, new) at the base, each occurring once
EDITS = {
    OR: [("Dispatched roles never merge.", "Dispatched roles never merge a PR.")],
    SK: [
        ("equivalent) and its own report;",
         "equivalent) and its own report, " + CLAUSE + ";"),
        ("as the vehicle for the other three.",
         "as the vehicle for the other three; " + CLAUSE + "."),
        ("nothing in scope can settle.",
         "nothing in scope can settle.\nA base merge that stops on a conflict stays in progress for the owning role to finish; no role\n"
         "is given `git merge --abort`."),
    ],
}

OR11_PREFIX = ("- OR11 Dispatched roles never merge a PR. Merge into `main` only with human's approval for that PR, "
               "given after work or in advance (unless project answers `process-advance-merge-approval` no).")
OR11_KEEPS = ["#511", "`merge-risk-panel`", "`release-branch-workflow` skill (WORKFLOW.md says when)."]
TSV_OR11_HEAD = "OR11\tmerge-into-main-gate\tjudgment\t1\t"
TSV_OR11_COVERED = ("S207,S311,S333,OB9,OB10,OB11,OB64,OB65,OB66,OB67,OB68,OB69,OB70,OB71,OB72").split(",")

QA_A4 = ("equivalent) and its own report, " + CLAUSE + ";\nno application code. QA commits its scenario entries together")
DEV_A4 = ("as the vehicle for the other three; " + CLAUSE + ". The Developer promotes a completed segment")
SHARED_NEVER = ("Never merge into\n`main`, release, force-push, or run a destructive git operation \u2014 that stays human-only (A2).\n"
                "Merging a work-item PR into a release branch follows the `release-branch-workflow` skill; in\n"
                "the five-role pipeline the orchestrating session does that, never a dispatched role.")
A12_BASE = ("**On a halt mid-task, save the attempted diff as a patch artifact before reverting** (A12,\n"
            "added 2026-09-29) \u2014 never committed or pushed, alongside the work item's own tracking\n"
            "artifact, so a human or resumed session can find and act on it. Covers the halted path A11\n"
            "doesn't: an unresolved dispute, a blocked gate, or an ambiguity nothing in scope can settle.")
A12_SENT = ("A base merge that stops on a conflict stays in progress for the owning role to finish; no role\n"
            "is given `git merge --abort`.")
A12_NEXT = "**A design defect, spec/scenario conflict or wrong QA test stops the affected change until the"
A12_FRAGMENTS = ["base merge", "in progress", "owning role", "git merge --abort"]
ROLE_HEADINGS = {"Product": "## Product", "Architect": "## Architect", "QA": "## QA", "Developer": "## Developer",
                 "Reviewer": "## Reviewer / Lead Developer"}


def read(tree, rel):
    try:
        with open(os.path.join(tree, rel), encoding="utf-8") as f:
            return f.read()
    except OSError as e:
        return None


def section(text, heading):
    """The text of one `## heading` section, up to the next `## ` heading."""
    m = re.search(r"^" + re.escape(heading) + r"$", text, re.M)
    if not m:
        return None
    n = re.search(r"^## ", text[m.end():], re.M)
    return text[m.start():m.end() + (n.start() if n else len(text) - m.end())]


def a4(sec):
    m = re.search(r"\*\*Write/action scope \(A4\):\*\*.*?(?=\n\n)", sec or "", re.S)
    return m.group(0) if m else None


def problems(tree):
    out = []
    orch, sk, tsv = read(tree, OR), read(tree, SK), read(tree, TSV)
    for rel, data in ((OR, orch), (SK, sk), (TSV, tsv)):
        if data is None:
            out.append("file-missing: %s is not readable" % rel)
    if None in (orch, sk, tsv):
        return out
    # AC13: OR11 first sentence, the rest of the line, the S207 and S333 phrase pins, the inventory row
    lines = [l for l in orch.split("\n") if l.startswith("- OR11 ")]
    if len(lines) != 1:
        out.append("or11/one-line: %d lines start with '- OR11 ', expected 1" % len(lines))
    else:
        if not lines[0].startswith(OR11_PREFIX):
            out.append("or11/first-sentence: the OR11 line does not start with the D180 sentence and the unchanged rest: %r" % lines[0][:130])
        for keep in OR11_KEEPS:
            if keep not in lines[0]:
                out.append("or11/rest-of-line: the OR11 line lost %r" % keep)
    if "Dispatched roles never merge." in orch:
        out.append("or11/old-sentence: ORCHESTRATOR.md still holds 'Dispatched roles never merge.'")
    if orch.count("never merge a PR") != 1:
        out.append("or11/one-new-sentence: 'never merge a PR' occurs %d times, expected 1" % orch.count("never merge a PR"))
    if "Dispatched roles never merge" not in orch:
        out.append("or11/s333-phrase: the S333 phrase 'Dispatched roles never merge' is gone")
    if not re.search(r"never merge([^a-z]|$)", orch, re.M):
        out.append("or11/s207-regex: S207's 'never merge([^a-z]|$)' no longer matches ORCHESTRATOR.md")
    if "git merge --abort" in orch:
        out.append("or11/no-abort: ORCHESTRATOR.md names git merge --abort; only the A12 sentence does")
    rows = [r for r in tsv.split("\n") if r.startswith("OR11\t")]
    if len(rows) != 1 or not rows[0].startswith(TSV_OR11_HEAD):
        out.append("tsv/or11-row: the OR11 row does not keep id, name, tier and part: %r" % (rows[:1],))
    else:
        got = rows[0][len(TSV_OR11_HEAD):].split(",")
        lost = [t for t in TSV_OR11_COVERED if t not in got]
        if lost:
            out.append("tsv/or11-covered-by: the OR11 row lost covered_by entries %s" % ",".join(lost))
    # AC14: the two A4 clauses, only in QA's and the Developer's scope
    if sk.count(CLAUSE) != 2:
        out.append("skill/clause-count: the clause occurs %d times in SKILL.md, expected 2" % sk.count(CLAUSE))
    for role, literal, name in (("QA", QA_A4, "qa-a4"), ("Developer", DEV_A4, "dev-a4")):
        p = a4(section(sk, ROLE_HEADINGS[role]))
        if p is None:
            out.append("skill/%s: the %s section holds no Write/action scope (A4) paragraph" % (name, role))
        elif p.count(literal) != 1 or p.count(CLAUSE) != 1:
            out.append("skill/%s: the %s A4 paragraph does not carry E14's clause, once, at its place" % (name, role))
    for role in ("Product", "Architect", "Reviewer"):
        p = a4(section(sk, ROLE_HEADINGS[role]))
        if p is None:
            out.append("skill/scope-other-roles: the %s section holds no Write/action scope (A4) paragraph" % role)
        elif CLAUSE in p:
            out.append("skill/scope-other-roles: the %s A4 paragraph carries the base-merge clause (D180: Developer and QA only)" % role)
    shared = section(sk, "## Shared, across all five roles") or ""
    if CLAUSE in shared:
        out.append("skill/scope-other-roles: the Shared section carries the base-merge clause")
    for role, head in ROLE_HEADINGS.items():
        sec = section(sk, head) or ""
        for m in re.finditer(r"\*\*Evidence / gates it produces:\*\*.*?(?=\n\n)", sec, re.S):
            if CLAUSE in m.group(0):
                out.append("skill/scope-other-roles: the %s evidence line carries the base-merge clause" % role)
    if sk.count(SHARED_NEVER) != 1:
        out.append("skill/shared-sentence: the shared 'Never merge into main, release, force-push ...' sentence and the release-branch paragraph that follows it are not unchanged")
    # AC15: the A12 sentence, once, after the paragraph's last line with no blank line, and the A28 paragraph after it
    block = A12_BASE + "\n" + A12_SENT + "\n\n" + A12_NEXT
    if sk.count(block) != 1:
        out.append("skill/a12-block: the A12 paragraph is not its base text plus E14 item 4's two lines with no blank line, followed by the A28 paragraph")
    if sk.count("git merge --abort") != 1:
        out.append("skill/abort-count: 'git merge --abort' occurs %d times in SKILL.md, expected 1 (the A12 sentence)" % sk.count("git merge --abort"))
    m = re.search(r"\*\*On a halt mid-task.*?(?=\n\n)", sk, re.S)
    if not m:
        out.append("skill/a12-paragraph: the A12 paragraph was not found")
    else:
        for frag in A12_FRAGMENTS:
            if frag not in m.group(0):
                out.append("skill/a12-fragment: the A12 paragraph lacks the fragment %r" % frag)
        if m.group(0) != A12_BASE + "\n" + A12_SENT:
            out.append("skill/a12-paragraph: the A12 paragraph is not exactly its base text plus the one new sentence")
    # The A28 paragraph only: "byte-identical at detection" also stands in the Developer's section, so the whole file holds it twice.
    m28 = re.search(re.escape(A12_NEXT) + r".*?(?=\n\n)", sk, re.S)
    flat = re.sub(r"\s+", " ", m28.group(0)) if m28 else ""
    if not m28:
        out.append("skill/a28: the A28 paragraph was not found")
    for phrase in ("byte-identical at detection", "Disclosure does not authorize an oracle edit"):
        if m28 and flat.count(phrase) != 1:
            out.append("skill/a28: the A28 paragraph no longer holds %r exactly once" % phrase)
    return out


def git_show(root, rel):
    return subprocess.check_output(["git", "-C", root, "show", BASE + ":" + rel]).decode("utf-8")


def build(root, dest):
    subprocess.check_call(["git", "-C", root, "merge-base", "--is-ancestor", BASE, "HEAD"])
    for rel in (OR, SK, TSV):
        data = git_show(root, rel)
        for old, new in EDITS.get(rel, []):
            assert data.count(old) == 1, "base text: %r occurs %d times" % (old[:40], data.count(old))
            data = data.replace(old, new, 1)
        path = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            f.write(data)


def main(a):
    if len(a) == 2 and a[0] == "check":
        for p in problems(a[1]):
            print(p)
    elif len(a) == 3 and a[0] == "build":
        build(a[1], a[2])
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
