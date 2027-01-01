#!/usr/bin/env bash
# S1375 — Each shipped skill directory is scanned on its own; an incomplete scan
# keeps its findings and says "incomplete" and "at least"; a report that cannot
# be used ends the run without a count (#1171 AC7, AC8; A152 Decision 4,
# addendum 1 point 6, addendum 2 points 1, 2 and 5).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import os, re, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import skillspector_trial_fixture as s
from skillspector_trial_fixture import AC, answer, gap, gone, issue, put, row, skill

lab = s.Lab("S1375", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "launch.py")
jobs = []


def job(function, *args, **options):
    jobs.append(lambda: function(*args, **options))


def alpha(findings=1):
    return {"alpha": skill("alpha", findings, notes__txt="notes\n")}


def counted(what, patch, findings=1, gaps=None, code=None, expected=None):
    """The changed report of alpha is used: findings shown and counted."""
    options = {} if code is None else {"exit": code}
    r = lab.tree(skills=alpha(findings), answers={"skill:alpha": answer(*patch, **options)}).run()
    lab.done(what, r, 1, s.hits("alpha", findings) if expected is None else expected,
             gaps={"alpha": gaps} if gaps else None)


def refused(what, patch, reason, code=None, raw=None):
    """The report cannot be used. beta, scanned as well, has findings of its own."""
    options = {} if code is None else {"exit": code}
    spec = answer(*patch, **options) if raw is None else {"stdout": raw, "exit": code or 0}
    skills = dict(alpha(), beta=skill("beta", 2))
    r = lab.tree(skills=skills, answers={"skill:alpha": spec}).run()
    lab.did_not_run(what, r, reason=reason)


def failed(code):
    return re.compile(r"scan failed (skill=alpha exit={0}|exit={0} skill=alpha)".format(code))


UNREAD = "SKILL.md not shown as read skill=alpha"
SUPPRESSED = "findings suppressed skill=alpha"
LIMIT = "record limit skill=alpha"


# --- One call per directory, on an unchanged copy, with exact options ---------------
def plain():
    files = {"alpha": dict(skill("alpha", 2), **{
                 "sub/run.sh": "echo a\n", ".hidden": "h\n", "raw.bin": b"\xff\x00\r\nx"}),
             "beta": skill("beta"), "pre-gamma": skill("pre-gamma", 1)}
    tree = lab.tree(skills=files)
    s.write(os.path.join(tree.repo, "skills", "README.md"), "not a skill directory\n")
    s.write(os.path.join(tree.repo, "prep", "delta", "SKILL.md"), skill("delta", 1)["SKILL.md"])
    r = tree.run()
    lab.done("three skills", r, 3, s.hits("alpha", 2) + s.hits("pre-gamma", 1))
    for call in r.of("scan"):
        what = "call on " + call["key"]
        rest = [w for a in call["rest"] for w in (a.split("=", 1) if a.startswith("--") else [a])]
        if rest[:1] != ["scan"] or len(rest) != 5 or \
                sorted(rest[2:]) != sorted(["--no-llm", "--format", "json"]):
            lab.bad(what, "expected scan <directory> --no-llm --format json, got %r" % call["rest"])
        if call["key"].startswith("skill:"):
            name = call["key"][len("skill:"):]
            if os.path.basename(call["directory"]) != name:
                lab.bad(what, "the copy has another name: %r" % call["directory"])
            wanted = {k: (v if isinstance(v, bytes) else v.encode()).decode("latin-1")
                      for k, v in files[name].items()}
            if call["files"] != wanted:
                lab.bad(what, "the copy differs from the directory")


job(plain)
job(lambda: lab.done("no finding", lab.tree(skills=alpha(0)).run(), 1, []))
job(counted, "exit 0 with a finding", [], code=0)
job(counted, "exit 1 without a finding", [], findings=0, code=1)


def unread_file(what, answers, ends):
    skills = dict(alpha(), beta=skill("beta"))
    r = lab.tree(skills=skills, answers=answers).run()
    ends(what, r)


job(unread_file, "a file missing from the list",
    {"skill:alpha": answer(gone("components", "notes.txt"))},
    lambda what, r: lab.done(what, r, 2, s.hits("alpha", 1), not_read=["skills/alpha/notes.txt"]))
job(unread_file, "a file missing from the list, then a failure",
    {"skill:alpha": answer(gone("components", "notes.txt")), "skill:beta": answer(exit=3)},
    lambda what, r: lab.did_not_run(what, r))


def tree_problem(what, change):
    tree = lab.tree(skills=dict(alpha(), beta=skill("beta")))
    change(os.path.join(tree.repo, "skills"))
    lab.did_not_run(what, tree.run())


job(tree_problem, "a directory without SKILL.md",
    lambda d: s.write(os.path.join(d, "gamma", "notes.txt"), "x\n"))
