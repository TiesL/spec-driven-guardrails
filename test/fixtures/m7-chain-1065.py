#!/usr/bin/env python3
"""Pair-file seam for #1065 (A108 addendum 1, M7): backlog-1065-substitutions.json and its place in the #706 chain.

Usage:
  m7-chain-1065.py check ROOT [PAIRFILE]   print one problem per line (nothing = pass)
  m7-chain-1065.py variant ROOT NAME       print the problems of a mutated copy of the pair file
  m7-chain-1065.py apply ROOT DEST         copy what `check` reads into DEST and put every pair the copy does not
                                           carry yet into its SKILL.md (exit 1 when an old text is not unique)
NAME: second-path | missing-pair | extra-pair | old-reworded | new-reworded | new-byte | swapped | forbidden-token | accepted-reworded
Problem lines start with the name of the check that raised them. Exit 0, except 2 for a usage error.

The pair file holds the twelve literal old/new pairs of the eight edits of M7, all in
skills/role-contracts/SKILL.md ("Temporary role resources"), in the order of the literal blocks of M7 in
ARCHITECTURE.md (the accepted wording, Decision 83): the seam compares each pair with the block it came from, so
a typo in the pair file shows up as a difference from the accepted text and the accepted text is never copied
into this seam. The real SKILL.md must carry every new text exactly once and no old text outside it; until the
Developer writes the accepted text that is the red part. The whole-file freezes of SKILL.md (S725, S626, S659,
S819 and S849) move with the pair: the chain holds #1065 directly before #981. The whole file is the historical
base of the chain, the composed table and then #767's Link 2 pair, the same bytes S725 and S849 expect.

A108 addendum 9 (Decision 77(a), the accepted wording of the three paragraphs under "Decision 77(a), exact rule
text" in ARCHITECTURE.md) adds seven pairs after the twelve, labelled A9a to A9g: three of them carry one accepted
paragraph each, byte for byte (A9e the evidence paragraph in front of "Checks", A9f the move paragraph as the new
"Removal", A9g the receipt paragraph in front of "Order at a child's merge"), the others are the small edits that
those paragraphs make necessary (the stash check, the line form of resource-removed:, steps (2) and (3) of "Cleanup
after the merge"). The seam compares the three paragraphs with the blockquote of ARCHITECTURE.md, never with a copy.
A later pair may rewrite text that an earlier pair wrote (A9c and A9d rewrite two clauses of E6): the file then
carries the earlier new text as the later pairs left it.
"""
import copy
import glob
import json
import os
import re
import runpy
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
PAIRS = "test/fixtures/backlog-1065-substitutions.json"
SK = "skills/role-contracts/SKILL.md"
ARCH = "ARCHITECTURE.md"
CHAIN = "test/fixtures/wip-706-substitutions.py"
CHAIN_JSON = "test/fixtures/wip-706-substitutions.json"
MR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "merge-risk-646.py")  # this seam's own tree, never a copy
M7_LABELS = ["E1", "E2", "E3a", "E3b", "E4", "E5a", "E5b", "E5c", "E5d", "E6", "E7", "E8"]
A9_LABELS = ["A9a", "A9b", "A9c", "A9d", "A9e", "A9f", "A9g"]
LABELS = M7_LABELS + A9_LABELS
ACCEPTED_PAIRS = {"A9e": 0, "A9f": 1, "A9g": 2}   # the pair that carries paragraph 0, 1 or 2 of Decision 77(a)
FORBIDDEN = ("after-merge:", "pipeline-done:", "scope=pipeline", "active:pipeline-open")
FENCE = re.compile(r"^```text\n(.*?)\n```$", re.M | re.S)


def load(root, pairfile=None):
    with open(pairfile or os.path.join(root, PAIRS), encoding="utf-8") as f:
        return json.load(f)


def blocks(root):
    """The literal text blocks of M7, in order: old, new, old, new ... (None when M7 cannot be found)."""
    with open(os.path.join(root, ARCH), encoding="utf-8") as f:
        text = f.read()
    start = text.find("\n#### M7 ")
    end = text.find("\n#### M8 ", start + 1)
    if start < 0 or end < 0:
        return None
    return FENCE.findall(text[start:end])


