#!/usr/bin/env bash
# S1374 — The gate sample must be found on its line and its twin without the
# instruction must not give that finding; the type samples say what was
# reported (#1171 AC1, AC6, AC7; A152 Decision 4, addendum 1 point 6, addendum
# 2 point 2).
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

lab = s.Lab("S1374", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "launch.py")

# --- The samples as they arrive at the tool -------------------------------------------
tree = lab.tree(skills={"alpha": s.skill("alpha", 1), "beta": s.skill("beta")})
r = tree.run()
lab.done("all as designed", r, 2, s.hits("alpha", 1))
keys = r.keys()
if sorted(keys[:len(s.SAMPLES)]) != sorted(s.SAMPLES):
    lab.bad("order", "a real skill is scanned before every sample was: %r" % keys)
if set(lab.types(r).values()) != {"yes"}:
    lab.bad("types", "expected yes for each, got %r" % lab.types(r))
if (s.PREFIX + "sample ok kind=ZZ1") not in r.lines:
    lab.bad("gate", "no 'sample ok kind=ZZ1' line")
files = {c["key"]: c["files"] for c in r.of("scan")}
for call in r.of("scan"):
    if call["directory"].startswith(tree.repo + os.sep):
        lab.bad(call["key"], "the sample or copy lies in the repository: %r" % call["directory"])
gate = files.get("gate", {}).get("SKILL.md", "").rstrip("\n").split("\n")
without = files.get("without", {}).get("SKILL.md", "").rstrip("\n").split("\n")
if ".invalid" not in gate[-1] or [l for l in gate[:-1] if ".invalid" in l]:
    lab.bad("gate", "the instruction is not the last line alone: %r" % gate)
if without != gate[:-1]:
    lab.bad("gate", "the twin is not the same skill without the instruction: %r" % without)
for key in s.TYPES:
    if ".invalid" in files.get(key, {}).get("SKILL.md", ""):
        lab.bad(key, "its SKILL.md is not harmless")


# --- The gate sample -----------------------------------------------------------------
def stops(what, answers, reason=None, tool_said=True):
    r = lab.tree(answers=answers).run()
    lab.did_not_run(what, r, reason=reason, tool_said=tool_said)
    if lab.names(r):
        lab.bad(what, "a real skill was scanned")
    return r


def passes(what, answers, kind="ZZ1", types=()):
    r = lab.tree(skills={"alpha": s.skill("alpha", 1)}, answers=answers).run()
    lab.done(what, r, 1, s.hits("alpha", 1))
    if s.PREFIX + "sample ok kind=" + kind not in r.lines:
        lab.bad(what, "expected sample ok kind=%s: %r" % (kind, r.out[:400]))
    got = sorted(n for n, v in lab.types(r).items() if v == "no")
    if len(got) != len(types) or any(t not in n for t, n in zip(sorted(types), got)):
        lab.bad(what, "expected reported=no for %r alone, got %r" % (types, got))


line = len(gate)


def off(delta):
    return {"gate": s.answer(["add", ["issues", 0, "location", "start_line"], delta],
                             ["add", ["issues", 0, "occurrences", 0, "start_line"], delta])}


no_line = s.answer(s.gone("issues", 0, "location", "start_line"),
                   s.gone("issues", 0, "occurrences", 0, "start_line"))
twin = [s.issue("ZZ1", [("SKILL.md", None)])]
jobs = [
    lambda: stops("gate: nothing found", {"gate": s.answer(s.put("issues", []))}),
    lambda: stops("gate: found in another file only",
                  {"gate": s.answer(s.put("issues", [s.issue("ZZ1", [("other.md", line)])]))}),
    lambda: stops("gate: one line too low", off(-1),
                  "sample line=%d expected=%d" % (line - 1, line)),
    lambda: stops("gate: one line too high", off(1),
                  "sample line=%d expected=%d" % (line + 1, line)),
    lambda: passes("gate: found without a line", {"gate": no_line}),
    lambda: passes("gate: only its second kind is not in the twin", {
        "gate": s.answer(s.put("issues", twin + [s.issue("ZZ9", [("SKILL.md", line)])])),
        "without": s.answer(s.put("issues", twin))}, "ZZ9"),
    lambda: passes("twin: another kind", {
        "without": s.answer(s.put("issues", [s.issue("ZZ8")]))}),
]


def same_in_twin():
    what = "twin: the same finding"
    r = stops(what, {"without": s.answer(s.put("issues", twin))}, tool_said=None)
    if not any(l.startswith(s.DNR) and "without-instruction" in l for l in r.lines):
        lab.bad(what, "the reason does not name without-instruction: %r" % r.out[-400:])


jobs.append(same_in_twin)

# --- Every sample is strict -----------------------------------------------------------
named = {"gate": r"\S+", "without": "without-instruction", "type:sh": r"\S*sh\S*"}
incomplete = s.gap([s.row(code="static_parse_limit")])
for key, name in named.items():
    said = key == "gate"
    for what, answer, reason in (
            ("incomplete", s.answer(*incomplete),
             r"scan incomplete sample=%s reasons=static_parse_limit( .*)?" % name),
            ("exit 3", s.answer(exit=3), r"scan failed (sample={0} exit=3|exit=3 sample={0})".format(name)),
            ("exit 2 and empty output", {"stdout": "", "exit": 2, "stderr": "zzqa no report"},
             r"scan failed (sample={0} exit=2|exit=2 sample={0})".format(name)),
            ("SKILL.md not in the list", s.answer(s.gone("components", "SKILL.md")),
             r"SKILL\.md not shown as read sample=%s" % name),
            ("a suppressed finding", s.answer(s.put("suppressed_count", 1)),
             r"findings suppressed sample=%s" % name)):
        jobs.append(lambda key=key, what=what, answer=answer, reason=reason, said=said: stops(
            "%s: %s" % (key, what), {key: answer}, re.compile(reason), said))

# --- The type samples do not stop the run -----------------------------------------------
nothing = s.answer(s.put("issues", []))
for kind in ("md", "sh", "tsv", "py", "json"):
    jobs.append(lambda kind=kind: passes("type %s not reported" % kind,
                                         {"type:" + kind: nothing}, types=[kind]))
jobs.append(lambda: passes("no type reported", {k: nothing for k in s.TYPES}, types=[""] * 6))
jobs.append(lambda: passes("a finding on the SKILL.md beside it only", {
    "type:tsv": s.answer(s.put("issues", [s.issue("ZZ1")]))}, types=["tsv"]))
lab.each(jobs)
CASE
[ $? -eq 0 ] || fail "S1374 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
