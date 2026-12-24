#!/usr/bin/env python3
"""Pair-file seam for #1076: backlog-1076-substitutions.json and its place in the #706 chain (A119 addendum 1 E13).

Usage:
  d180-chain-1076.py check ROOT [PAIRFILE]   print one problem per line (nothing = pass)
  d180-chain-1076.py variant ROOT NAME       print the problems of a mutated copy of the pair file
NAME: extra-pair | second-path | qa-pair-dropped | a12-pair-dropped | or11-new-changed | qa-new-changed |
      dev-old-changed | a12-new-changed | pairs-swapped | a12-anchor-widened
Problem lines start with the name of the check that raised them.

The pair file holds four literal count-1 pairs: OR11's two words (ORCHESTRATOR.md, one) and the two A4
clauses and the A12 sentence (SKILL.md, three), written out here from E13's JSON (never read from the pair
file or the candidate). It is `json.dumps(..., indent=2)` plus one LF, the format of its neighbours. The
chain lists #1076 once, as the pair file, before #1065 and so before #981, which stays last, with no entry
that carries a SKILL.md pair between #1065 and #981 (A119 addendum 3 part 2: a property, no neighbour named);
`compose`'s prefix tuple is not extended (S1050 plants on its anchors); the QA and Developer anchors fold into
the #684 and #706-base pairs of the composed table and the OR11 and A12 anchors enter as pairs of their own.
Exit 0, except 2 for a usage error.
"""
import copy
import json
import os
import runpy
import sys

sys.dont_write_bytecode = True
PAIRS = "test/fixtures/backlog-1076-substitutions.json"
CHAIN = "test/fixtures/wip-706-substitutions.py"
OR = "skills/role-contracts/ORCHESTRATOR.md"
SK = "skills/role-contracts/SKILL.md"
CLAUSE = "and the integration branch merged into the shared WIP branch, as the profile permits"