def accepted(root):
    """The three paragraphs of the blockquote under "Decision 77(a), exact rule text" of ARCHITECTURE.md (A108 addendum 9),
    each as its lines without the quote mark, joined by newlines (None when the blockquote cannot be found)."""
    with open(os.path.join(root, ARCH), encoding="utf-8") as f:
        lines = f.read().split("\n")
    start = next((i for i, line in enumerate(lines) if line.startswith("**Decision 77(a), exact rule text")), None)
    if start is None:
        return None
    paras, cur = [], []
    for line in lines[start + 1:]:
        if line.startswith(">"):
            t = line[2:] if line.startswith("> ") else line[1:]
            if t.strip() == "":
                if cur:
                    paras.append("\n".join(cur))
                    cur = []
            else:
                cur.append(t)
        elif cur or paras:
            break
    if cur:
        paras.append("\n".join(cur))
    return paras


def structure(doc):
    out = []
    c = doc.get("changes", {})
    if set(c) != {SK}:
        out.append("pair-paths: the pair file changes %s, expected exactly [%s]" % (sorted(c), SK))
    elif len(c[SK]) != len(LABELS):
        out.append("pair-count: %s has %d pairs, expected %d" % (SK, len(c[SK]), len(LABELS)))
    return out


def literals(root, doc):
    out = []
    pairs = doc["changes"][SK]
    text = blocks(root)
    if text is None or len(text) != 2 * len(M7_LABELS):
        return ["pair-source: M7 of %s holds %s literal blocks, expected %d"
                % (ARCH, "no" if text is None else len(text), 2 * len(M7_LABELS))]
    for i, label in enumerate(M7_LABELS):
        if pairs[i][0] != text[2 * i]:
            out.append("pair-literal/%s: old differs from the accepted text of M7" % label)
        if pairs[i][1] != text[2 * i + 1]:
            out.append("pair-literal/%s: new differs from the accepted text of M7" % label)
    paras = accepted(root)
    if paras is None or len(paras) != 3:
        return out + ["pair-source: Decision 77(a) of %s holds %s paragraphs of rule text, expected 3"
                      % (ARCH, "no" if paras is None else len(paras))]
    for label, k in sorted(ACCEPTED_PAIRS.items()):
        if paras[k] not in pairs[LABELS.index(label)][1]:
            out.append("pair-literal/%s: new does not carry paragraph %d of the accepted rule text of Decision 77(a) byte for byte"
                       % (label, k + 1))
    return out


def forbidden(doc):
    out = []
    for i, (old, new) in enumerate(doc["changes"][SK]):
        for token in FORBIDDEN:
            if token in new and token not in old:
                out.append("pair-forbidden/%s: the new text names %s" % (LABELS[i], token))
    return out


def registration(root, doc):
    out = []
    try:
        chain = runpy.run_path(os.path.join(root, CHAIN))
    except Exception as e:  # compose() asserts on a prefix it does not know, at load time
        return ["chain-registration: wip-706-substitutions.py does not load (%s: %s)" % (type(e).__name__, e)]
    entries = chain["AMENDMENT_CHAIN"]
    numbers = [n for n, _ in entries]
    if 1065 not in numbers:
        return ["chain-registration: #1065 is not in AMENDMENT_CHAIN (chain: %s)" % numbers]
    i = numbers.index(1065)
    if i == 0 or i + 1 >= len(numbers) or numbers[i - 1] != 1047 or numbers[i + 1] != 981:
        out.append("chain-registration: #1065 must sit directly after #1047 and directly before #981 (chain: %s)"
                   % numbers)
    if entries[i][1] != doc["changes"]:
        out.append("chain-registration: the #1065 entry of AMENDMENT_CHAIN is not the pair file")
    try:
        if chain["TABLE"][SK] != chain["compose"](SK, 981):
            out.append("chain-registration: TABLE of %s is not composed through #981" % SK)
    except (AssertionError, KeyError) as e:
        out.append("chain-registration: compose does not accept the #1065 pairs (%s)" % e)
    return out


def link2():
    """#767's Link 2 pair: S725 and S849 apply it after the shared table. One authority, imported, never copied.

    It is read from the fixture next to this seam, not from the tree under check: that fixture reads the skill
    assets of its own tree at load time, and a copy of SKILL.md carries none of them."""
    mr = runpy.run_path(MR)
    pairs = [p for p in mr["ROLE_CONTRACTS_SUBSTITUTIONS"] if mr["ROLE_CONTRACTS_LINK2"] in p[1]]
    assert len(pairs) == 1, "exactly one Link 2 pair is expected"
    return pairs


