#!/usr/bin/env bash
# S1376 — The trial has a workflow of its own with a read-only, credential-free
# job; its five files have the designed form; nothing else runs it (#1171 AC2,
# AC3, AC4, AC5, AC7, AC9; A152 Decisions 1 and 2, addendum 1 point 2, addendum
# 2 point 5). Also: the comments in the module and the workflow, and the
# changelog entry, claim no more than holds (addendum 3 point 3).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" > "$SANDBOX/problems" <<'PARSE'
import ast, glob, hashlib, json, os, re, sys
root = sys.argv[1]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import skillspector_trial_fixture as s


def path(*parts):
    return os.path.join(root, *parts)


# --- The boundary: no other workflow and nothing local names the trial --------------
own = path(".github", "workflows", "skillspector.yml")
workflows = sorted(glob.glob(path(".github", "workflows", "*.yml"))
                   + glob.glob(path(".github", "workflows", "*.yaml")))
local = [path("check"), path("test", "run.sh")] + glob.glob(path("*.sh"))
for top in ("hooks", "templates", "adapters", "settings", "lib", ".github/zizmor",
            ".github/personal-data"):
    for directory, _, names in os.walk(path(top)):
        local += [os.path.join(directory, n) for n in names if not n.endswith(".pyc")]
for name in [w for w in workflows if w != own] + local:
    if os.path.isfile(name) and "skillspector" in s.text(name).lower():
        print("%s names the trial" % os.path.relpath(name, root))


# --- The workflow ----------------------------------------------------------------------
def mapping(entry):
    """A one-level block mapping as {key: value}."""
    inline, block = entry
    if inline:
        return {"(inline)": inline}
    return {k: v.strip("\"'") for k, v, _ in s.children([l.strip() for l in block], 0)}


def workflow():
    body = "\n".join(l for l in s.text(own).split("\n") if not l.lstrip().startswith("#"))
    for banned, what in ((r"(?m)^\s*(- )?env:", "an env: key"), (r"secrets", "secrets"),
                         (r"github\.token", "github.token"), (r"\$\{\{", "an expression"),
                         (r"workflow_call", "workflow_call"),
                         (r"pull_request_target", "pull_request_target"),
                         (r"(?m)^\s*paths(-ignore)?:", "a paths filter")):
        if re.search(banned, body):
            print("skillspector.yml holds " + what)
    if "zizmor" in s.text(own).lower():
        print("skillspector.yml names the other trial, which S1359 rules out")
    top, jobs, job, steps = s.workflow_steps(own)
    inline, block = top.get("on", ("", []))
    triggers = [t.strip() for t in inline.strip("[]").split(",") if t.strip()] if inline else \
        [k for k, _, _ in s.children(block, 2)] or [l.strip().lstrip("- ") for l in block]
    if triggers != ["pull_request"]:
        print("the triggers are %r, expected pull_request only" % triggers)
    if len(jobs) != 1:
        print("skillspector.yml has %d jobs, expected one" % len(jobs))
        return
    for key, value in (("runs-on", "ubuntu-24.04"), ("timeout-minutes", "20")):
        if job.get(key, ("",))[0] != value:
            print("the job lacks %s: %s" % (key, value))
    for key in ("uses", "if", "container", "services", "strategy"):
        if key in job:
            print("the job has a %s: key" % key)
    blocks = [p for p in (top.get("permissions"), job.get("permissions")) if p]
    if not blocks:
        print("no permissions: block, so the job gets the default token scope")
    elif mapping(blocks[-1]) != {"contents": "read"} or "write" in repr(blocks):
        print("the permissions are not contents: read alone: %r" % [mapping(b) for b in blocks])
    if len(steps) != 2:
        print("the job has %d steps, expected two" % len(steps))
        return
    checkout, scan = steps
    if checkout.get("uses", ("",))[0] != "actions/checkout@v4":
        print("the first step is not actions/checkout@v4")
    if mapping(checkout.get("with", ("", []))) != {"persist-credentials": "false"}:
        print("the checkout's with: is not persist-credentials: false alone")
    if "uses" in scan or "if" in scan:
        print("the scan step uses an action or has a condition")
    for number, step, minutes in (("first", checkout, "5"), ("second", scan, "10")):
        for key, value in (("continue-on-error", "true"), ("timeout-minutes", minutes)):
            if step.get(key, ("",))[0] != value:
                print("the %s step lacks %s: %s" % (number, key, value))
    if scan.get("run", ("",))[0][:1] not in ("|", ">"):
        print("the scan step's run: is not a block scalar")
    given, designed = s.run_text(scan)
    if not designed:
        print("the scan step's run: is not the designed call with its || echo: %r" % given)


if os.path.isfile(own):
    workflow()
else:
    print("does not exist: .github/workflows/skillspector.yml")

# --- The module: five files -------------------------------------------------------------
module = path(".github", "skillspector")
missing = [n for n in s.FILES if not os.path.isfile(os.path.join(module, n))]
for name in missing:
    print("does not exist: " + s.MODULE + name)
if os.path.isdir(module):
    extra = sorted(set(os.listdir(module)) - set(s.FILES) - {"__pycache__"})
    if extra:
        print("%s holds more than the five files: %r" % (s.MODULE, extra))
held = {n: s.text(os.path.join(module, n)) for n in s.FILES if n not in missing}