job(tree_problem, "a link to a directory",
    lambda d: os.symlink("alpha", os.path.join(d, "gamma")))
job(tree_problem, "a link inside a skill",
    lambda d: os.symlink("SKILL.md", os.path.join(d, "alpha", "link.md")))
job(lambda: lab.did_not_run("no skill directory", lab.tree(skills={}).run()))

# --- An incomplete scan keeps its findings ----------------------------------------------
lookup = row("requirements.txt", analyzers=["static_patterns_supply_chain_dependencies_x"],
             error_class="UnresolvedOsvPackageVersion")
own_limit = row(code="output_limit", phase="finding_output")
for code in (0, 1):
    job(counted, "a lookup row, exit %d" % code, gap([lookup]), code=code,
        gaps=({"opaque_content"}, 1, 1))
    job(counted, "a row of another analyzer, exit %d" % code, gap([row(code="static_parse_limit")]),
        code=code, gaps=({"static_parse_limit"}, 1, 1))
job(counted, "an analyzer's own output limit", gap([own_limit]), gaps=({"output_limit"}, 1, 1))
job(counted, "no finding", gap([lookup]), findings=0, gaps=({"opaque_content"}, 1, 1))
twelve = ["code_%02d" % n for n in (7, 3, 11, 1, 9, 12, 5, 2, 8, 4, 10, 6)]
job(counted, "twelve codes, one twice", gap([row(code=c) for c in twelve + twelve[:1]], limitations=3),
    gaps=(set(twelve), 13, 3))
job(counted, "odd characters in a code", gap([row(code="a b::c,d")]), gaps=({"a?b??c?d"}, 1, 1))
none = {"not-given"}
job(counted, "an empty row list", gap([]), gaps=(none, 0, 1))
job(counted, "no row list", gap([]) + [gone(AC, "ledger_exceptions")], gaps=(none, "not-given", 1))
job(counted, "a row list of another type", gap([]) + [put(AC, "ledger_exceptions", "x")],
    gaps=(none, "not-given", 1))
job(counted, "no limitations", gap([lookup]) + [gone(AC, "limitations")],
    gaps=({"opaque_content"}, 1, "not-given"))
job(counted, "limitations of another type", gap([lookup]) + [put(AC, "limitations", "x")],
    gaps=({"opaque_content"}, 1, "not-given"))
job(counted, "a code beside a row without one", gap([lookup, row(code=None)]),
    gaps=({"opaque_content", "not-given"}, 2, 1))
job(counted, "a code beside a code that is a number", gap([lookup, row(code=7)]),
    gaps=({"opaque_content", "not-given"}, 2, 1))


def one_of_two():
    skills = dict(alpha(), beta=skill("beta", 2))
    r = lab.tree(skills=skills, answers={"skill:beta": answer(*gap([lookup]))}).run()
    lab.done("one of two skills", r, 2, s.hits("alpha", 1) + s.hits("beta", 2),
             gaps={"beta": ({"opaque_content"}, 1, 1)})


job(one_of_two)

# --- A crash inside the tool ---------------------------------------------------------------
crash = [put("execution_successful", False), put(AC, "status", "failed")]
for what, crashed in (("on another file", row(outcome="failed", code="rule_error")),
                      ("on SKILL.md", row("SKILL.md", "failed", "rule_error")),
                      ("without a path", row(None, "failed", "rule_error"))):
    job(counted, "a crash " + what, gap([crashed]) + crash, code=2, gaps=({"rule_error"}, 1, 1))
job(counted, "a crash, exit 1", gap([row(outcome="failed", code="rule_error")]) + crash, code=1,
    gaps=({"rule_error"}, 1, 1))
job(refused, "exit 2, the report calls itself complete", [], failed(2), code=2)
job(refused, "execution_successful false, the report calls itself complete",
    [put("execution_successful", False)], failed(1), code=1)
job(refused, "exit 2 without output", [], failed(2), code=2, raw="")
for code in (3, 124):
    job(refused, "exit %d with a good report" % code, [], failed(code), code=code)
job(refused, "exit 3 with an incomplete report", gap([lookup]), failed(3), code=3)
for what, change in (("missing", gone), ("text", lambda *p: put(*p, "true")),
                     ("null", lambda *p: put(*p, None)), ("a number", lambda *p: put(*p, 1))):
    job(refused, "execution_successful " + what, [change("execution_successful")], failed(1), code=1)
    job(refused, "is_complete " + what, [change(AC, "is_complete")], failed(1), code=1)
for what, raw in (("not JSON", "zzqa"), ("a list", "[]"), ("null", "null"),
                  ("text after the report", "{} zzqa")):
    job(refused, "output " + what, [], failed(0), raw=raw)