# E13 item 3, in file order: the pairs the file must hold, written out here
WANT = {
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
NAMES = {OR: ["or11"], SK: ["qa-a4", "dev-a4", "a12"]}
CHANGES = {OR: 1, SK: 3}
# the composed table adds one pair for OR11 and one for A12; the QA and Developer clauses fold into earlier pairs
ADDED = {OR: [WANT[OR][0]], SK: [WANT[SK][2]]}
FOLDED = {OR: 0, SK: 2}
COMPOSE_TUPLE = "assert through in (684, 698, 807, 832, 695, 735, 699, 953, 988, 762, 981) + (1065,), "


def load(root, pairfile=None):
    path = pairfile or os.path.join(root, PAIRS)
    with open(path, encoding="utf-8") as f:
        text = f.read()
    return json.loads(text), text


def structure(doc):
    out = []
    c = doc.get("changes", {})
    if set(c) != set(CHANGES):
        out.append("pair-paths: the pair file changes %s, expected exactly %s" % (sorted(c), sorted(CHANGES)))
    for path, n in CHANGES.items():
        if path in c and len(c[path]) != n:
            out.append("pair-count: %s has %d pairs, expected %d" % (path, len(c[path]), n))
    return out


def literals(doc):
    out = []
    c = doc["changes"]
    for path, pairs in WANT.items():
        for i, (old, new) in enumerate(pairs):
            name = NAMES[path][i]
            if [old, new] != list(c[path][i]):
                if c[path][i][0] != old:
                    out.append("pair-literal/%s: old differs from E13's anchor" % name)
                if c[path][i][1] != new:
                    out.append("pair-literal/%s: new differs from E14's bytes" % name)
    return out


def fmt(doc, text):
    if text != json.dumps(doc, indent=2) + "\n":
        return ["pair-format: the file is not json.dumps(..., indent=2) plus one LF"]
    return []


def registration(root, doc):
    out = []
    path = os.path.join(root, CHAIN)
    try:
        g = runpy.run_path(path)
    except Exception as e:  # compose() asserts on a prefix it does not know, at load time
        return ["chain-registration: wip-706-substitutions.py does not load (%s: %s)" % (type(e).__name__, e)]
    chain = g["AMENDMENT_CHAIN"]
    nums = [n for n, _ in chain]
    # The place is a property (A119 addendum 3 part 2; rule C1 of A108 addendum 10 amendment 2), never adjacency: #1076 is
    # listed once, as the pair file, before #1065 and so before #981, which stays last, and no entry between #1065 and #981
    # carries a pair for SKILL.md. No neighbour is named, because only one link can stand directly before #981.
    if nums.count(1076) == 1 and nums.count(1065) == 1 and nums.count(981) == 1:
        at76, at65, at981 = nums.index(1076), nums.index(1065), nums.index(981)
        if not at76 < at65:
            out.append("chain-registration: #1076 must be listed before #1065 (chain: %s)" % (nums,))
        if at981 != len(nums) - 1:
            out.append("chain-registration: #981 must stay last in AMENDMENT_CHAIN (chain: %s)" % (nums,))
        if at65 < at981:
            for n, amendments in chain[at65 + 1:at981]:
                if amendments.get(SK):
                    out.append("chain-registration: the entry of #%s between #1065 and #981 carries a pair for %s (chain: %s)"
                               % (n, SK, nums))
    else:
        out.append("chain-registration: AMENDMENT_CHAIN must list #1076, #1065 and #981 once each (chain: %s)" % (nums,))
    entries = [a for n, a in chain if n == 1076]
    if len(entries) != 1:
        out.append("chain-registration: AMENDMENT_CHAIN holds %d #1076 entries, expected 1" % len(entries))
    elif entries[0] != doc["changes"]:
        out.append("chain-registration: the #1076 entry of AMENDMENT_CHAIN is not the pair file")
    if g.get("AMENDMENTS_1076") != doc["changes"]:
        out.append("chain-registration: AMENDMENTS_1076 is not the pair file")
    with open(path, encoding="utf-8") as f:
        src = f.read()
    if COMPOSE_TUPLE not in src:
        out.append("chain-registration/compose-tuple: compose's prefix tuple is not the one of #981 and #1065 (E13 item 2: leave it alone)")
    compose = g["compose"]
    try:
        compose(SK, 1076)
        out.append("chain-registration/compose-tuple: compose accepts a #1076 prefix, so its tuple was extended")
    except AssertionError:
        pass
    try:
        for p in (OR, SK):
            if g["TABLE"].get(p) != compose(p, 981):
                out.append("chain-registration: TABLE of %s is not composed through #981" % p)
        # what the link does to the composed table: pairs added, and earlier pairs that took a clause in
        for p in (OR, SK):
            with_ = compose(p, 981)
            compose.__globals__["AMENDMENT_CHAIN"] = tuple(x for x in chain if x[0] != 1076)
            try:
                without = compose(p, 981)
            finally:
                compose.__globals__["AMENDMENT_CHAIN"] = chain
            if len(with_) != len(without) + len(ADDED[p]):
                out.append("chain-effect: %s has %d composed pairs with #1076 and %d without, expected %d more"
                           % (p, len(with_), len(without), len(ADDED[p])))
                continue
            for pair in ADDED[p]:
                if [list(x) for x in with_].count(list(pair)) != 1:
                    out.append("chain-effect: %s lacks the pair of its own: %s" % (p, pair[0][:50]))
            # #1076 registers before #1065 and #1052 (A119 addendum 3 part 2), so the pairs of its own stand before theirs in the
            # composed table: leave them out by value, then compare the rest with the table without #1076 position by position.
            own = [list(x) for x in ADDED[p]]
            rest = [x for x in with_ if list(x) not in own]
            if len(rest) != len(without):
                continue  # a pair of its own is missing or doubled: reported above
            changed = [i for i in range(len(without)) if rest[i] != without[i]]
            if len(changed) != FOLDED[p]:
                out.append("chain-effect: %s has %d earlier pairs that took #1076 text in, expected %d" % (p, len(changed), FOLDED[p]))
            for i in changed:
                if rest[i][0] != without[i][0] or rest[i][1].count(CLAUSE) != 1 or without[i][1].count(CLAUSE) != 0:
                    out.append("chain-effect: %s pair %d did not fold the clause into its new side" % (p, i + 1))
    except AssertionError as e:
        out.append("chain-registration: compose does not accept the #1076 pairs (%s)" % e)
    return out


def carries(root, doc):
    """The real files carry the wordings once and the replaced text nowhere."""
    out = []
    for path, pairs in WANT.items():
        with open(os.path.join(root, path), encoding="utf-8") as f:
            data = f.read()
        for i, (old, new) in enumerate(pairs):
            n = data.count(new)
            if n != 1:
                out.append("file-carries: %s holds the #1076 text %d times, expected 1: %s" % (path, n, new.splitlines()[0][:70]))
            if not new.startswith(old) and old in data:
                out.append("file-carries: %s still holds the replaced text: %s" % (path, old[:60]))
    return out


def problems(root, doc, text, real):
    out = structure(doc)
    if out:
        return out
    out += literals(doc)
    if real:
        out += fmt(doc, text)
        out += registration(root, doc)
        out += carries(root, doc)
    return out


def variant(doc, name):
    d = copy.deepcopy(doc)
    c = d["changes"]
    if name == "extra-pair":
        c[SK].append(["x", "y"])
    elif name == "second-path":
        c["README.md"] = [["x", "y"]]
    elif name == "qa-pair-dropped":
        del c[SK][0]
    elif name == "a12-pair-dropped":
        del c[SK][2]
    elif name == "or11-new-changed":
        c[OR][0][1] = "Dispatched roles never merge a pull request."
    elif name == "qa-new-changed":
        c[SK][0][1] = c[SK][0][1].replace("as the profile permits", "as the profile allows", 1)
    elif name == "dev-old-changed":
        c[SK][1][0] = "as the vehicle for the other three"
    elif name == "a12-new-changed":
        c[SK][2][1] = c[SK][2][1].replace("git merge --abort", "git merge --quit", 1)
    elif name == "pairs-swapped":
        c[SK][0], c[SK][1] = c[SK][1], c[SK][0]
    elif name == "a12-anchor-widened":
        c[SK][2][0] = "an ambiguity nothing in scope can settle."
    else:
        print("unknown variant " + name, file=sys.stderr)
        sys.exit(2)
    return d


def main(a):
    if len(a) in (2, 3) and a[0] == "check":
        root = a[1]
        doc, text = load(root, a[2] if len(a) == 3 else None)
        for p in problems(root, doc, text, True):
            print(p)
    elif len(a) == 3 and a[0] == "variant":
        doc, text = load(a[1])
        for p in problems(a[1], variant(doc, a[2]), text, False):
            print(p)
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
