#!/usr/bin/env python3
"""Pair-file seam for #1065 (Decisions 149 and 156): backlog-1065-substitutions.json and its place in the #706 chain.

Usage:
  m7-chain-1065.py check ROOT [PAIRFILE]   print one problem per line (nothing = pass)
  m7-chain-1065.py variant ROOT NAME       print the problems of a mutated copy of the pair file
  m7-chain-1065.py apply ROOT DEST         copy what `check` reads into DEST and put into its SKILL.md the file that the
                                           chain composes (exit 1 when the composed table does not apply to the base)
NAME: second-path | missing-pair | extra-pair | new-reworded | new-byte | forbidden-token
Problem lines start with the name of the check that raised them. Exit 0, except 2 for a usage error.

The pair file holds one literal old/new pair for skills/role-contracts/SKILL.md. Decision 149 (the maintainer's "149: yes
accept", https://github.com/TiesL/spec-driven-guardrails/pull/1071#issuecomment-7912383823) replaces the whole subsection
"Temporary role resources" by one accepted text. The old text is the subsection as the #706 chain composes it before #1065 (the
text of the base commit); the new text is the file test/fixtures/temporary-role-resources-149.txt byte for byte, so a typo in the
pair file shows up as a difference from the accepted text and the accepted text is never copied into this seam. Decision 156
(the maintainer's "156: 1") changes one invocation of the accepted text, in the oracle and the pair file together: the Report
paragraph runs $SPEC_DRIVEN_GUARDRAILS_DIR/role-resources.sh, not the bare name, so that the path resolves in an adopter
installation (S162). The twelve M7
pairs and the seven addendum 9 pairs that edited the old text are retired: the accepted text shares no clause with them, and a
later pair that holds the whole old subsection cannot follow pairs that rewrite it (the omission control of the chain applies every
pair but one). The real SKILL.md must carry the new text exactly once and no old text outside it; until the Developer writes the
accepted text that is the red part. The whole-file freezes of SKILL.md (S725, S626, S659, S819 and S849) move with the pair: the
chain lists #1065 once, as the pair file, before #981's link (which stays last), with no entry between them that carries a pair
for SKILL.md (A108 addendum 10 amendment 2, Decision 177: the place is a property, and no neighbour is named). The whole file is
the historical base of the chain, the composed table and then #767's
Link 2 pair, the same bytes S725 and S849 expect; `apply` writes exactly that file into the copy it makes.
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
ORACLE = "test/fixtures/temporary-role-resources-149.txt"
SK = "skills/role-contracts/SKILL.md"
CHAIN = "test/fixtures/wip-706-substitutions.py"
CHAIN_JSON = "test/fixtures/wip-706-substitutions.json"
MR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "merge-risk-646.py")  # this seam's own tree, never a copy
LABELS = ["D149"]
HEADING = "### Temporary role resources\n"
FORBIDDEN = ("after-merge:", "pipeline-done:", "scope=pipeline", "active:pipeline-open")


def load(root, pairfile=None):
    with open(pairfile or os.path.join(root, PAIRS), encoding="utf-8") as f:
        return json.load(f)


def accepted(root):
    """The accepted text of Decision 149: the whole subsection, its heading first, without the final newline of the file
    (None when the file cannot be found)."""
    path = os.path.join(root, ORACLE)
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8", newline="") as f:
        text = f.read()
    return text[:-1] if text.endswith("\n") else text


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
    old, new = doc["changes"][SK][0]
    text = accepted(root)
    if text is None or not text.startswith(HEADING):
        return ["pair-source: %s holds no accepted text of Decision 149 (it must start with its heading)" % ORACLE]
    if new != text:
        out.append("pair-literal/D149: new differs from the accepted text of Decision 149 byte for byte")
    if not old.startswith(HEADING) or re.search(r"^#{1,3} ", old.split("\n", 1)[1], re.M):
        out.append("pair-literal/D149: old is not one whole subsection (it must start at its heading and hold no other)")
    return out


def forbidden(doc):
    out = []
    old, new = doc["changes"][SK][0]
    for token in FORBIDDEN:
        if token in new and token not in old:
            out.append("pair-forbidden/D149: the new text names %s" % token)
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
    # The place is a property (A108 addendum 10 amendment 2, rule C1(c), Decision 177), never adjacency: #1065 is listed once,
    # before #981's link, with no entry between them that carries a pair for SKILL.md. No neighbour is named, because only
    # one link can stand directly before #981 (#1052's S1189 holds that slot in the chain as merged).
    if numbers.count(1065) != 1:
        out.append("chain-registration: #1065 is listed %d times in AMENDMENT_CHAIN, expected once (chain: %s)"
                   % (numbers.count(1065), numbers))
    i = numbers.index(1065)
    j = numbers.index(981) if 981 in numbers else None
    if j is None or j < i:
        out.append("chain-registration: #1065 must be listed before #981 (chain: %s)" % numbers)
    else:
        for n, amendments in entries[i + 1:j]:
            if amendments.get(SK):
                out.append("chain-registration: the entry of #%s between #1065 and #981 carries a pair for %s (chain: %s)"
                           % (n, SK, numbers))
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


def chain_expected(root):
    """The historical base, the composed table and Link 2: the bytes SKILL.md must be (needs the repository's objects).
    Raises AssertionError when a pair of the table or Link 2 does not apply exactly once."""
    chain = runpy.run_path(os.path.join(root, CHAIN))
    with open(os.path.join(root, CHAIN_JSON), encoding="utf-8") as f:
        base = json.load(f)["base"]
    before = subprocess.check_output(["git", "-C", root, "show", base + ":" + SK])
    expected = chain["controls"](SK, before)  # apply, restore and one omission at a time; asserts
    for old, new in link2():
        assert expected.count(old) == 1, "the Link 2 source is not unique"
        expected = expected.replace(old, new, 1)
    return expected


def freeze(root):
    """The historical base, the composed table and Link 2 is what the real SKILL.md must be (needs the repository)."""
    if not os.path.exists(os.path.join(root, ".git")):
        return []
    try:
        expected = chain_expected(root)
    except AssertionError as e:
        return ["chain-controls: the composed table and Link 2 do not apply to the historical base of SKILL.md (%s)" % e]
    except Exception as e:
        return ["chain-controls: the composed table could not be tried (%s: %s)" % (type(e).__name__, e)]
    with open(os.path.join(root, SK), "rb") as f:
        actual = f.read()
    if actual != expected:
        return ["chain-freeze: SKILL.md is not the historical base plus every sanctioned pair of the #706 chain"]
    return []


def carries(root, doc):
    """The real file carries the pair: the new text once, no old text outside it."""
    out = []
    with open(os.path.join(root, SK), encoding="utf-8") as f:
        data = f.read()
    old, new = doc["changes"][SK][0]
    n = data.count(new)
    if n != 1:
        out.append("file-carries/D149: SKILL.md holds the #1065 text %d times, expected 1" % n)
    elif old in data.replace(new, ""):
        out.append("file-carries/D149: SKILL.md still holds the old text outside the new one")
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
    elif name == "new-reworded":
        p[0][1] = p[0][1].replace("They stay in place.", "They stay put.", 1)
    elif name == "new-byte":
        p[0][1] = p[0][1] + " "
    elif name == "forbidden-token":
        p[0][1] = p[0][1] + " See `after-merge:` lines."
    else:
        print("unknown variant " + name, file=sys.stderr)
        sys.exit(2)
    return d


def apply(root, dest):
    """A copy of what `check` reads, with the SKILL.md that the chain composes: the file the Developer must produce."""
    for rel in [SK, ORACLE] + sorted(os.path.relpath(p, root) for p in glob.glob(os.path.join(root, "test/fixtures/*substitutions*"))):
        target = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copyfile(os.path.join(root, rel), target)
    try:
        expected = chain_expected(root)
    except AssertionError as e:
        print("apply: the composed table and Link 2 do not apply to the historical base of %s (%s)" % (SK, e), file=sys.stderr)
        return 1
    with open(os.path.join(dest, SK), "wb") as f:
        f.write(expected)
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