version = None
if "pin.txt" in held:
    names = []
    for line in held["pin.txt"].splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        m = re.fullmatch(r"([A-Za-z0-9][A-Za-z0-9._-]*)==([A-Za-z0-9][A-Za-z0-9.+!-]*) "
                         r"--hash=sha256:([0-9a-f]{64})", line)
        if not m:
            print("pin.txt: not name==version with one sha256: %r" % line)
            continue
        names.append(re.sub(r"[-_.]+", "-", m.group(1)).lower())
        if names[-1] == "skillspector":
            version = m.group(2)
    if len(names) != len(set(names)):
        print("pin.txt names a package twice")
    if version is None or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        print("pin.txt has no exact version for skillspector")
    if len(names) < 2:
        print("pin.txt holds the tool alone, without the packages it needs")
    if s.PACKAGE in names:
        print("pin.txt names the made-up package")
for name in ("trial.py", "launch.py"):
    if name in held and (re.search(r"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])", held[name])
                         or (version and version in held[name])):
        print("%s%s is a second place that holds a pin" % (s.MODULE, name))

# --- The committed snapshot: recorded, and made up ----------------------------------------
if "snapshot.sha256" in held and "snapshot.json" in held:
    digest = hashlib.sha256(s.read(os.path.join(module, "snapshot.json"))).hexdigest()
    if held["snapshot.sha256"] != digest + "  snapshot.json\n":
        print("snapshot.sha256 is not the one line '<64 lower-case hex>  snapshot.json' for "
              "the committed snapshot.json: %r" % held["snapshot.sha256"])
if "snapshot.json" in held:
    try:
        records = json.loads(held["snapshot.json"])
    except ValueError:
        records = None
    if not isinstance(records, list) or len(records) != 2 or \
            not all(isinstance(r, dict) for r in records):
        print("snapshot.json is not a list of two records")
    else:
        for ecosystem, given in zip(("PyPI", "npm"), sorted(records, key=lambda r: "'ecosystem': 'npm'" in repr(r))):
            name, summary = given.get("id"), given.get("summary")
            if not isinstance(name, str) or not re.fullmatch(r"SDG-MADE-UP-[A-Za-z0-9-]+", name):
                print("a snapshot record has another id: %r" % (name,))
            if not isinstance(summary, str) or not re.search(r"made[- ]up", summary, re.I):
                print("the summary of %r does not say that it is made up" % (name,))
            if given != s.record(ecosystem, id=name, summary=summary):
                print("the %s record does not have exactly the designed fields: %r"
                      % (ecosystem, given))
        if records[0].get("id") == records[1].get("id"):
            print("both snapshot records have one id")

# --- What the comments and the changelog claim (A152 addendum 3 point 3) --------------
NETWORK = (r"\b(?:without|no) (?:a )?network\b(?! (?:interface|namespace))"
           r"|\bkernel blocks\b|\bblocks the network\b")
EVERY = (r"\bfirst network attempt\b|\b(?:every|any) (?:network )?attempt\b"
         r"|\b(?:attempt|program start)\b[^.]*\bends the run\b")
NO_TOKEN = (r"\bjob\b(?:(?!\bstep\b)[^.;])*?\b(?:gets?|has|holds?|receives?) no (?:token|credential)\b"
            r"|\bno step (?:gets|has|holds|receives|is given) (?:a|an|any) (?:token|credential)\b"
            r"|\b(?:every|each) step\b[^.;]*\b(?:no|without a) (?:token|credential)\b")


def flat(said):
    return " ".join(said.replace("`", "").split()).lower()


said = {}
if "launch.py" in held:
    said[s.MODULE + "launch.py, the text at the top"] = ast.get_docstring(ast.parse(held["launch.py"])) or ""
if "trial.py" in held:
    for node in ast.parse(held["trial.py"]).body:
        if isinstance(node, ast.ClassDef) and node.name == "Sandbox":
            said[s.MODULE + "trial.py, on Sandbox"] = ast.get_docstring(node) or ""
if os.path.isfile(own):
    said["skillspector.yml, its comments"] = " ".join(
        l.lstrip()[1:] for l in s.text(own).split("\n") if l.lstrip().startswith("#"))
for where, words in said.items():
    words = flat(words)
    claim = re.search(NETWORK, words)
    if claim and not (re.search(r"\blocal sockets?\b", words) and re.search(r"\blater step\b", words)):
        print("%s: says '%s' without the limits of the block" % (where, claim.group(0)))
    claim = re.search(EVERY, words)
    if claim and not re.search(r"\bsees\b|\bseen\b|\bnot every\b", words):
        print("%s: says '%s' without saying what is not seen" % (where, claim.group(0)))
    claim = re.search(NO_TOKEN, words)
    if claim:
        print("%s: says '%s', but the job has a token" % (where, claim.group(0)))

entry = re.search(r"(?ms)^- #1171:.*?(?=^- |^## |\Z)", s.text(path("CHANGELOG.md")))
if not entry:
    print("CHANGELOG.md has no entry for #1171")
else:
    words = flat(entry.group(0))
    claims = [x for x in re.split(r"(?<=\.)\s+", words) if re.search(NETWORK, x)]
    wide = [x for x in claims if not re.search(r"\bscan\b", x)]
    if wide and not re.search(r"\bdownload|\bpypi\b", words):
        print("CHANGELOG.md, #1171: says without a network of more than the scan: " + wide[0])
    if claims and "docs/threat-model.md" not in words:
        print("CHANGELOG.md, #1171: claims no network and does not point to docs/threat-model.md")
PARSE
[ $? -eq 0 ] || fail "S1376 — the files could not be read"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "S1376 — $problem"
done < "$SANDBOX/problems"

test_done
