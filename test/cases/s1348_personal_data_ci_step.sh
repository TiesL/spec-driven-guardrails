#!/usr/bin/env bash
# S1348 — CI runs the check in this repository's check job only, report-only,
# on pull requests and pushes, and no shared or adopted file names it (#748
# AC5, AC6, AC8; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT

# --- The boundary: no file that others run names the check ---------------------
ci="$TEST_REPO_ROOT/.github/workflows/ci.yml"
body() { grep -v '^[[:space:]]*#' "$1"; }
for file in "$TEST_REPO_ROOT"/.github/workflows/*.yml "$TEST_REPO_ROOT"/.github/workflows/*.yaml; do
  [ -f "$file" ] || continue
  if grep -q 'workflow_call' <<< "$(body "$file")" && grep -qi 'personal.data' "$file"; then
    fail "S1348 — ${file##*/} can be called by other workflows and names the check"
  fi
done
if grep -q 'workflow_call' <<< "$(body "$ci")"; then
  fail "S1348 — ci.yml has a workflow_call trigger, so another repository could run the check"
fi
grep -qi 'personal.data' "$TEST_REPO_ROOT/.github/workflows/secret-scan.yml" \
  && fail "S1348 — secret-scan.yml names the check"
if grep -rqi 'personal-data' "$TEST_REPO_ROOT/hooks" "$TEST_REPO_ROOT/templates" \
  "$TEST_REPO_ROOT/adopt.sh" "$TEST_REPO_ROOT/check"; then
  fail "S1348 — a hook, a template, adopt.sh or ./check names the check"
fi

# --- The step in the workflow text ----------------------------------------------
# Prints the check job's steps, comments dropped, each preceded by a marker.
mkdir "$SANDBOX/step"
python3 - "$ci" "$SANDBOX/step" > "$SANDBOX/step/problems" <<'PARSE'
import re, sys
path, out = sys.argv[1], sys.argv[2]
lines = [l for l in open(path, encoding="utf-8").read().split("\n") if not l.lstrip().startswith("#")]
job, inside = [], False
for l in lines:
    if re.match(r"^  [A-Za-z0-9_-]+:\s*$", l) or re.match(r"^[A-Za-z]", l):
        inside = l.strip() == "check:"
        continue
    if inside:
        job.append(l)
steps = []
for l in job:
    if re.match(r"^      - ", l):
        steps.append([l.replace("      - ", "        ", 1)])
    elif steps:
        steps[-1].append(l)
def keys(step):
    return {m.group(1): m.group(2).strip() for m in (re.match(r"^        ([A-Za-z-]+):(.*)$", l) for l in step) if m}
named = [i for i, s in enumerate(steps) if keys(s).get("name", "").strip("\"'") == "Personal data report (report-only)"]
if len(named) != 1:
    print("the check job has %d steps named 'Personal data report (report-only)', expected 1" % len(named))
    sys.exit(0)
i = named[0]
step, k = steps[i], keys(steps[i])
if i == 0 or not keys(steps[i - 1]).get("uses", "").startswith("actions/checkout@"):
    print("the step does not come directly after the checkout")
later = [j for j, s in enumerate(steps) if keys(s).get("run") == "./check"]
if not later or later[0] < i:
    print("the step does not come before ./check")
if k.get("continue-on-error") != "true":
    print("the step lacks continue-on-error: true")
if k.get("timeout-minutes") != "5":
    print("the step lacks timeout-minutes: 5")
for banned in ("if", "uses", "shell", "working-directory"):
    if banned in k:
        print("the step has a %s: key" % banned)
if any(re.match(r"^    (if|continue-on-error):", l) for l in job):
    print("the check job itself has if: or continue-on-error:")

def block(key):
    found, result = False, []
    for l in step:
        if re.match(r"^        %s:" % key, l):
            found = True
            rest = l.split(":", 1)[1].strip()
            if rest and not rest.startswith(("|", ">")):
                result.append(rest)
            continue
        if found:
            if l.strip() and not l.startswith("          "):
                break
            result.append(l[10:])
    return result
run = "\n".join(block("run")).rstrip()
env = {}
for l in block("env"):
    m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*):\s*(.*)$", l.strip())
    if m:
        env[m.group(1)] = m.group(2).strip().strip("\"'") if not m.group(2).startswith("${{") else m.group(2).strip()
joined = " ".join(env.values())
for expr in ("github.event.pull_request.base.sha", "github.event.pull_request.head.sha",
             "github.event.before", "github.sha"):
    if expr not in joined:
        print("env: does not pass " + expr)
if "${{" in run:
    print("run: interpolates an expression; values go through env:")
if not re.search(r"\|\|\s*echo\b[^\n]*personal-data: did not run", run):
    print("run: does not end in '|| echo' of a did-not-run line")
