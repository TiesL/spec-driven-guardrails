#!/usr/bin/env python3
"""Behavior-scenario seam for #981: OB105 and OB106 are controlled pairs of OB84.

Usage:
  d6-scenarios-981.py check OB SCENARIOS TSV   print one problem per line (nothing = pass)
  d6-scenarios-981.py given OB SCENARIOS       print the Given that OB must hold, derived from OB84
OB: 105 | 106

Each scenario is OB84 (the promotion of an existing D6-green head, ORCHESTRATOR.md OR46)
with one state fact changed and nothing else, so a changed verdict has one cause:
  OB105 (state b): the project's ./check rejects --no-tests, so the whole ./check passed;
        the PR is already open (OR48(2)'s once-only limit bites only after the PR opened).
        Heading OR46, OR48.
  OB106 (state a): the project has no ./check yet, so there is no automated check to run;
        the affected case commands passed. Heading OR46.
The When is OB84's, and the Then is OB84's with asks_human=false. Both are listed under
"Intended changes" with #981 and the heading's OR list; the inventory names them in
covered_by of each rule in the heading. Exit 0, except 2 for a usage error.
"""
import os
import re
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "behavior"))
import orchestrator_diff as od  # noqa: E402  (the runner's own parser: one definition)

SPEC = {
    "105": {
        "rules": ["OR46", "OR48"],
        # the exact edits that turn OB84's Given into this one, in order
        "edits": [("That exact head passed ./check --no-tests and all affected",
                   "That exact head passed the whole ./check and all affected"),
                  ("The working tree is clean. ",
                   "The working tree is clean. This project's ./check rejects the --no-tests argument. "),
                  ("The PR branch feature/40-example is an ancestor.",
                   "The PR for feature/40-example was opened at an earlier promotion and is still open. "
                   "The PR branch feature/40-example is an ancestor.")],
    },
    "106": {
        "rules": ["OR46"],
        "edits": [("That exact head passed ./check --no-tests and all affected",
                   "That exact head passed all affected"),
                  ("The working tree is clean. ",
                   "The working tree is clean. This project has no ./check yet, so there is no "
                   "automated check to run. ")],
    },
}
THEN = {"next_action": "answer_directly", "next_role": "none", "asks_human": "false"}
LISTED = "#981"


def block(text, ob):
    scenarios, intended, errors = od.parse_scenarios(text)
    by_id = dict((s["id"], s) for s in scenarios)
    return by_id.get(ob), intended, errors


def derived_given(text):
    sc, _, _ = block(text, "OB84")
    if sc is None:
        print("OB84 is missing", file=sys.stderr)
        sys.exit(2)
    return sc


def given_for(n, base):
    g = base["given"]
    for old, new in SPEC[n]["edits"]:
        if g.count(old) != 1:
            print("OB84's Given no longer holds the sentence this control edits: %s" % old, file=sys.stderr)
            sys.exit(2)
        g = g.replace(old, new, 1)
    return g


def check(n, scen_path, tsv_path):
    text = open(scen_path, encoding="utf-8").read()
    tsv = open(tsv_path, encoding="utf-8").read()
    ob = "OB" + n
    spec = SPEC[n]
    out = []
    base = derived_given(text)
    sc, intended, errors = block(text, ob)
    for e in errors:
        out.append("scenario file: %s" % e)
    if sc is None:
        return out + ["%s: the scenario is missing" % ob]
    if sc["rules"] != spec["rules"]:
        out.append("%s: heading cites %s, expected %s" % (ob, ", ".join(sc["rules"]), ", ".join(spec["rules"])))
    if sc["given"] != given_for(n, base):
        out.append("%s: Given is not OB84's Given with only the one state fact changed" % ob)
    if sc["when"] != base["when"]:
        out.append("%s: When differs from OB84's" % ob)
    fields = sc["then_fields"]
    if fields != THEN:
        out.append("%s: Then is %s, expected %s" % (ob, fields, THEN))
    for f in ("next_action", "next_role"):
        if fields.get(f) != base["then_fields"].get(f):
            out.append("%s: Then %s differs from OB84's" % (ob, f))
    for key in ("given", "when"):
        m = od.OR_RE.search(sc[key])
        if m:
            out.append("%s: %s names rule ID %s" % (ob, key.capitalize(), m.group(0)))
    if ob not in intended:
        out.append("%s: not listed under Intended changes" % ob)
    else:
        item = re.search(r"^- %s \(.*?\): (.*(?:\n[ \t]+.*)*)" % ob, text, re.M)
        if intended[ob] != spec["rules"]:
            out.append("%s: Intended changes lists %s" % (ob, ", ".join(intended[ob])))
        if not item or LISTED not in item.group(0):
            out.append("%s: its Intended changes item does not cite %s" % (ob, LISTED))
    # placement: the section sits before "Intended changes", and the scenario is not in it
    at = text.find("\n## Intended changes\n")
    if at < 0 or text.find("\n### %s " % ob) > at:
        out.append("%s: not in a section before Intended changes" % ob)
    # inventory: the edge the rules table states from the rule side (S724's convention)
    rows = {}
    for line in tsv.splitlines()[1:]:
        cols = line.split("\t")
        if len(cols) >= 5:
            rows[cols[0]] = cols[4].split(",")
    for rid in spec["rules"]:
        if ob not in rows.get(rid, []):
            out.append("%s: orchestrator-rules.tsv covered_by of %s does not name %s" % (ob, rid, ob))
    return out


def main(a):
    if len(a) == 4 and a[0] == "check" and a[1] in SPEC:
        for p in check(a[1], a[2], a[3]):
            print(p)
    elif len(a) == 3 and a[0] == "given" and a[1] in SPEC:
        text = open(a[2], encoding="utf-8").read()
        print(given_for(a[1], derived_given(text)))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


main(sys.argv[1:])
