#!/usr/bin/env bash
# test/shard-report.sh — reads the timing files that test/run.sh writes (TEST_TIMINGS_OUT, A150): the balance of the
# three macOS shards, and a weights file for test/macos-case-times.tsv. docs/macos-shard-balance.md has the rules.
#
# Usage:
#   test/shard-report.sh report <timings-dir> <out-dir>
#       Writes <out-dir>/summary.md, and <out-dir>/macos-case-times.tsv for a complete run only. Prints one
#       ::warning:: line on drift. Exit 0 whenever the summary is written.
#   test/shard-report.sh weights <out-file> <run-dir> <run-dir> <run-dir>
#       Writes the median CPU time per case over three complete runs. Exit 1 when a run is refused; <out-file> is
#       then left as it was.
# Exit 2 on usage or an internal fault.
#
# It reads only the files it is given: no gh, git, network, clock or environment. The files may come from a fork's
# run, so only validated values and fixed texts are printed. Bash 3.2 and Python 3.9 compatible.

command -v python3 >/dev/null 2>&1 || { echo "test/shard-report.sh: python3 is not available" >&2; exit 2; }
exec python3 -I - "$@" <<'PY'
import os
import re
import sys
from fractions import Fraction

# Drift is a largest shard CPU sum above this factor of the mean of the three; exactly at it is not drift.
THRESHOLD = Fraction(5, 4)
SHARDS = ("0", "1", "2")
SLOWEST = 75
CANDIDATE = "macos-case-times.tsv"
USAGE = ("usage: test/shard-report.sh report <timings-dir> <out-dir>\n"
         "       test/shard-report.sh weights <out-file> <run-dir> <run-dir> <run-dir>")