if re.search(r"\b(curl|wget|pip|pip3|npm|npx|brew|apt|apt-get|gh|docker)\b", run) or "://" in run:
    print("run: installs, downloads or calls something")
if "secrets." in "\n".join(step) or "github.token" in "\n".join(step):
    print("the step passes a key or token")
open(out + "/run", "w").write(run + "\n")

# The values the step's env: would get for each event. Only context names,
# quoted strings, ==, && and || are read, as GitHub reads them: an empty
# string is false and the operand is returned.
def term(t, ctx):
    t = t.strip()
    if len(t) > 1 and t[0] == t[-1] == "'":
        return t[1:-1]
    if "==" in t:
        left, right = t.split("==", 1)
        return "true" if term(left, ctx) == term(right, ctx) else ""
    if re.match(r"github(\.[A-Za-z_]+)+$", t):
        return ctx.get(t, "")
    raise ValueError(t)
def expression(text, ctx):
    for alternative in text.split("||"):
        result = ""
        for part in alternative.split("&&"):
            result = term(part, ctx)
            if not result:
                break
        if result:
            return result
    return ""
def value(text, ctx):
    return re.sub(r"\$\{\{(.*?)\}\}", lambda m: expression(m.group(1), ctx), text)
# A pull request event also has event.before (the previous head) on a new push,
# and github.sha is the merge commit: neither is the base or the head.
events = {
    "pull_request": {"github.event_name": "pull_request", "github.event.pull_request.base.sha": "@BASE@",
                     "github.event.pull_request.head.sha": "@HEAD@", "github.sha": "3" * 40,
                     "github.event.before": "4" * 40},
    "push": {"github.event_name": "push", "github.event.before": "@BASE@", "github.sha": "@HEAD@"},
}
for event, ctx in events.items():
    with open(out + "/env." + event, "w") as f:
        for name, text in env.items():
            try:
                f.write("%s=%s\n" % (name, value(text, ctx)))
            except Exception:
                print("env: %s is not an expression this case can evaluate" % name)
PARSE
[ $? -eq 0 ] || fail "S1348 — the workflow could not be read"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "S1348 — $problem"
done < "$SANDBOX/step/problems"
[ -s "$SANDBOX/step/run" ] || test_done

# --- The step's own run: text, as the runner would run it ------------------------
pd_require_script S1348
pd_new_repo project
base="$PD_SHA"
mkdir -p "$PD_REPO/.github/personal-data"
cp "$PD_DIR/report.py" "$PD_DIR/allow.tsv" "$PD_REPO/.github/personal-data/"
pd_commit
base="$PD_SHA"
pd_write "new.txt" "$PD_MAIL"
pd_commit
head="$PD_SHA"

# step <event>: runs the step's text with that event's env. Sets PD_OUT/PD_STATUS.
step() {
  local assignments=() line
  while IFS= read -r line; do
    line="${line//@BASE@/$base}"
    assignments+=("${line//@HEAD@/$head}")
  done < "$SANDBOX/step/env.$1"
  PD_OUT="$(cd "$PD_REPO" && env GITHUB_ACTIONS=true GITHUB_EVENT_NAME="$1" \
    ${assignments[@]+"${assignments[@]}"} bash -e "$SANDBOX/step/run" 2>&1)"
  PD_STATUS=$?
  PD_ERR=""
}

done_line="$(pd_done 0 0 1 0)"
for event in pull_request push; do
  step "$event"
  [ "$PD_STATUS" -eq 0 ] || fail "S1348 $event — the step's text exits $PD_STATUS with a finding"
  grep -qxF "$(pd_finding new.txt 1 email)" <<< "$PD_OUT" \
    || fail "S1348 $event — the added line is not reported: $PD_OUT"
  grep -qxF "$done_line" <<< "$PD_OUT" || fail "S1348 $event — no done line: $PD_OUT"
  grep -qxF "::notice::$done_line" <<< "$PD_OUT" || fail "S1348 $event — no annotation: $PD_OUT"
done

# A script that fails, and a script that is not there, leave the step green and
# say so, with no count.
quiet() {
  step pull_request
  [ "$PD_STATUS" -eq 0 ] || fail "S1348 $1 — the step's text exits $PD_STATUS"
  grep -q '^personal-data: did not run' <<< "$PD_OUT" || fail "S1348 $1 — no did-not-run line: $PD_OUT"
  case "$PD_OUT" in
    *"personal-data: done"*|*"email="*) fail "S1348 $1 — a count appears: $PD_OUT" ;;
  esac
}
printf '%s\n' "broken row" > "$PD_REPO/.github/personal-data/allow.tsv"
quiet "failing check"
rm "$PD_REPO/.github/personal-data/report.py"
quiet "missing script"

test_done