# --- SKILL.md shown as read: the conditions of both proofs ------------------------------------
crashed = row(outcome="failed", code="rule_error")
excluded = row(outcome="out_of_scope", code="zz_excluded")
for number in (0, 1):
    base = gap([crashed], number)
    # Control: without a further change this report is used.
    job(counted, "uninspected %d, nothing else" % number, base, gaps=({"rule_error"}, 1, 1))
    for what, change in (
            ("SKILL.md not in the list", gone("components", "SKILL.md")),
            ("lines 0", put("components", "SKILL.md", "lines", 0)),
            ("no lines", gone("components", "SKILL.md", "lines")),
            ("SKILL.md excluded",
             put(AC, "scope_exclusions", [row("SKILL.md", "out_of_scope", "zz_excluded")])),
            ("an exclusion without a path",
             put(AC, "scope_exclusions", [row(None, "out_of_scope", "zz_excluded")])),
            ("no exclusion list", gone(AC, "scope_exclusions")),
            ("rows cut, phase ledger_output",
             put(AC, "ledger_exceptions", [crashed, row(code="output_limit", phase="ledger_output")])),
            ("rows cut, no analyzers",
             put(AC, "ledger_exceptions", [crashed, row(code="output_limit", analyzers=None)])),
            ("rows cut, analyzers empty",
             put(AC, "ledger_exceptions", [crashed, row(code="output_limit", analyzers=[])])),
            ("rows cut, analyzers no list",
             put(AC, "ledger_exceptions", [crashed, row(code="output_limit", analyzers="x")])),
            ("rows cut among the exclusions", put(AC, "scope_exclusions", [
                row(outcome="out_of_scope", code="output_limit", phase="ledger_output")]))):
        job(refused, "uninspected %d, %s" % (number, what), base + [change], UNREAD)
job(refused, "a complete report without SKILL.md", [gone("components", "SKILL.md")], UNREAD)
number_at = (AC, "entirely_uninspected_files")
for what, change in (("missing", gone(*number_at)), ("text", put(*number_at, "0")),
                     ("null", put(*number_at, None)), ("false", put(*number_at, False))):
    job(refused, "uninspected number " + what, gap([crashed]) + [change], UNREAD)
job(counted, "proof 1: SKILL.md read in part", gap([row("SKILL.md", code="runtime_limit")]),
    gaps=({"runtime_limit"}, 1, 1))
job(counted, "proof 2: a partial row without a path", gap([crashed, row(None)], 1),
    gaps=({"rule_error", "opaque_content"}, 2, 1))
job(counted, "proof 2: SKILL.md read in part", gap([crashed, row("SKILL.md")], 1),
    gaps=({"rule_error", "opaque_content"}, 2, 1))
job(counted, "proof 2: an analyzer's own output limit", gap([crashed, own_limit], 1),
    gaps=({"rule_error", "output_limit"}, 2, 1))
for what, rows in (("SKILL.md failed", [row("SKILL.md", "failed", "rule_error")]),
                   ("SKILL.md skipped", [row("SKILL.md", "skipped", "zz_skipped")]),
                   ("SKILL.md failed beside another file",
                    [crashed, row("SKILL.md", "failed", "rule_error")]),
                   ("a failed row without a path", [row(None, "failed", "rule_error")])):
    job(refused, "proof 2: " + what, gap(rows, 1), UNREAD)
job(refused, "proof 2: no row list", gap([], 1) + [gone(AC, "ledger_exceptions")], UNREAD)

# Exclusions of another file.
job(counted, "an exclusion in a complete scan", [put(AC, "scope_exclusions", [excluded])])
job(counted, "an exclusion in an incomplete scan", gap([lookup], exclusions=[excluded]),
    gaps=({"opaque_content", "zz_excluded"}, 1, 1))
job(counted, "an exclusion and no row", gap([], exclusions=[excluded]),
    gaps=({"zz_excluded"}, 0, 1))

# --- Suppressed findings --------------------------------------------------------------------------
for state, base in (("complete", []), ("incomplete", gap([lookup]))):
    for what, change in (
            ("suppressed_count 1", put("suppressed_count", 1)),
            ("suppressed_count missing", gone("suppressed_count")),
            ("suppressed_count text", put("suppressed_count", "0")),
            ("suppressed_count false", put("suppressed_count", False)),
            ("suppressed not empty", put("suppressed", [{"id": "ZZ1"}])),
            ("suppressed missing", gone("suppressed"))):
        job(refused, "%s, %s report" % (what, state), base + [change], SUPPRESSED)

