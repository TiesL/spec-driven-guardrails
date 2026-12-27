#!/usr/bin/env bash
# S1368 — the shard report runs in a workflow of its own after CI macOS, holds no write permission, never turns a
# run red, and reads nothing from the run it reports on but its timing artifacts (#885 AC4, AC6, AC8; A150
# decision 4).
# Covers: F43
#
# Seam: the workflow text, read as nested YAML of the subset the workflows use, and its report step's own run: text
# executed with a temporary summary file. Arguments (the suite gives none): another workflow file, another script.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT
yml="${1:-$TEST_REPO_ROOT/.github/workflows/macos-shard-report.yml}"
script="${2:-$TEST_REPO_ROOT/test/shard-report.sh}"
if [ -L "$yml" ] || [ ! -f "$yml" ]; then
  fail "S1368 — .github/workflows/macos-shard-report.yml does not exist as a regular file"
  test_done
fi
W="$SANDBOX/wf"
mkdir -p "$W"

cat > "$SANDBOX/read.py" <<'PY'
import re, sys
path, out, temp = sys.argv[1:]
raw = open(path, encoding="utf-8").read().split("\n")

def indent(line):
    return len(line) - len(line.lstrip(" "))

def skip(i):
    while i < len(raw) and (not raw[i].strip() or raw[i].lstrip().startswith("#")):
        i += 1
    return i

def scalar(text):
    text = text.strip()
    if text[:1] in ("'", '"'):
        return text[1:text.index(text[0], 1)]
    text = re.sub(r"\s+#.*$", "", text)
    if text.startswith("["):
        return [scalar(x) for x in text[1:-1].split(",") if x.strip()]
    return text

def block(i, ind):
    if raw[i].lstrip().startswith("- "):
        items = []
        while i < len(raw) and indent(raw[i]) == ind and raw[i].lstrip().startswith("- "):
            rest = raw[i].lstrip()[2:]
            if re.match(r"^[A-Za-z_][\w-]*:(\s|$)", rest):
                raw[i] = " " * (ind + 2) + rest
                value, i = block(i, ind + 2)
            else:
                value, i = scalar(rest), skip(i + 1)
            items.append(value)
        return items, i
    result = {}
    while i < len(raw) and indent(raw[i]) == ind and not raw[i].lstrip().startswith("- "):
        found = re.match(r"^([A-Za-z_][\w-]*|\"[^\"]*\"|'[^']*'):(?:\s+(.*))?$", raw[i].strip())
        if not found:
            raise ValueError("line %d is not read: %r" % (i + 1, raw[i]))
        key, value = found.group(1).strip("\"'"), (found.group(2) or "").strip()
        if key in result:
            raise ValueError("duplicate key " + key)
        if value.startswith(("|", ">")):
            j, body = i + 1, []
            while j < len(raw) and (not raw[j].strip() or indent(raw[j]) > ind):
                body.append(raw[j])
                j += 1
            cut = min([indent(x) for x in body if x.strip()] or [0])
            text = "\n".join(x[cut:] for x in body).rstrip()
            result[key] = text.replace("\n", " ") if value.startswith(">") else text
            i = skip(j)
        elif value and not value.startswith("#"):
            result[key] = scalar(value)
            i = skip(i + 1)
        else:
            i = skip(i + 1)
            if i < len(raw) and (indent(raw[i]) > ind or (indent(raw[i]) == ind and raw[i].lstrip().startswith("- "))):
                result[key], i = block(i, indent(raw[i]))
            else:
                result[key] = None
    return result, i

def problem(message):
    print(message)

try:
    doc, end = block(skip(0), 0)
    if end < len(raw):
        raise ValueError("stopped at line %d" % (end + 1))
except Exception as error:
    problem("the workflow could not be read: %s" % error)
    sys.exit(0)

def get(node, *keys):
    for key in keys:
        node = node.get(key) if isinstance(node, dict) else None
    return node

run_name = doc.get("run-name") or ""
for part in ("event", "head_branch", "id"):
    if not re.search(r"github\.event\.workflow_run\.%s(?![\w.])" % part, run_name):
        problem("run-name does not give the triggering run's " + part)
triggers = doc.get("on")
if not isinstance(triggers, dict) or list(triggers) != ["workflow_run"]:
    problem("the one trigger is not workflow_run: %r" % (triggers,))
else:
    spec = triggers["workflow_run"] or {}
    if spec != {"workflows": ["CI macOS"], "types": ["completed"]}:
        problem("workflow_run is not exactly workflows [CI macOS], types [completed]: %r" % (spec,))
jobs = doc.get("jobs") or {}
if list(jobs) != ["shard-report"]:
    problem("the jobs are %r, expected one job shard-report" % list(jobs))
    sys.exit(0)
