#!/usr/bin/env python3
"""test/fixtures/role-process-docs.py — the statements docs/model-routing.md
must make about role-process.sh (#716, AC11 and the docs half of AC7), checked
sentence by sentence with the S709 rules, plus the profile block and the launch
example.

  role-process-docs.py missing <doc>          labels of statements no sentence holds
  role-process-docs.py stale <doc>            labels of pre-#1069 statements still present
  role-process-docs.py block <doc>            the profile rows between the markers
  role-process-docs.py example <doc>          the launch command of the first example

A statement is one sentence of the prose (fences removed) that holds every
term, case-insensitively; `a OR b` inside a term matches either. A test
fixture: run with python3 -I.
"""
import re
import sys

SDG_WORDS = "Module OR role-process.sh OR launcher"
STATEMENTS = [
    ("verbs", ["role-process.sh", "launch", "wait", "resume", "post"]),
    # N1 (A95, A97 addendum 3): `launch` requires an effort; one sentence names the flag, the five labels,
    # the Codex child flag and the marker command's `launch-effort`
    ("launch-effort", ["--effort", "xhigh", "model_reasoning_effort", "launch-effort"]),
    ("run-directory-local", ["run directory", "local", "never OR not",
                             "posted OR committed OR transcripts"]),
    ("metered-uncut", [SDG_WORDS, "metered", "uncut"]),
    ("no-savings-claim", ["savings", "no savings claim OR no claim OR does not claim OR makes no claim"]),
    ("orchestrator-not-told", [SDG_WORDS, "Orchestrator", "not yet OR no session text OR does not tell"]),
    ("codex-orchestrator-direct", ["Codex", "orchestrator", "direct", "model_provider", "start OR starting OR run"]),
    ("codex-input-export", ["Codex", "inputs/", "read-only", "gh"]),
    # A69 addendum 3 replaces the two probe-dependent behaviors with settled ones (one statement each)
    ("codex-launcher", ["Codex", "codex-role-launch.sh", "launch"]),
    ("codex-launcher-doc", ["docs/codex-role-launch.md"]),
    ("codex-fresh-clone", ["Codex", "--no-local", "clone", "fresh OR new OR each launch OR every launch"]),
    ("codex-clone-untrusted", ["clone", "untrusted", "git", "after"]),
    ("codex-fetch-ref", ["fetch", "refs/remotes/codex-role"]),
    ("codex-orchestrator-pushes-and-removes", ["orchestrator", "push OR pushes", "SHA", "remove OR removes", "clone"]),
    ("codex-drift", ["drift", "97", "remove OR removes", "without fetching OR no fetch OR not fetch"]),
    ("codex-role-commits", ["Codex", "role", "commits itself OR commit itself OR commits its own"]),
    ("codex-never-resumed", ["Codex", "never", "resum", "A87"]),
    ("codex-orchestrator-limit", ["Codex", "orchestrator", "workspace-write", "run directory", "cannot OR can not OR unable"]),
    ("not-a-security-boundary", ["not a security boundary", "accident"]),
    ("settings-allow-merged", ["settings", "allow", "merged OR merge"]),
    ("children-run-scripts", ["script", "wrote OR write OR written", "child"]),
    ("dontask-explicit-edit-write", ["dontAsk", "Edit", "Write"]),
    # #1069 (F91, AC5; A69 addendum 5): the setting sources a Claude role child loads, the trade-off
    # (Decision 85), the user CLAUDE.md and rules side effect, and the version requirement
    ("setting-sources-project", ["--setting-sources project", "only", "project"]),
    ("user-deny-hooks-dropped", ["user", "deny", "hook", "no longer OR not apply OR do not apply OR does not apply OR not reach"]),
    ("user-rules-in-brief", ["CLAUDE.md", "rules", "brief"]),
    ("setting-sources-version", ["version", "--setting-sources", "accept OR accepts OR support OR supports"]),
    # #1069 (AC5, AC3; A69 addendum 6, finding inherited-user-env): a variable the user's or the local
    # settings file names under `env` is removed from a Claude role child's environment even when the
    # launching session holds it; where such a value belongs instead; the fail-closed case
    ("user-env-removed", ["env", "user", "settings.local.json", "launching OR inherit OR already hold",
                          "removed OR no longer reach OR not reach OR does not reach"]),
    # #1154 (AC4; F91 item 3): the three points in one sentence: remove the name from `env` in the user and
    # local settings, set it in the environment that starts the launcher, and do not add it to an adopted
    # project's settings file (a link into the shared checkout). The negation is bound to that file.
    ("user-env-belongs", ["remove", "`env`", "user", "settings.local.json",
                          "environment that starts `role-process.sh`", "shell profile",
                          "do not add it to an adopted project's `.claude/settings.json` OR "
                          "never add it to an adopted project's `.claude/settings.json`",
                          "link", "shared checkout"]),
    ("user-env-fail-closed", ["env", "settings", "not JSON OR malformed OR cannot be read OR unreadable",
                              "failed reason=exit OR fails closed OR fail closed"]),
    # #1076 (F94, F95; D179, A119 E10 seam 2; AC7): the base-merge rows of Developer and QA, what stays refused, the
    # QA-only shasum, and the Codex limit of A119 E6. One sentence each; a sentence must hold every term.
    ("base-merge-allowed", ["Developer", "QA", "git fetch origin", "git merge origin/main",
                            "git merge origin/release/*"]),
    ("base-merge-deny-row", ["git merge * *", "deny", "second argument OR second ref OR option"]),
    ("base-merge-refused", ["git pull", "bare", "refspec", "--abort", "FETCH_HEAD", "origin/wip/*",
                            "origin/feature/*", "origin/fix/*", "refused OR denied OR not allowed OR stays out"]),
    ("shasum-qa-only", ["shasum", "QA", "only"]),
    ("base-merge-chained-variants", ["chained", "whitespace", "expansion", "same exposure", "wildcard"]),
    ("base-merge-integration-branch", ["integration branch", "no static row OR no row OR cannot know",
                                       "brief", "OR47", "launcher-resolved"]),
    ("codex-no-live-base-merge", ["Codex", "cannot", "live base merge", "no network", "invoking clone"]),
    ("codex-origin-main-local", ["Codex", "origin/main", "local", "launch", "fresh OR stale OR last update"]),
    ("codex-origin-release-local-branch", ["Codex", "origin/release/", "only if", "local branch", "invoking clone"]),
    ("codex-can-merge-local-branches", ["Codex", "can still merge", "local branches", "invoking clone"]),
    ("codex-rows-unchanged", ["Codex", "rows", "unchanged OR do not change OR does not change OR not changed"]),
    # #1129 (AC6; A122 addendum 1; Decision 193): what the Claude Reviewer is granted, that a Codex
    # Reviewer gets neither skill, the shadowing, cloud-review and cost limits, and that it is a stopgap
    ("reviewer-security-review-grant", ["Claude", "Reviewer", "security-review",
                                        "may call OR can call OR may run OR can run OR grant OR allow"]),
    ("reviewer-code-review-no-row", ["code-review", "without a row OR no row OR needs no row"]),
    ("codex-reviewer-no-skills", ["Codex Reviewer",
                                  "neither OR not get OR gets no OR does not have OR lacks"]),
    ("skill-shadowing", ["project", "security-review", "replaces OR shadow OR in place of", "Bash"]),
    ("shadowing-outward-not-denied", ["deny", "curl OR outward"]),
    ("ultra-not-blocked", ["code-review ultra", "billed",
                           "nothing OR not blocked OR does not block OR no deny"]),
    ("skill-cost", ["more tokens", "review OR skill"]),
    ("reviewer-skills-stopgap", ["stopgap OR stop-gap OR stop gap", "#748"]),
]