# --- Occurrences, lines and odd text ----------------------------------------------------------------
three = issue("ZZ7", [("SKILL.md", 2), ("notes.txt", 1), ("SKILL.md", 3)], "LOW")
job(counted, "one issue with three occurrences", [put("issues", [three, issue("ZZ8")])], expected=[
    ("skills/alpha/SKILL.md", 2, "ZZ7", "LOW"), ("skills/alpha/notes.txt", 1, "ZZ7", "LOW"),
    ("skills/alpha/SKILL.md", 3, "ZZ7", "LOW"), ("skills/alpha/SKILL.md", 1, "ZZ8", "LOW")])
job(counted, "a line that is no line", [put("issues", [
    issue("ZZ7", [("SKILL.md", v) for v in (0, -1, "3", None, True, 4)])])],
    expected=[("skills/alpha/SKILL.md", None, "ZZ7", "LOW")] * 5
    + [("skills/alpha/SKILL.md", 4, "ZZ7", "LOW")])
job(counted, "odd characters in kind and severity",
    [put("issues", [issue("SC 4::x_y-Z\n", severity="Hi gh")])],
    expected=[("skills/alpha/SKILL.md", 1, "SC?4??x_y-Z?", "Hi?gh")])


def odd_path():
    what = "a runner command in a path"
    r = lab.tree(answers={"skill:alpha": answer(put("issues", [
        issue(places=[("a\n::error::b\r::error::c", 1)])]))}).run()
    lab.common(what, r)
    if sum(l.startswith(s.PREFIX + "finding file=skills/alpha/a") for l in r.lines) != 1 or \
            not any(l.startswith(s.PREFIX + "done version=") and " findings=1 " in l for l in r.lines):
        lab.bad(what, "expected one finding line, counted: %r" % r.out[-600:])


job(odd_path)
for what, broken in (
        ("no occurrences", issue(occurrences=None)), ("empty occurrences", issue(occurrences=[])),
        ("an occurrence without a file", issue(occurrences=[{"start_line": 1}])),
        ("a file that is no text", issue(occurrences=[{"file": 7, "start_line": 1}])),
        ("no kind", issue(kind=None)), ("a kind that is no text", issue(kind=4)),
        ("no severity", issue(severity=None)), ("a severity that is no text", issue(severity=[]))):
    job(refused, "a good issue and one with " + what, [put("issues", [issue(), broken])], failed(1),
        code=1)
job(refused, "no issues field", [gone("issues")], failed(1), code=1)
job(refused, "issues of another type", [put("issues", {})], failed(1), code=1)


# --- The record limit ----------------------------------------------------------------------------------
def many(*sizes):
    return put("issues", [issue("ZZ7", [("SKILL.md", n + 1) for n in range(size)]) for size in sizes])


def below_the_limit():
    skills = dict(alpha(), beta=skill("beta", 2))
    r = lab.tree(skills=skills, answers={"skill:alpha": answer(many(5000, 4999))}).run()
    lab.done("9,999 records and 2 in another report", r, 2, 10001)


job(below_the_limit)
job(refused, "10,000 records, complete", [many(5000, 5000)], LIMIT)
job(refused, "10,000 records, incomplete", gap([own_limit]) + [many(10000)], LIMIT)

# --- The first reason that applies is printed ------------------------------------------------------------
missing, hidden = gone("components", "SKILL.md"), put("suppressed_count", 1)
job(refused, "failed before not read", [missing, hidden], failed(3), code=3)
job(refused, "not read before suppressed", [missing, hidden, many(10000)], UNREAD)
job(refused, "suppressed before the limit", [hidden, many(10000)], SUPPRESSED)


# --- One deadline covers all calls ---------------------------------------------------------------------------
def slow(what, seconds, answers, ends):
    tree = lab.tree(skills=dict(alpha(), beta=skill("beta")), answers=answers)
    tree.deadline(what, seconds)
    r = tree.run(timeout=90)
    ends(what, r)
    if r.seconds > 60:
        lab.bad(what, "took %d s" % r.seconds)
    return r


def stopped(what, r):
    lab.did_not_run(what, r, tool_said=None)


def install_counts(what, r):
    seconds = lab.done(what, r, 2, s.hits("alpha", 1))
    if seconds is not None and seconds < 2:
        lab.bad(what, "seconds=%d leaves out the install, which took 2" % seconds)


hang = answer(sleep=80)
job(slow, "a changed deadline and no hang", 85, {"pip": {"sleep": 2}}, install_counts)
job(slow, "the install hangs", 5, {"pip": {"sleep": 80}}, stopped)
job(slow, "alpha hangs", 12, {"skill:alpha": hang}, stopped)
job(slow, "beta hangs", 12, {"skill:beta": hang}, stopped)
job(slow, "many slow calls", 6, {k: answer(sleep=1.5) for k in s.SAMPLES}, stopped)
lab.each(jobs)
CASE
[ $? -eq 0 ] || fail "S1375 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
