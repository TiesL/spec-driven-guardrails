#!/usr/bin/env python3
"""Pair-file seam for #981: backlog-981-substitutions.json and its place in the #706 chain.

Usage:
  d6-chain-981.py check ROOT [PAIRFILE]   print one problem per line (nothing = pass)
  d6-chain-981.py variant ROOT NAME       print the problems of a mutated copy of the pair file
NAME: two-pairs | second-path | flag-twice | or46-no-condition | or48-no-exception |
      tsv-unknown-ob | scenario-no-ob106 | wording-drift | shared-old-changed
Problem lines start with the name of the check that raised them.

The pair file holds, as literal count-1 pairs: the Shared D6 sentence (SKILL.md, one), OR46(e)
and OR48(2) (ORCHESTRATOR.md, two), the covered_by cells of OR46 and OR48 (orchestrator-rules.tsv,
two) and the new scenario section and Intended-changes items (orchestrator-scenarios.md, two).
The three sentences are the Architect's proposals: a changed wording changes only their `new`
in the pair file and in d6-texts-981.py's SAMPLE (two places on purpose: neither trusts the
other) and nothing in this seam. Exit 0, except 2 for a usage error.
"""
import copy
import importlib.util
import json
import os
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
PAIRS = "test/fixtures/backlog-981-substitutions.json"
SK = "skills/role-contracts/SKILL.md"
OR = "skills/role-contracts/ORCHESTRATOR.md"
TSV = "skills/role-contracts/orchestrator-rules.tsv"
SC = "test/behavior/orchestrator-scenarios.md"
CHANGES = {SK: 1, OR: 2, TSV: 2, SC: 2}
SECTION = "## Promotion check by project state (#981)\n"

spec = importlib.util.spec_from_file_location("d6texts", os.path.join(HERE, "d6-texts-981.py"))
texts = importlib.util.module_from_spec(spec)
spec.loader.exec_module(texts)
SAMPLE = texts.SAMPLE

# The sentences of release head 0ff5ba2: the old side of each pair, written out here.
OLD = {
    "shared": ("D6 requires a clean exact committed head, `./check --no-tests`, every affected case named in "
               "the brief, and current OR48(1) behavior evidence."),
    "or46": ("D6: clean exact committed head; `./check --no-tests` and every affected check in brief exit 0; "
             "OR48(1) behavior evidence current for that commit; log full SHA, exact commands/results."),
    "or48": "Full `./check` at most once before PR opens, never per commit (CI runs it).",
}


def load(root, pairfile=None):
    with open(pairfile or os.path.join(root, PAIRS), encoding="utf-8") as f:
        return json.load(f)


def scan(root, doc):
    """Put the pair file's three sentences into a copy of the real tree and run the scan."""
    out = []
    tmp = tempfile.mkdtemp(prefix="d6chain981-")
    try:
        for rel in (texts.POLICY, texts.SHARED, texts.ORCH):
            os.makedirs(os.path.join(tmp, os.path.dirname(rel)), exist_ok=True)
            shutil.copyfile(os.path.join(root, rel), os.path.join(tmp, rel))
        c = doc["changes"]
        for unit, rel, idx in (("shared", SK, 0), ("or46", OR, 0), ("or48", OR, 1)):
            try:
                new = c[rel][idx][1]
            except (KeyError, IndexError):
                out.append("pair-scan/%s: the pair is missing" % unit)
                continue
            r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "d6-texts-981.py"), "put", tmp, unit, new],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True)
            if r.returncode != 0:
                out.append("pair-scan/%s: the sentence cannot be put into the tree: %s" % (unit, r.stderr.strip()))
        if out:
            return out
        for group in ("states", "phrase", "flag", "limit"):
            r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "d6-texts-981.py"), "check", group, tmp],
                               stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True)
            for line in r.stdout.splitlines():
                out.append("pair-scan/%s: %s" % (group, line))
    finally:
        shutil.rmtree(tmp)
    return out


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
    # the sentences: old and new are written out here, never read from the pair file
    want = [(SK, 0, OLD["shared"], SAMPLE["shared"], "shared"), (OR, 0, OLD["or46"], SAMPLE["or46"], "or46"),
            (OR, 1, OLD["or48"], SAMPLE["or48"], "or48")]
    for path, i, old, new, name in want:
        if c[path][i][0] != old:
            out.append("pair-literal/%s: old differs from the sentence of release head 0ff5ba2" % name)
        if c[path][i][1] != new:
            out.append("pair-literal/%s: new differs from this seam's copy of the proposed sentence" % name)
    # the rules table: the old side is the row at the base, the new side adds the OB IDs
    for i, (rid, add) in enumerate((("OR46", ",OB105,OB106"), ("OR48", ",OB105"))):
        old, new = c[TSV][i]
        if not old.startswith(rid + "\t") or "\n" in old or new != old + add:
            out.append("pair-tsv: the %s row pair must append %s to the covered_by cell" % (rid, add))
    # the scenario file: the section before Intended changes, then the two items after OB104
    old, new = c[SC][0]
    # The heading is the old side without its newline: the #832 pair already folded into the #706 pair
    # ends on the heading text, so only an old side inside that text enters the one chain pair (S725).
    if old != "## Intended changes" or not new.startswith(SECTION) or not new.endswith("## Intended changes"):
        out.append("pair-scenarios: the section pair must insert the #981 section before Intended changes")
    elif new.count("\n### OB105 \u00b7 OR46, OR48\n") != 1 or new.count("\n### OB106 \u00b7 OR46\n") != 1 \
            or new.count("\n### OB") != 2:
        out.append("pair-scenarios: the section must hold exactly OB105 (OR46, OR48) and OB106 (OR46)")
    old, new = c[SC][1]
    if not old.startswith("- OB104 (OR41):") or not new.startswith(old) or \
            new[len(old):].count("\n- OB") != 2 or "- OB105 (OR46, OR48):" not in new or "- OB106 (OR46):" not in new:
        out.append("pair-scenarios: the items pair must append OB105 and OB106 after OB104")
    return out