# Sentences that were true before #1069 and no longer are (A69 addendum 5): a Claude role child
# no longer merges the user's settings, and a settings source is cut off. Matched on the
# whitespace-flattened prose, case-insensitively.
# #1154: and the two wordings that named the project's settings file as a destination for a variable.
STALE = [
    ("user-settings-merged", "user's and the project's settings"),
    ("no-source-cut-off", "no settings source is cut off"),
    ("user-env-old-destination", "shell profile or in the `env` of the project's `.claude/settings.json`"),
    ("user-env-old-destination-short", "shell profile or the project's `.claude/settings.json`"),
]


def prose(path):
    text = open(path, encoding="utf-8").read()
    text = re.sub(r"```.*?```", " ", text, flags=re.S)
    flat = re.sub(r"\s+", " ", text)
    return re.split(r"(?<=[.!?])\s+(?=[A-Z`*(\-])|\s-\s(?=\*\*)", flat)


def has(term, sentence):
    if " OR " in term:
        return any(has(t, sentence) for t in term.split(" OR "))
    return term.lower() in sentence.lower()


def missing(path):
    sentences = prose(path)
    return [label for label, terms in STATEMENTS
            if not any(all(has(t, s) for t in terms) for s in sentences)]


def stale(path):
    flat = " ".join(prose(path)).lower()
    return [label for label, phrase in STALE if phrase.lower() in flat]


def block(path):
    text = open(path, encoding="utf-8").read()
    b, e = "<!-- BEGIN process-profiles -->", "<!-- END process-profiles -->"
    if text.count(b) != 1 or text.count(e) != 1 or text.index(b) > text.index(e):
        return None
    inner = text[text.index(b) + len(b):text.index(e)]
    rows = []
    for line in inner.split("\n"):
        if not line.strip() or line.strip().startswith("```"):
            continue
        if line.split("\t")[0] == "role":
            continue
        rows.append(line)
    return rows


def example(path):
    text = open(path, encoding="utf-8").read()
    for fence in re.findall(r"```[^\n]*\n(.*?)```", text, flags=re.S):
        joined = re.sub(r"\\\n\s*", " ", fence)
        for line in joined.split("\n"):
            if "role-process.sh" in line and re.search(r"\blaunch\b", line):
                return line.strip()
    return None


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "missing" and len(sys.argv) == 3:
        for label in missing(sys.argv[2]):
            print(label)
    elif cmd == "stale" and len(sys.argv) == 3:
        for label in stale(sys.argv[2]):
            print(label)
    elif cmd == "block" and len(sys.argv) == 3:
        rows = block(sys.argv[2])
        if rows is None:
            sys.exit(1)
        print("\n".join(rows))
    elif cmd == "example" and len(sys.argv) == 3:
        line = example(sys.argv[2])
        if line is None:
            sys.exit(1)
        print(line)
    else:
        sys.stderr.write(__doc__)
        sys.exit(2)