HEADER = (
    ("shard", r"[012]|all"),
    ("filter", r"[A-Za-z0-9._?-]*"),
    ("selected", r"[0-9]{1,9}"),
    ("run", r"[0-9]{1,20}|absent"),
    ("attempt", r"[0-9]{1,9}|absent"),
    ("commit", r"[0-9a-f]{40}|absent"),
    ("started_utc", r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z|absent"),
)
SECONDS = r"([0-9]{1,9}\.[0-9]{3}|absent)"
ROW = re.compile(r"case\t([A-Za-z0-9._-]+)\t([012])\t" + SECONDS + "\t" + SECONDS + r"\t([0-9]{1,3})\t(yes|no)")
ARTIFACT = re.compile(r"macos-timings-shard-([012])\.tsv")


def milliseconds(text):
    return None if text == "absent" else int(text.replace(".", ""))


def parse(path):
    """The timing file as a dict, or None when it cannot be read as one."""
    if not os.path.isfile(path):
        return None
    try:
        with open(path, "rb") as handle:
            text = handle.read().decode("ascii")
    except (OSError, UnicodeDecodeError):
        return None
    if not text.endswith("\n"):
        return None
    lines = text[:-1].split("\n")
    if len(lines) < 1 + len(HEADER) or lines[0] != "sdg.test-timings/1":
        return None
    data = {"complete": None, "cases": {}}
    for line, (key, form) in zip(lines[1:], HEADER):
        name, separator, value = line.partition("=")
        if name != key or not separator or not re.fullmatch(form, value):
            return None
        data[key] = value
    body = lines[1 + len(HEADER):]
    if body and body[-1] in ("complete=yes", "complete=no"):
        data["complete"] = body.pop()[len("complete="):]
    for line in body:
        found = ROW.fullmatch(line)
        if not found:
            return None
        name, shard, wall, cpu, code, weighted = found.groups()
        if name in data["cases"] or data["shard"] not in ("all", shard):
            return None
        data["cases"][name] = {"shard": shard, "wall": milliseconds(wall), "cpu": milliseconds(cpu),
                               "weighted": weighted == "yes"}
    return data


def read_run(directory):
    """Every *.tsv below the directory, as (files per shard, problems). A directory that is not there is empty."""
    paths = []
    for root, _, names in os.walk(directory):
        paths.extend(os.path.join(root, name) for name in names if name.endswith(".tsv"))
    shards = {shard: [] for shard in SHARDS}
    unreadable = {shard: 0 for shard in SHARDS}
    problems = []
    for path in sorted(paths):
        data = parse(path)
        if data is None:
            # The name is untrusted too: only its digit is used.
            named = ARTIFACT.fullmatch(os.path.basename(path))
            if named:
                unreadable[named.group(1)] += 1
            else:
                problems.append("a file is unreadable (shard unknown)")
        elif data["shard"] == "all":
            problems.append("a file covers an unsharded run, not one shard")
        else:
            shards[data["shard"]].append(data)
    first = None
    for shard in SHARDS:
        files = shards[shard]
        count = len(files) + unreadable[shard]
        if count == 0:
            problems.append("shard %s: missing" % shard)
        if unreadable[shard]:
            problems.append("shard %s: unreadable" % shard)
        if count > 1:
            problems.append("shard %s: two files or more" % shard)
        for data in files:
            if data["filter"]:
                problems.append("shard %s: filtered (a name fragment selected its cases)" % shard)
            if data["complete"] != "yes" or len(data["cases"]) != int(data["selected"]):
                problems.append("shard %s: incomplete" % shard)
            if first is None:
                first = (shard, data["run"], data["commit"])
            elif (data["run"], data["commit"]) != first[1:]:
                problems.append("shard %s: mixed run (its run or commit differs from shard %s)" % (shard, first[0]))
    seen = {}
    twice = []
    for shard in SHARDS:
        for data in shards[shard]:
            for name in sorted(data["cases"]):
                if seen.setdefault(name, shard) != shard:
                    twice.append("shard %s and shard %s: case %s is in two files" % (seen[name], shard, name))
    problems.extend(twice[:10])
    return shards, problems


def seconds(ms):
    return "%d.%03d" % divmod(ms, 1000)


def ratio(part, total):
    """Three times part over total, three decimals, rounded up."""
    return seconds(-(-3 * part * 1000 // total))


def agreed(files, key):
    values = sorted({data[key] for data in files})
    if not values:
        return "unknown"
    return values[0] if len(values) == 1 else "mixed"


def date_of(files):
    dates = sorted(data["started_utc"][:10] for data in files if data["started_utc"] != "absent")
    return dates[0] if dates else "absent"


def all_cases(shards):
    cases = {}
    for shard in SHARDS:
        for data in shards[shard]:
            cases.update(data["cases"])
    return cases


def weights_text(comments, weights):
    rows = sorted(weights.items(), key=lambda item: (-item[1], item[0]))
    return "".join("# %s\n" % line for line in comments) + "".join("%s\t%d\n" % row for row in rows)


def write(path, text):
    with open(path, "w", encoding="ascii", newline="\n") as handle:
        handle.write(text)


UNIT = "Unit: cpu_ms (CPU milliseconds). Rows are case_name<TAB>cpu_ms."


def report(timings, out):
    os.makedirs(out, exist_ok=True)
    candidate = os.path.join(out, CANDIDATE)
    if os.path.lexists(candidate):
        os.remove(candidate)
    shards, problems = read_run(timings)
    files = [data for shard in SHARDS for data in shards[shard]]
    # One file per shard is shown; a shard with two has no figures.
    shown = {shard: shards[shard][0] for shard in SHARDS if len(shards[shard]) == 1}
    sums = {shard: sum(c["cpu"] or 0 for c in data["cases"].values()) for shard, data in shown.items()}
    total = sum(sums.values())
    if not problems and total == 0:
        problems.append("the total CPU time of the three shards is 0")
    complete = not problems

    lines = ["## macOS shard report", "",
             "- Run: %s" % agreed(files, "run"),
             "- Commit: %s" % agreed(files, "commit"),
             "- Date: %s" % date_of(files), ""]
    warning = None
    if not complete:
        lines += ["**Verdict: no verdict.** The data is not one complete run of the three shards.", ""]
        lines += ["- %s" % problem for problem in problems]
    else:
        largest = max(SHARDS, key=lambda shard: (sums[shard], -int(shard)))
        limit = "%.2f" % float(THRESHOLD)
        if Fraction(3 * sums[largest], total) > THRESHOLD:
            text = "shard %s CPU sum is %s times the mean of the three (threshold %s)" % (
                largest, ratio(sums[largest], total), limit)
            lines.append("**Verdict: drift.** The CPU sum of %s." % text.replace(" CPU sum", "", 1))
            warning = "::warning::macOS shard drift: " + text
        else:
            lines.append("**Verdict: balanced.** No shard CPU sum is above %s times the mean of the three." % limit)

    partial = "" if complete else " (partial: readable files only)"
    lines += ["", "### Per shard%s" % partial, "",
              "| shard | cases | wall sum (s) | CPU sum (s) | CPU sum / mean | cases without CPU time "
              "| cases without weight | their CPU sum (s) |",
              "| --- | --- | --- | --- | --- | --- | --- | --- |"]
    for shard in SHARDS:
        if shard not in shown:
            continue
        cases = shown[shard]["cases"].values()
        unweighted = [c for c in cases if not c["weighted"]]
        lines.append("| %s | %d | %s | %s | %s | %d | %d | %s |" % (
            shard, len(cases), seconds(sum(c["wall"] or 0 for c in cases)), seconds(sums[shard]),
            ratio(sums[shard], total) if complete else "-",
            sum(1 for c in cases if c["cpu"] is None), len(unweighted),
            seconds(sum(c["cpu"] or 0 for c in unweighted))))

    cases = all_cases(shards)
    timed = sorted((name for name in cases if cases[name]["cpu"] is not None),
                   key=lambda name: (-cases[name]["cpu"], name))
    lines += ["", "### %d slowest cases by CPU time%s" % (SLOWEST, partial), "",
              "| case | wall (s) | CPU (s) | shard |",
              "| --- | --- | --- | --- |"]
    for name in timed[:SLOWEST]:
        case = cases[name]
        wall = "absent" if case["wall"] is None else seconds(case["wall"])
        lines.append("| %s | %s | %s | %s |" % (name, wall, seconds(case["cpu"]), case["shard"]))
    write(os.path.join(out, "summary.md"), "\n".join(lines) + "\n")

    if complete:
        write(candidate, weights_text(
            ["macOS case CPU times: candidate from one complete run, written by test/shard-report.sh report.",
             "run %s, commit %s, date %s" % (agreed(files, "run"), agreed(files, "commit"), date_of(files)),
             UNIT,
             "One run is not a rebalance source: use test/shard-report.sh weights on three complete main runs."],
            {name: cases[name]["cpu"] for name in timed}))
    if warning:
        print(warning)
    return 0


def refuse(who, why):
    print("test/shard-report.sh: refused: %s: %s" % (who, why), file=sys.stderr)
    return 1


def weights(out, directories):
    runs = []
    for directory in directories:
        shards, problems = read_run(directory)
        files = [data for shard in SHARDS for data in shards[shard]]
        run = agreed(files, "run")
        who = "%s (run %s)" % (directory, run)
        if problems:
            return refuse(who, "not one complete run: " + "; ".join(problems))
        if run == "absent":
            return refuse(who, "its run id is absent")
        if any(int(run) == int(other["run"]) for other in runs):
            return refuse(who, "the same run is given twice; three different runs are needed")
        runs.append({"run": run, "commit": agreed(files, "commit"), "date": date_of(files),
                     "cases": all_cases(shards)})
    runs.sort(key=lambda run: int(run["run"]))
    values = {}
    for run in runs:
        for name, case in run["cases"].items():
            if case["cpu"] is not None:
                values.setdefault(name, []).append(case["cpu"])
    medians = {}
    for name, present in values.items():
        present.sort()
        middle = len(present) // 2
        # Of two values: their mean, half rounded up.
        medians[name] = present[middle] if len(present) % 2 else (present[middle - 1] + present[middle] + 1) // 2
    comments = ["Measured hosted macOS case CPU times for shard assignment in test/run.sh (A86, A150): the median "
                "per case over three complete runs, written by test/shard-report.sh weights."]
    comments += ["run %s, commit %s, date %s" % (run["run"], run["commit"], run["date"]) for run in runs]
    comments.append(UNIT)
    write(out, weights_text(comments, medians))
    return 0


def main(arguments):
    if len(arguments) == 3 and arguments[0] == "report":
        return report(arguments[1], arguments[2])
    if len(arguments) == 5 and arguments[0] == "weights":
        return weights(arguments[1], arguments[2:])
    print(USAGE, file=sys.stderr)
    return 2


try:
    status = main(sys.argv[1:])
except Exception as error:
    # The type and the system's own text only: a message could hold text from a file.
    detail = getattr(error, "strerror", None) or ""
    print("test/shard-report.sh: internal fault: %s %s" % (type(error).__name__, detail), file=sys.stderr)
    status = 2
sys.exit(status)
PY