def freeze(root):
    """The historical base, the composed table and Link 2 is what the real SKILL.md must be (needs the repository)."""
    if not os.path.exists(os.path.join(root, ".git")):
        return []
    try:
        chain = runpy.run_path(os.path.join(root, CHAIN))
        with open(os.path.join(root, CHAIN_JSON), encoding="utf-8") as f:
            base = json.load(f)["base"]
        before = subprocess.check_output(["git", "-C", root, "show", base + ":" + SK])
        expected = chain["controls"](SK, before)  # apply, restore and one omission at a time; asserts
        for old, new in link2():
            assert expected.count(old) == 1, "the Link 2 source is not unique"
            expected = expected.replace(old, new, 1)
    except AssertionError as e:
        return ["chain-controls: the composed table and Link 2 do not apply to the historical base of SKILL.md (%s)" % e]
    except Exception as e:
        return ["chain-controls: the composed table could not be tried (%s: %s)" % (type(e).__name__, e)]
    with open(os.path.join(root, SK), "rb") as f:
        actual = f.read()
    if actual != expected:
        return ["chain-freeze: SKILL.md is not the historical base plus every sanctioned pair of the #706 chain"]
    return []


def effective(pairs, i):
    """The new text of pair i as the later pairs leave it: a later pair may rewrite a clause that this pair wrote (A9c and A9d
    rewrite two clauses of E6), and a file that carries all the pairs holds the rewritten text, never the first one."""
    new = pairs[i][1]
    for later_old, later_new in pairs[i + 1:]:
        if new.count(later_old) == 1:
            new = new.replace(later_old, later_new, 1)
    return new


def carries(root, doc):
    """The real file carries the pairs: each new text once, no old text outside it."""
    out = []
    with open(os.path.join(root, SK), encoding="utf-8") as f:
        data = f.read()
    pairs = doc["changes"][SK]
    for i, (old, _) in enumerate(pairs):
        new = effective(pairs, i)   # the file carries the text as the later pairs left it
        n = data.count(new)
        if n != 1:
            out.append("file-carries/%s: SKILL.md holds the #1065 text %d times, expected 1" % (LABELS[i], n))
        elif old in data.replace(new, ""):
            out.append("file-carries/%s: SKILL.md still holds the old text outside the new one" % LABELS[i])
    return out


def problems(root, doc, real):
    out = structure(doc)
    if out:
        return out
    out += literals(root, doc)
    out += forbidden(doc)
    if real:
        out += registration(root, doc)
        out += freeze(root)
        out += carries(root, doc)
    return out


def variant(doc, name):
    d = copy.deepcopy(doc)
    c = d["changes"]
    p = c[SK]
    if name == "second-path":
        c["README.md"] = [["x", "y"]]
    elif name == "missing-pair":
        p.pop()
    elif name == "extra-pair":
        p.append(["x", "y"])
    elif name == "old-reworded":
        p[7][0] = p[7][0].replace("needs the maintainer's word", "needs the maintainer's say-so", 1)
    elif name == "new-reworded":
        p[9][1] = p[9][1].replace("alone removes", "only removes", 1)
    elif name == "new-byte":
        p[0][1] = p[0][1] + " "
    elif name == "swapped":
        p[0], p[1] = p[1], p[0]
    elif name == "forbidden-token":
        p[10][1] = p[10][1] + " See `after-merge:` lines."
    elif name == "accepted-reworded":
        k = LABELS.index("A9f")
        p[k][1] = p[k][1].replace("stay kept", "stay put", 1)
    else:
        print("unknown variant " + name, file=sys.stderr)
        sys.exit(2)
    return d


def apply(root, dest):
    """A copy of what `check` reads, with every pair that the copy does not carry yet put into SKILL.md."""
    for rel in [SK, ARCH] + sorted(os.path.relpath(p, root) for p in glob.glob(os.path.join(root, "test/fixtures/*substitutions*"))):
        target = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(root, rel), target)
    doc = load(root)
    path = os.path.join(dest, SK)
    with open(path, encoding="utf-8") as f:
        data = f.read()
    pairs = doc["changes"][SK]
    for i, (old, new) in enumerate(pairs):
        if new in data or effective(pairs, i) in data:
            continue  # a file that carries the pair already (as written, or as the later pairs rewrote it) is left as it is
        if data.count(old) != 1:
            print("apply: the old text of %s occurs %d times in %s, expected 1" % (LABELS[i], data.count(old), SK),
                  file=sys.stderr)
            return 1
        data = data.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(data)
    return 0


def main(a):
    if len(a) in (2, 3) and a[0] == "check":
        root = a[1]
        for p in problems(root, load(root, a[2] if len(a) == 3 else None), True):
            print(p)
    elif len(a) == 3 and a[0] == "variant":
        for p in problems(a[1], variant(load(a[1]), a[2]), False):
            print(p)
    elif len(a) == 3 and a[0] == "apply":
        sys.exit(apply(a[1], a[2]))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
