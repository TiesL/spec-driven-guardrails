#!/usr/bin/env bash
# S1359 — The trial has a workflow of its own with a read-only, credential-free
# job; its pin and sample have the designed form; nothing else runs it (#1170
# AC1-AC5, AC7; A148 D1-D3).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# Prints one line per problem. It writes the trial step's run: text to
# $SANDBOX/run only when that text is exactly the designed call, so that the
# part below can never run an install or a download.
python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'PARSE'
import glob, os, re, sys
root, sandbox = sys.argv[1], sys.argv[2]


def path(*parts):
    return os.path.join(root, *parts)


def text(name):
    with open(name, encoding="utf-8", errors="replace") as f:
        return f.read()


# --- The boundary: no other workflow and nothing local names the trial --------
workflows = sorted(glob.glob(path(".github", "workflows", "*.yml"))
                   + glob.glob(path(".github", "workflows", "*.yaml")))
for name in workflows:
    if os.path.basename(name) != "zizmor.yml" and "zizmor" in text(name).lower():
        print("%s names the trial" % os.path.relpath(name, root))
local = [path("check"), path("test", "run.sh")] + glob.glob(path("*.sh"))
for top in ("hooks", "templates", "adapters", "settings", "lib"):
    for directory, _, names in os.walk(path(top)):
        local += [os.path.join(directory, n) for n in names if not n.endswith(".pyc")]
for name in local:
    if os.path.isfile(name) and "zizmor" in text(name).lower():
        print("%s names the trial: a local or adopted file must not" % os.path.relpath(name, root))
for name in (".github/zizmor.yml", ".github/zizmor.yaml", "zizmor.yml", "zizmor.yaml"):
    if os.path.exists(path(name)):
        print("%s is a configuration file for the tool" % name)
for name in workflows:
    if re.search(r"zizmor:\s*ignore", text(name)):
        print("%s holds an ignore comment for the tool" % os.path.relpath(name, root))


# --- The workflow ---------------------------------------------------------------
def children(lines, indent):
    """Splits lines into (key, inline value, block) at one indent."""
    found = []
    for l in lines:
        m = re.match(r"^ {%d}(?! )[\"']?([A-Za-z_-]+)[\"']?:(.*)$" % indent, l)
        if m:
            found.append((m.group(1), re.sub(r"(^|\s)#.*$", "", m.group(2)).strip(), []))
        elif found:
            found[-1][2].append(l)
    return found


def mapping(entry):
    """A one-level block mapping as {key: value}."""
    inline, block = entry
    if inline:
        return {"(inline)": inline}
    result = {}
    for l in block:
        key, _, value = l.strip().partition(":")
        result[key] = re.sub(r"(^|\s)#.*$", "", value).strip().strip("\"'")
    return result


def workflow(name):
    lines = [l.rstrip() for l in text(name).split("\n")
             if l.strip() and not l.lstrip().startswith("#")]
    body = "\n".join(lines)
    for banned, what in ((r"(?m)^\s*(- )?env:", "an env: key"), (r"secrets", "secrets"),
                         (r"github\.token", "github.token"), (r"\$\{\{", "an expression"),
                         (r"workflow_call", "workflow_call"),
                         (r"pull_request_target", "pull_request_target"),
                         (r"(?m)^\s*paths(-ignore)?:", "a paths filter")):
        if re.search(banned, body):
            print("zizmor.yml holds " + what)
    top = {k: (v, b) for k, v, b in children(lines, 0)}

    inline, block = top.get("on", ("", []))
    if inline:
        triggers = [t.strip() for t in inline.strip("[]").split(",") if t.strip()]
    else:
        triggers = [k for k, _, _ in children(block, 2)] or \
                   [l.strip().lstrip("- ") for l in block]
    if triggers != ["pull_request"]:
        print("the triggers are %r, expected pull_request only" % triggers)

    jobs = children(top.get("jobs", ("", []))[1], 2)
    if len(jobs) != 1:
        print("zizmor.yml has %d jobs, expected one" % len(jobs))
        return
    job = {k: (v, b) for k, v, b in children(jobs[0][2], 4)}
    for key, value in (("runs-on", "ubuntu-latest"), ("timeout-minutes", "15")):
        if job.get(key, ("",))[0] != value:
            print("the job lacks %s: %s" % (key, value))
    for key in ("uses", "if", "container", "services", "strategy"):
        if key in job:
            print("the job has a %s: key" % key)
    blocks = [p for p in (top.get("permissions"), job.get("permissions")) if p]
    if not blocks:
        print("no permissions: block, so the job gets the default token scope")
    else:
        if mapping(blocks[-1]) != {"contents": "read"}:
            print("the job's permissions are not contents: read alone: %r" % mapping(blocks[-1]))
        for block in blocks:
            if "write" in repr(block):
                print("a write permission")

    steps = []
    for l in job.get("steps", ("", []))[1]:
        if l.startswith("      - "):
            steps.append(["        " + l[8:]])
        elif steps:
            steps[-1].append(l)
    if len(steps) != 2:
        print("the job has %d steps, expected two" % len(steps))
        return
    checkout, scan = [{k: (v, b) for k, v, b in children(s, 8)} for s in steps]
    if checkout.get("uses", ("",))[0] != "actions/checkout@v4":
        print("the first step is not actions/checkout@v4")
    if mapping(checkout.get("with", ("", []))) != {"persist-credentials": "false"}:
        print("the checkout's with: is not persist-credentials: false alone")
    if "uses" in scan:
        print("the scan step uses an action")
    for number, step in (("first", checkout), ("second", scan)):
        for key, value in (("continue-on-error", "true"), ("timeout-minutes", "5")):
            if step.get(key, ("",))[0] != value:
                print("the %s step lacks %s: %s" % (number, key, value))

    inline, block = scan.get("run", ("", []))
    if not inline or inline[0] in "|>":
        joiner = " " if inline.startswith(">") else "\n"
        inline = joiner.join(l.strip() for l in block)
    elif inline[0] not in "'\"" and ": " in inline:
        print("run: on one line holds ': ', which GitHub cannot read; use a block")
    run = " ".join(inline.replace("\\\n", " ").split())
    designed = (r"python3 -I \.github/zizmor/trial\.py \|\| echo "
                r"(['\"])::warning::zizmor-trial: did not run[^'\"$`\\]*\1")
    if re.fullmatch(designed, run):
        # The text itself, line breaks included, is what the runner gets.
        with open(os.path.join(sandbox, "run"), "w") as f:
            f.write(inline + "\n")
    else:
        print("the scan step's run: is not the designed call with its || echo: %r" % run)