def registration(root, doc):
    out = []
    import runpy
    try:
        chain = runpy.run_path(os.path.join(root, "test/fixtures/wip-706-substitutions.py"))
    except Exception as e:  # compose() asserts on a prefix it does not know, at load time
        return ["chain-registration: wip-706-substitutions.py does not load (%s: %s)" % (type(e).__name__, e)]
    last = chain["AMENDMENT_CHAIN"][-1]
    if last[0] != 981:
        out.append("chain-registration: the last entry of AMENDMENT_CHAIN is #%s, expected #981" % last[0])
    elif last[1] != doc["changes"]:
        out.append("chain-registration: the #981 entry of AMENDMENT_CHAIN is not the pair file")
    try:
        for path in CHANGES:
            if chain["TABLE"][path] != chain["compose"](path, 981):
                out.append("chain-registration: TABLE of %s is not composed through #981" % path)
    except (AssertionError, KeyError) as e:
        out.append("chain-registration: compose does not accept #981 (%s)" % e)
    return out


def carries(root, doc):
    """The real files carry the pairs: the new text once, the old sentence nowhere."""
    out = []
    c = doc["changes"]
    for path in (SK, OR, TSV, SC):
        with open(os.path.join(root, path), encoding="utf-8") as f:
            data = f.read()
        for old, new in c[path]:
            n = data.count(new)
            if path == SC and old == "## Intended changes":
                n = data.count(new[:-len("## Intended changes")])  # the section itself
            if n != 1:
                out.append("file-carries: %s holds the #981 text %d times, expected 1: %s"
                           % (path, n, new.splitlines()[0][:70]))
            if path in (SK, OR) and old in data:
                out.append("file-carries: %s still holds the old sentence: %s" % (path, old[:60]))
    return out


def problems(root, doc, real):
    out = structure(doc)
    if out:
        return out
    out += literals(doc)
    out += scan(root, doc)
    if real:
        out += registration(root, doc)
        out += carries(root, doc)
    return out


def variant(doc, name):
    d = copy.deepcopy(doc)
    c = d["changes"]
    if name == "two-pairs":
        c[SK].append(["x", "y"])
    elif name == "second-path":
        c["README.md"] = [["x", "y"]]
    elif name == "flag-twice":
        c[SK][0][1] = c[SK][0][1].replace("brief,", "brief, `./check --no-tests`,", 1)
    elif name == "or46-no-condition":
        c[OR][0][1] = OLD["or46"]
    elif name == "or48-no-exception":
        c[OR][1][1] = OLD["or48"]
    elif name == "tsv-unknown-ob":
        c[TSV][0][1] = c[TSV][0][1] + ",OB107"
    elif name == "scenario-no-ob106":
        c[SC][0][1] = c[SC][0][1].replace("### OB106 · OR46\n", "### OB107 · OR46\n", 1)
    elif name == "wording-drift":
        c[SK][0][1] = c[SK][0][1].replace("has none to run", "has nothing to run", 1)
    elif name == "shared-old-changed":
        c[SK][0][0] = c[SK][0][0].replace("a clean exact", "the clean exact", 1)
    else:
        print("unknown variant " + name, file=sys.stderr)
        sys.exit(2)
    return d


def main(a):
    if len(a) in (2, 3) and a[0] == "check":
        root = a[1]
        for p in problems(root, load(root, a[2] if len(a) == 3 else None), True):
            print(p)
    elif len(a) == 3 and a[0] == "variant":
        for p in problems(a[1], variant(load(a[1]), a[2]), False):
            print(p)
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])