job = jobs["shard-report"]
if job.get("runs-on") != "ubuntu-latest":
    problem("the job does not run on ubuntu-latest")
if job.get("continue-on-error") != "true":
    problem("the job lacks continue-on-error: true")
if "if" in job or "needs" in job:
    problem("the job has if: or needs:")
wanted = {"contents": "read", "actions": "read"}
effective = job.get("permissions", doc.get("permissions"))
if effective != wanted:
    problem("the job's permissions are %r, expected exactly contents: read and actions: read" % (effective,))
if "permissions" in doc and doc["permissions"] != wanted and doc["permissions"] not in ({}, {"contents": "read"}):
    problem("the workflow-level permissions grant more: %r" % (doc["permissions"],))
text = "\n".join(x for x in raw if not x.lstrip().startswith("#"))
if "secrets." in text:
    problem("the workflow passes a secret")

steps = job.get("steps") or []
for number, step in enumerate(steps, 1):
    if step.get("continue-on-error") != "true":
        problem("step %d lacks continue-on-error: true" % number)
    if step.get("timeout-minutes") != "5":
        problem("step %d lacks timeout-minutes: 5" % number)
    if "${{" in (step.get("run") or ""):
        problem("step %d interpolates an expression into run:; values go through env:" % number)

def uses(prefix):
    return [(i, s) for i, s in enumerate(steps) if str(s.get("uses", "")).startswith(prefix)]

checkouts = uses("actions/checkout@")
if len(checkouts) != 1 or checkouts[0][1]["uses"] != "actions/checkout@v4":
    problem("there is not exactly one actions/checkout@v4 step")
for _, step in checkouts:
    for banned in ("ref", "repository", "path"):
        if banned in (step.get("with") or {}):
            problem("the checkout sets %s:, so it may not be the default branch in place" % banned)
reports = [(i, s) for i, s in enumerate(steps) if "test/shard-report.sh" in (s.get("run") or "")]
downloads = uses("actions/download-artifact@")
uploads = uses("actions/upload-artifact@")
if len(reports) != 1 or len(downloads) != 1 or len(uploads) != 1:
    problem("expected one report step, one download and one upload; found %d, %d, %d"
            % (len(reports), len(downloads), len(uploads)))
    sys.exit(0)
(r_at, report), (d_at, download), (u_at, upload) = reports[0], downloads[0], uploads[0]
if not (checkouts and checkouts[0][0] < r_at and d_at < r_at < u_at):
    problem("the order is not checkout and download, then the report, then the upload")
got = download.get("with") or {}
if download["uses"] != "actions/download-artifact@v4":
    problem("the download is not actions/download-artifact@v4")
for key, value in (("run-id", "${{ github.event.workflow_run.id }}"), ("github-token", "${{ github.token }}"),
                   ("pattern", "macos-timings-shard-*")):
    if got.get(key) != value:
        problem("the download's %s is %r, expected %s" % (key, got.get(key), value))
if not str(got.get("path", "")).startswith("${{ runner.temp }}/"):
    problem("the artifacts are not downloaded below runner.temp, outside the checkout")
sent = upload.get("with") or {}
if upload["uses"] != "actions/upload-artifact@v4" or sent.get("name") != "macos-case-times-candidate":
    problem("the candidate is not uploaded by actions/upload-artifact@v4 as macos-case-times-candidate")
if sent.get("retention-days") != "30":
    problem("the candidate is not kept 30 days")
run = report.get("run") or ""
if not re.search(r"\|\|\s*echo\s+'::warning::shard report did not run'", run):
    problem("the report step does not end a failed script in || echo '::warning::shard report did not run'")
if "if" in report:
    problem("the report step has if:")

env = {}
for place in (doc, job, report):
    env.update(place.get("env") or {})
def value(text):
    text = str(text).replace("${{ runner.temp }}", temp)
    if "${{" in text:
        problem("the report step needs an expression other than runner.temp: " + text)
    return text
with open(out + "/env", "w") as f:
    for name, text_value in env.items():
        f.write("%s=%s\n" % (name, value(text_value)))
open(out + "/run", "w").write(run + "\n")
open(out + "/download", "w").write(value(got.get("path", "")) + "\n")
open(out + "/upload", "w").write(value(sent.get("path", "")) + "\n")
PY
RT="$W/rt"
python3 -I "$SANDBOX/read.py" "$yml" "$W" "$RT" > "$W/problems" 2>&1 || fail "S1368 — the workflow could not be read: $(cat "$W/problems")"
while IFS= read -r line; do
  [ -z "$line" ] || fail "S1368 — $line"
done < "$W/problems"
[ -s "$W/run" ] || test_done

