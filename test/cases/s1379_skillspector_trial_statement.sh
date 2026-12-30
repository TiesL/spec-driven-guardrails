#!/usr/bin/env bash
# S1379 — Every ending says that packages are not checked against a real
# vulnerability database: in the first line, the closing line and the
# annotation, and nowhere else (#1171 AC10; A152 addendum 1 point 5, addendum 2
# point 4).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import os, subprocess, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import skillspector_trial_fixture as s
from skillspector_trial_fixture import answer, gap, gone, issue, put, row, skill

lab = s.Lab("S1379", root, sandbox)
lab.selfcheck()

# --- The workflow's own text, with the script missing ---------------------------------
workflow = os.path.join(root, ".github", "workflows", "skillspector.yml")
if not os.path.isfile(workflow):
    print("S1379 — does not exist: .github/workflows/skillspector.yml")
else:
    steps = s.workflow_steps(workflow)[3]
    given, designed = s.run_text(steps[-1] if steps else {})
    # Run only when it is exactly the designed call: it can then start nothing else.
    if not designed:
        lab.bad("workflow", "the step's run: is not the designed call: %r" % given)
    else:
        empty = os.path.join(sandbox, "empty")
        os.mkdir(empty)
        done = subprocess.run(["bash", "-e", "-c", given], cwd=empty, stdin=subprocess.DEVNULL,
                              capture_output=True, text=True, timeout=60)
        if (done.returncode, done.stdout) != (
                0, "::warning::skillspector-trial: did not run" + s.END + "\n"):
            lab.bad("workflow", "with the script missing: exit %r, output %r"
                    % (done.returncode, done.stdout))

sys.stdout.flush()
lab.require("trial.py", "launch.py")


# --- Every ending -----------------------------------------------------------------------------
def ends(what, closing, annotation="::warning::", actions="true", **options):
    r = lab.tree(**options).run(actions=actions)
    lab.common(what, r)
    held = [l for l in r.lines if s.STATEMENT in l]
    if r.lines[:1] != [s.FIRST]:
        return
    last = [l for l in held[1:] if l.startswith(s.PREFIX + closing) and l.endswith(s.END)]
    if len(last) != 1:
        lab.bad(what, "no closing line %r with the whole statement: %r" % (closing, r.out[-600:]))
        return
    wanted = [s.FIRST, last[0], annotation + last[0]]
    if held != wanted and (actions == "true" or held != wanted[:2]) or r.lines[-1] != held[-1]:
        lab.bad(what, "the statement is not in the first, the closing and the last line alone: %r"
                % held)
    if r.calls and s.FIRST + "\n" != r.calls[0]["seen"]:
        lab.bad(what, "the first program starts before the statement is out: %r" % r.calls[0]["seen"])


def alpha(*patch, **options):
    return {"skill:alpha": answer(*patch, **options)}


notice, dnr = "::notice::", "did not run: "
lookup = gap([row("requirements.txt")])
many = put("issues", [issue(places=[("SKILL.md", 1)] * 10000)])
found = {"alpha": skill("alpha", 2)}
listed = put("issues", [issue("SC5")])
jobs = [
    ("done without findings", "done version=", dict(annotation=notice)),
    ("done with findings", "done version=", dict(annotation=notice, skills=found)),
    ("done with a finding from a built-in list", "done version=",
     dict(annotation=notice, answers=alpha(listed))),
    ("done but incomplete", "done but incomplete version=", dict(skills=found, answers=alpha(*lookup))),
    ("done but incomplete, built-in list", "done but incomplete version=",
     dict(answers=alpha(listed, *lookup))),
    ("not on GitHub Actions", dnr, dict(actions=None)),
    ("a malformed pin", dnr, dict(pin="skillspector\n")),
    ("another snapshot", dnr, dict(digest="0" * 64 + "  snapshot.json\n")),
    ("a snapshot that is not made up", dnr, dict(snapshot="[]\n")),
    ("a failed install", dnr, dict(answers={"pip": {"exit": 1, "stderr": "zzqa osv " + s.STATEMENT}})),
    ("a failed control", dnr, dict(answers={"control": {"exit": 0, "stdout": "", "stderr": "zzqa"}})),
    ("a missed gate sample", dnr, dict(answers={"gate": answer(put("issues", []))})),
    ("the made-up package not reported", dnr, dict(package_kinds={})),
    ("an incomplete sample", dnr, dict(answers={"package:1.0.0": answer(*lookup)})),
    ("a failed scan", dnr, dict(answers=alpha(exit=3))),
    ("SKILL.md not read", dnr, dict(answers=alpha(gone("components", "SKILL.md")))),
    ("a suppressed finding", dnr, dict(answers=alpha(put("suppressed_count", 1)))),
    ("the record limit", dnr, dict(answers=alpha(many))),
    ("a network attempt", dnr, dict(answers={"skill:alpha": {"attempt": "socket.getaddrinfo"}})),
    ("no skill", dnr, dict(skills={})),
]
lab.each([lambda j=j: ends(j[0], j[1], **j[2]) for j in jobs])
CASE
[ $? -eq 0 ] || fail "S1379 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