if os.path.isfile(path(".github", "workflows", "zizmor.yml")):
    workflow(path(".github", "workflows", "zizmor.yml"))
else:
    print("does not exist: .github/workflows/zizmor.yml")

# --- The module: three files, one pin -------------------------------------------
module = path(".github", "zizmor")
names = ("trial.py", "pin.tsv", "sample.yml")
missing = [n for n in names if not os.path.isfile(os.path.join(module, n))]
for name in missing:
    print("does not exist: .github/zizmor/" + name)
if os.path.isdir(module):
    extra = sorted(set(os.listdir(module)) - set(names) - {"__pycache__"})
    if extra:
        print(".github/zizmor/ holds more than the three files: %r" % extra)

pin = {}
if "pin.tsv" not in missing:
    rows = text(os.path.join(module, "pin.tsv")).split("\n")
    if rows and rows[-1] == "":
        rows.pop()
    cells = [r.split("\t") for r in rows]
    if len(cells) != 4 or any(len(c) != 2 or not c[1] for c in cells) \
            or sorted(c[0] for c in cells) != ["member", "sha256", "url", "version"]:
        print("pin.tsv is not one tab-separated row each for version, url, sha256 and member")
    else:
        pin = dict(cells)
        if not re.fullmatch(r"v?[0-9]+\.[0-9]+\.[0-9]+", pin["version"]):
            print("the pinned version is not exact")
        if not re.fullmatch(r"[0-9a-fA-F]{64}", pin["sha256"]):
            print("the pinned sha256 is not 64 hexadecimal digits")
        if not pin["url"].startswith("https://github.com/"):
            print("the pinned url does not start with https://github.com/")
        if pin["version"] not in pin["url"]:
            print("the pinned url does not hold the pinned version")
        if pin["member"] != "zizmor":
            print("the pinned member is not zizmor")
others = [os.path.join(module, "trial.py"), os.path.join(module, "sample.yml"),
          path(".github", "workflows", "zizmor.yml")]
for name in others:
    if not os.path.isfile(name):
        continue
    body = text(name)
    if re.search(r"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])", body) \
            or "releases/download" in body or (pin and pin["version"].lstrip("v") in body):
        print("%s is a second place that holds the pin" % os.path.relpath(name, root))

# --- The planted sample ----------------------------------------------------------
if "sample.yml" not in missing:
    sample = text(os.path.join(module, "sample.yml"))
    for name in workflows:
        if os.path.basename(name) == "sample.yml" or text(name) == sample:
            print("the sample is among the workflows GitHub runs: " + os.path.basename(name))
    if not re.search(r"(?m)^permissions:\s*\{\}\s*(#.*)?$", sample):
        print("sample.yml lacks a top-level permissions: {}")
    if not re.search(r"(?m)^on:", sample) or not re.search(r"(?m)^jobs:", sample):
        print("sample.yml is not a workflow (no on: or jobs:)")
    last = (sample.splitlines() or [""])[-1]
    if not re.match(r"^\s*- run:.*\$\{\{\s*github\.event\.issue\.title\s*\}\}", last):
        print("the last line of sample.yml is not the run: step with the issue title: %r" % last)
    if "secrets" in sample:
        print("sample.yml names secrets")
PARSE
[ $? -eq 0 ] || fail "S1359 — the files could not be read"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "S1359 — $problem"
done < "$SANDBOX/problems"

# --- The step's own text, with the script missing --------------------------------
if [ -s "$SANDBOX/run" ]; then
  mkdir "$SANDBOX/empty"
  out="$(cd "$SANDBOX/empty" && bash -e "$SANDBOX/run" < /dev/null 2> /dev/null)"
  status=$?
  [ "$status" -eq 0 ] || fail "S1359 — with trial.py missing the step exits $status, expected 0"
  grep -q '^::warning::zizmor-trial: did not run' <<< "$out" \
    || fail "S1359 — with trial.py missing the step does not say did not run: $out"
  case "$out" in
    *"zizmor-trial: done"*) fail "S1359 — with trial.py missing the step shows a done line" ;;
  esac
fi

test_done