# The report step's run: text, as the runner starts it (bash -e), in a directory that holds only the script.
download="$(cat "$W/download")"
# step <label> <real|stub|failing|missing|silent>: status in $W/<label>.rc, output in .out, summary in .summary.
step() {
  local label="$1" kind="$2" line assignments=()
  rm -rf "$RT" "$W/repo"
  mkdir -p "$W/repo/test" "$RT"
  printf 'PRIOR\n' > "$W/$label.summary"
  case "$kind" in
    real) cp "$script" "$W/repo/test/shard-report.sh" 2>/dev/null ;;
    stub)
      cat > "$W/repo/test/shard-report.sh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$STUB_ARGS"
mkdir -p "$3"
echo STUB-SUMMARY > "$3/summary.md"
printf 'x\t1\n' > "$3/macos-case-times.tsv"
SH
      ;;
    failing) printf 'exit 1\n' > "$W/repo/test/shard-report.sh" ;;
    silent) printf 'exit 0\n' > "$W/repo/test/shard-report.sh" ;;
    missing) ;;
  esac
  [ -d "$W/$label.input" ] && { mkdir -p "$download"; cp -R "$W/$label.input/." "$download/"; }
  while IFS= read -r line; do assignments+=("$line"); done < "$W/env"
  (cd "$W/repo" && env GITHUB_STEP_SUMMARY="$W/$label.summary" RUNNER_TEMP="$RT" GITHUB_WORKSPACE="$W/repo" \
    STUB_ARGS="$W/$label.args" ${assignments[@]+"${assignments[@]}"} bash -e "$W/run") > "$W/$label.out" 2>&1
  echo "$?" > "$W/$label.rc"
}

# The real script on three complete timing files where the download puts them.
for n in 0 1 2; do
  mkdir -p "$W/real.input/macos-timings-shard-$n"
  printf 'sdg.test-timings/1\nshard=%s\nfilter=\nselected=1\nrun=777001\nattempt=1\ncommit=%s\nstarted_utc=2026-12-20T10:00:00Z\ncase\tx%s\t%s\t2.000\t1.000\t0\tyes\ncomplete=yes\n' \
    "$n" 1111111111111111111111111111111111111111 "$n" "$n" > "$W/real.input/macos-timings-shard-$n/macos-timings-shard-$n.tsv"
done
step real real
[ "$(cat "$W/real.rc")" = 0 ] || fail "S1368 real script — the step exits $(cat "$W/real.rc"): $(head -3 "$W/real.out")"
grep -q '777001' "$W/real.summary" && grep -q 'balanced' "$W/real.summary" \
  || fail "S1368 real script — the job summary does not hold the report of the downloaded files: $(head -5 "$W/real.summary" | tr '\n' '~'); $(head -3 "$W/real.out" | tr '\n' '~')"
grep -qx PRIOR "$W/real.summary" || fail 'S1368 real script — the step overwrote the summary instead of appending'
if grep -q 'did not run' "$W/real.out"; then fail 'S1368 real script — the step says the report did not run'; fi

step stub stub
[ "$(cat "$W/stub.rc")" = 0 ] || fail "S1368 stub — the step exits $(cat "$W/stub.rc")"
grep -qx STUB-SUMMARY "$W/stub.summary" && grep -qx PRIOR "$W/stub.summary" \
  || fail 'S1368 stub — summary.md was not appended to the job summary'
if [ -f "$W/stub.args" ]; then
  args=()
  while IFS= read -r line; do args+=("$line"); done < "$W/stub.args"
  [ "${args[0]:-}" = report ] && [ "${#args[@]}" -eq 3 ] || fail "S1368 stub — the script was not called as report <timings> <out>: ${args[*]}"
  [ "${args[1]:-}" = "$download" ] || fail "S1368 stub — the script reads ${args[1]:-nothing}, not the download's path $download"
  [ "$(cat "$W/upload")" = "${args[2]:-}/macos-case-times.tsv" ] || fail "S1368 stub — the upload path $(cat "$W/upload") is not the candidate the script writes"
else
  fail 'S1368 stub — test/shard-report.sh was not run'
fi

# A script that fails, or is not there, leaves the step green with the warning.
for kind in failing missing; do
  step "$kind" "$kind"
  [ "$(cat "$W/$kind.rc")" = 0 ] || fail "S1368 $kind script — the step exits $(cat "$W/$kind.rc"): $(head -3 "$W/$kind.out")"
  grep -qx '::warning::shard report did not run' "$W/$kind.out" || fail "S1368 $kind script — no '::warning::shard report did not run' line"
  [ "$(cat "$W/$kind.summary")" = PRIOR ] || fail "S1368 $kind script — something was added to the summary"
done
step silent silent
[ "$(cat "$W/silent.rc")" = 0 ] || fail "S1368 no summary.md — the step exits $(cat "$W/silent.rc")"

test_done
