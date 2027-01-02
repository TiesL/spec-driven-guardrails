#!/usr/bin/env bash
# local-macos-evidence.sh — local macOS evidence Module (A83, A84; F80; #857).
#
# Interface:
#   local-macos-evidence.sh run <pr-number>
#   local-macos-evidence.sh verify <pr-number>
#   local-macos-evidence.sh --help
#
# `run` tests GitHub's merge ref of one PR of the current repository on this
# Mac, in a newly created clone, and publishes the complete log plus one
# canonical v1 record as PR comments under the authenticated gh account. It
# accepts only the maintainer's own pull requests (A84 addendum, #884). See
# usage() for the evidence limit, the exit codes and the duration.
# From the first command of the tested tree on, its clone may have changed: every
# later git call names the copy of the git directory made before that (tgit,
# remote_merge_sha; A162, #1196). A new git call there must do the same.
#
# `verify` (A88; #858) is read-only: from GitHub data alone (no clone, no
# local git) it gives one typed CI verdict for a PR, the only place that
# holds the macOS job-state rules, the record and log-chain checks, the SHA
# comparisons, the repository switch read and the base-rule read. The merge
# guard (hooks/git-guardrails, and merge-preflight.sh through it) and
# wait-for-ci.sh call it in SDG only and act on its output.
#
# Private test settings (never flags; A84 addendum, A88):
#   LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR        lock directory instead of the
#                                             per-user one under /tmp
#   LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS `run` wall deadline instead
#                                             of 7200
#   LOCAL_MACOS_EVIDENCE_TEST_NOW             `verify` clock (epoch seconds)
#                                             for the 20-minute queue rule
#   LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS
#                                             `verify` wall deadline instead
#                                             of 45
# `gh` and `sw_vers` resolve through the caller PATH and git uses the caller
# global config, so fixtures substitute them at that Seam.
#
# Needs: gh (authenticated), git, python3, sw_vers (`verify`: gh and python3
# only). Bash 3.2 compatible: no declare -A, no mapfile, no ${var,,}, no
# wait -n.

set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1

SCHEMA="sdg.local-macos-evidence/1"
SUITE_PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
IDENTITY_COMMAND="/bin/bash test/platform-identity.sh"
SUITE_COMMAND="/bin/bash test/run.sh"
DEFAULT_DEADLINE_SECONDS=7200
DEFAULT_VERIFY_DEADLINE_SECONDS=45
# Observed in the annotations of the jobs GitHub cancelled on 2026-12-02 (A83).
RUNNER_PHRASE="job was not acquired by Runner"
LIMIT_TEXT="Evidence limit: this record gives auditability and catches accidental edits and stale reuse. It does not prove an honest run, does not prove that another Mac or macOS version would pass, and does not protect against a dishonest maintainer. It is single-maintainer operational evidence, not independent attestation."

usage() {
  cat <<EOF
Usage: local-macos-evidence.sh run <pr-number>
       local-macos-evidence.sh verify <pr-number>
       local-macos-evidence.sh --help

run: runs the full test suite of a PR's GitHub merge ref on this Mac and
publishes the evidence as PR comments (A83, A84; F80).
verify: gives the PR's typed CI verdict, covering a macOS job that GitHub
could not run for lack of runner capacity with a current local record (A88).

run <pr-number>
  Resolves the repository from the current directory and the PR through the
  authenticated gh account. Clones it anew into a temporary directory,
  fetches the PR head H and GitHub's merge ref refs/pull/<pr>/merge as M,
  requires M's parents to be the live base B then H, and runs, from M's clean
  tree, with a new empty HOME, PATH=$SUITE_PATH,
  LANG=LC_ALL=en_US.UTF-8 and TEST_SHARD unset:
    1. $IDENTITY_COMMAND
    2. $SUITE_COMMAND   (unsharded, all cases)
  Only a complete passing run (both exits 0, every test/cases/*.sh of M
  counted, clean and unchanged tree, H, B and M unmoved) publishes: the
  complete log as a linked chain of PR comments, then one comment holding
  the canonical v1 record ($SCHEMA). On success it prints
  record_comment_url=<url> and log_url=<url>.

  A run that started the suite and did not publish keeps a copy of the suite
  output in \$HOME/Library/Logs/local-macos-evidence/ and names the file on
  stderr. The newest five such files are kept.

  The checks after the suite use a copy of the git directory made before it.
  They do not use the clone's own git settings, hooks, ignore files or index;
  only the root .gitignore committed in M decides which new files are ignored.
  A check that cannot be done refuses the run. This does not isolate the suite,
  and it does not prove an honest run.

  run accepts only the maintainer's own pull requests: the PR's head
  repository is its base repository, its author is the authenticated login,
  and every commit of B...H (the PR's commits that are not on the base) has
  the authenticated login as author and as committer, matched by GitHub
  account (committer web-flow is accepted when the author is the login).
  The commit list is read in at most three pages of 100. A PR of more than
  250 commits, or with missing or incomplete PR or commit-list data, is not
  accepted (fails closed). Any other PR is refused with exit 2 after the PR
  lookup and before anything is cloned; nothing runs and nothing is posted.

Duration: a full run takes 76 to 80 minutes. A 120-minute wall timeout
covers the clone, the fetches, the identity check, the suite, and the checks
and publication after the suite. A run that times out or is interrupted
before the record is sent posts no record and must be redone. Once the record
has been sent, such a run either exits 0 (record posted) or says that a
record may be on the PR; check with verify before a new run. One run at a
time per macOS user (8 GB Mac): a second run exits 75 while the lock exists.

TEST_JOBS: the suite uses test/run.sh's default of at most four workers.
A caller TEST_JOBS of 1 to 4 lowers that and is recorded in the record; any
other non-empty value is refused before anything runs.

SDG_EPIC_ERROR_DIR: run sets it for the suite to
\$HOME/Library/Logs/sdg-epic-errors. A failed epic worker writes the text that
the merge gate does not show to a private file there (A174). run itself does
not make the folder.

$LIMIT_TEXT

Exit codes: 0 record published; 2 usage, prerequisite or malformed lookup,
or a PR that is not the maintainer's own (refused before any clone);
75 another run holds the lock (or a stale lock needs manual inspection);
124 timeout; 130 interrupted; 1 any other invalid run, failed check or
publication. Only 0 is evidence. A failed publication may leave log chunk
comments without a record; they cannot verify.

verify <pr-number>
  Read-only; needs only gh and python3, no clone and no local git. Reads,
  in this order, and the first rule that decides gives the result: the
  repository (gh repo view, honouring GH_REPO) and the live PR; its checks
  (gh pr checks); the newest .github/workflows/macos.yml run for the PR head
  and its jobs macos (0), macos (1) and macos (2), identified by run and job
  ID; the runner-acquisition annotation of a cancelled job; the repository
  switch; the base branch's protection and rulesets; GitHub's merge commit
  and its trees; the login; all PR comment pages; then the records; and,
  only where the result would ask for a local run, the PR's commit list.

  The newest run's latest attempt decides which job is each shard's. For a
  shard it would cover, verify also reads all attempts of every macOS run for
  that head: a shard that started and did not succeed there is
  jobs.started-failed, and one still running there is jobs.running. A copy
  that "rerun one job" carried over is judged by its original's annotation.

  A macOS job is coverable only when GitHub cancelled it with zero executed
  steps and a "$RUNNER_PHRASE" annotation, or it has sat
  queued for at least 20 minutes with zero executed steps. A started job
  is never coverable. A coverable job counts as green only with the
  repository switch on and one current valid v1 record: canonical, by the
  authenticated login, with the fixed commands, environment, result and
  platform identity, a complete log chain whose content agrees with it, and
  the live head, base, merge commit, tree, runner blob and case count.

  Repository switch: the file local-macos-fallback at the root of the
  repository's default branch tip (never the PR tree), exactly
  "local-macos-fallback=on" or "local-macos-fallback=off" plus one LF.

  Stdout is exactly four lines:
    verdict=<hosted-green|local-valid|capacity-pending|blocked>
    code=<reason code>
    waiter=<continue|stop>   (whether waiting or a new local run can change it)
    reason=<one line of prose>
  Exit codes: 0 hosted-green, 3 local-valid, 4 capacity-pending, 5 blocked,
  2 usage or a missing prerequisite (no stdout). A 45-second wall deadline
  covers all reads. Callers accept only exactly these four lines with a
  verdict matching the exit code and a code matching ^[a-z]+(\.[a-z0-9-]+)+\$;
  anything else is blocked. Act on verdict, code and waiter, never on the
  reason prose.

  Reason codes:
    hosted-green      hosted.green
    local-valid       local.valid
    capacity-pending  (waiter=continue)
      checks.pending jobs.run-absent jobs.queued jobs.running
      merge.computing record.missing record.stale (the orchestrating session
      runs local-macos-evidence.sh run <pr>; verify never starts it; a PR
      that run does not accept gets pr.not-runnable instead)
    blocked, waiter=continue
      record.format record.keys record.types record.schema
      record.digest record.commands record.environment record.result
      record.platform record.repository record.pr
      record.case-count record.runner-blob record.conflict
      log.url log.chunk-author log.chunk-format log.chunk-run
      log.chunk-order log.chunk-count log.chunk-digest log.chunk-missing
      log.digest log.content merge.parents
    blocked, waiter=continue only while a coverable job is still queued
      switch.absent switch.off base.requires-macos pr.not-runnable
    blocked, waiter=stop
      pr.not-open checks.red checks.none jobs.started-failed
      jobs.uncoverable jobs.unknown-state jobs.ambiguous switch.unreadable
      switch.malformed merge.conflict merge.no-runner
      lookup.repository lookup.pr lookup.checks lookup.runs lookup.jobs
      lookup.annotations lookup.base-rules lookup.merge-ref lookup.tree
      lookup.login lookup.comments lookup.commits lookup.timeout
      lookup.unexpected
EOF
}

die() {
  # die <exit code> <reason>
  echo "local-macos-evidence: $2" >&2
  echo "local-macos-evidence: the run left no valid record." >&2
  exit "$1"
}

is_sha() {
  case "$1" in
    *[!0-9a-f]*) return 1 ;;
  esac
  [ "${#1}" -eq 40 ]
}

# --- verify (A88) -----------------------------------------------------------
# verify_main <pr-number>: usage and prerequisites here (exit 2, no stdout),
# everything else in verify_py, which prints the four lines and exits
# 0/3/4/5.
verify_main() {
  if [ "$#" -ne 1 ]; then usage >&2; exit 2; fi
  case "$1" in
    ''|0*|*[!0-9]*) usage >&2; exit 2 ;;
  esac
  local tool
  for tool in gh python3; do
    command -v "$tool" >/dev/null 2>&1 || {
      echo "local-macos-evidence: $tool is not on PATH" >&2
      exit 2
    }
  done
  local deadline
  deadline="$(verify_deadline)" || {
    echo "local-macos-evidence: LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS must be a positive integer" >&2
    exit 2
  }
  LME_PR="$1" LME_DEADLINE="$deadline" verify_py
  exit $?
}

# The read deadline of verify_py in seconds: 45, or the private test setting;
# fails when the setting is not a positive integer.
verify_deadline() {
  local deadline="${LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS:-$DEFAULT_VERIFY_DEADLINE_SECONDS}"
  case "$deadline" in
    ''|0*|*[!0-9]*) return 1 ;;
  esac
  printf '%s\n' "$deadline"
}

# verify_py [runnable <pr-json-file> <login>]: the Module's GitHub reader.
# Without arguments it is `verify`. With `runnable` it is `run`'s private
# precondition mode (A84 addendum, point 5): exit 0 and no output when the PR
# may run (or passes conditions 1 and 2 and is not open), otherwise exit 1 and
# one stdout line.
# The caller sets LME_PR and LME_DEADLINE, and for `runnable` LME_REPO.
verify_py() {
  LME_SCHEMA="$SCHEMA" LME_SUITE_PATH="$SUITE_PATH" LME_IDENTITY_COMMAND="$IDENTITY_COMMAND" \
    LME_SUITE_COMMAND="$SUITE_COMMAND" LME_PHRASE="$RUNNER_PHRASE" python3 -I - "$@" <<'PY'
import base64
import calendar
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
import time
import urllib.parse

ENV = os.environ
PR = int(ENV["LME_PR"])
START = time.time()
DEADLINE = START + int(ENV["LME_DEADLINE"])
NOW = int(ENV.get("LOCAL_MACOS_EVIDENCE_TEST_NOW") or START)
SCHEMA = ENV["LME_SCHEMA"]
LOG_SCHEMA = "sdg.local-macos-evidence-log/1"
RECORD_MARK = "<!-- %s -->" % SCHEMA
COMMANDS = [ENV["LME_IDENTITY_COMMAND"], ENV["LME_SUITE_COMMAND"]]
PHRASE = ENV["LME_PHRASE"]
QUEUE_SECONDS = 1200
MAX_CHUNKS = 64
SHARDS = ["macos (0)", "macos (1)", "macos (2)"]
EXIT = {"hosted-green": 0, "local-valid": 3, "capacity-pending": 4, "blocked": 5}
SHA40 = re.compile(r"^[0-9a-f]{40}$")
SHA64 = re.compile(r"^[0-9a-f]{64}$")
KEYS = {"schema", "repository", "pr", "head_sha", "base_sha", "merge_sha", "tree_sha", "commands",
        "environment", "platform", "started_utc", "ended_utc", "case_count", "exit_codes",
        "preflight_clean", "postflight_clean", "runner_blob_sha", "log_sha256", "log_url",
        "log_chunk_count", "fields_sha256"}
PLATFORM_KEYS = {"identity_lines", "macos_version", "macos_build", "architecture"}
ENVIRONMENT = {"HOME": "<temporary>", "PATH": ENV["LME_SUITE_PATH"], "LANG": "en_US.UTF-8",
               "LC_ALL": "en_US.UTF-8", "TEST_SHARD": "<unset>"}
TEST_JOBS = ("<unset>", "1", "2", "3", "4")
# D858-2: the fields two records of one identity must agree on.
RESULT_FIELDS = ("commands", "environment", "platform", "case_count", "exit_codes",
                 "preflight_clean", "postflight_clean", "runner_blob_sha")
CHUNK_HEADER = re.compile(r"^<!-- " + re.escape(LOG_SCHEMA) +
                          r" run=([0-9a-f]{16}) index=([0-9]+) total=([0-9]+) -->$")
CHUNK_PREVIOUS = re.compile(r"^Previous chunk: (none|https://\S+)$", re.M)
CHUNK_SIZE = re.compile(r"^Chunk: ([0-9]+) raw bytes, SHA-256 ([0-9a-f]{64})\.", re.M)
CHUNK_PAYLOAD = re.compile(r"^~~~base64\n((?:[A-Za-z0-9+/=]+\n)*)~~~$", re.M)
RECORD_BLOCK = re.compile(r"^~~~json\n(.*)\n~~~$", re.M)
LINK = re.compile(r"/actions/runs/([0-9]+)/job/([0-9]+)(?:[/?#]|$)")
# run's precondition (A84 addendum; D884-4, D884-6).
NOT_RUNNABLE = "PR %d: no local macOS run for this pull request; the hosted macOS job is obligatory." % PR
MAX_COMMITS = 250
PER_PAGE = 100
WEB_FLOW = "web-flow"

# Codes whose result can still change by waiting or by a new local run.
CONTINUE_PREFIXES = ("record.", "log.")
CONTINUE_WHILE_QUEUED = ("switch.absent", "switch.off", "base.requires-macos", "pr.not-runnable")


class Result(Exception):
    def __init__(self, verdict, code, reason, queued=False):
        Exception.__init__(self, code)
        self.verdict, self.code, self.reason, self.queued = verdict, code, reason, queued

    def waiter(self):
        if self.verdict in ("hosted-green", "local-valid"):
            return "stop"
        if self.verdict == "capacity-pending":
            return "continue"
        if self.code.startswith(CONTINUE_PREFIXES) or self.code == "merge.parents":
            return "continue"
        if self.code in CONTINUE_WHILE_QUEUED:
            return "continue" if self.queued else "stop"
        return "stop"


def blocked(code, reason, queued=False):
    raise Result("blocked", code, reason, queued)


def pending(code, reason):
    raise Result("capacity-pending", code, reason)


def one_line(text):
    return " ".join((text or "").split())[:300]


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


# --- GitHub reads -------------------------------------------------------------

class GhFailed(Exception):
    def __init__(self, stderr):
        Exception.__init__(self, stderr)
        self.stderr = stderr


def gh_raw(args):
    """stdout bytes of one gh call under the wall deadline; GhFailed on a non-zero exit."""
    remaining = DEADLINE - time.time()
    if remaining <= 0:
        blocked("lookup.timeout", "the %d-second verify deadline expired before gh %s"
                % (int(ENV["LME_DEADLINE"]), " ".join(args[:2])))
    try:
        p = subprocess.Popen(["gh"] + args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, start_new_session=True)
    except OSError as e:
        raise GhFailed(str(e))
    try:
        out, err = p.communicate(timeout=remaining)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except OSError:
            pass
        p.wait()
        blocked("lookup.timeout", "the %d-second verify deadline expired during gh %s"
                % (int(ENV["LME_DEADLINE"]), " ".join(args[:2])))
    if p.returncode != 0:
        raise GhFailed(err.decode("utf-8", "replace"))
    return out


def json_values(data):
    """Every JSON value in data; gh --paginate may print one array per page."""
    text = data.decode("utf-8")
    dec = json.JSONDecoder()
    i, values = 0, []
    while True:
        while i < len(text) and text[i] in " \t\r\n":
            i += 1
        if i >= len(text):
            return values
        value, i = dec.raw_decode(text, i)
        values.append(value)


def gh_json(args, code, what):
    try:
        values = json_values(gh_raw(args))
        if len(values) != 1:
            raise ValueError()
        return values[0]
    except GhFailed as e:
        blocked(code, "%s failed: %s" % (what, one_line(e.stderr) or "gh exited non-zero"))
    except (ValueError, UnicodeDecodeError):
        blocked(code, "%s returned no JSON" % what)


def gh_pages(args, code, what):
    try:
        values = json_values(gh_raw(args))
    except GhFailed as e:
        blocked(code, "%s failed: %s" % (what, one_line(e.stderr) or "gh exited non-zero"))
    except (ValueError, UnicodeDecodeError):
        blocked(code, "%s returned no JSON" % what)
    out = []
    for v in values:
        if not isinstance(v, list):
            blocked(code, "%s returned no list" % what)
        out.extend(v)
    return out


def need(cond, code, reason):
    if not cond:
        blocked(code, reason)


def is_str(v):
    return isinstance(v, str)


def is_int(v):
    return isinstance(v, int) and not isinstance(v, bool)


def get(obj, *keys):
    for k in keys:
        obj = obj.get(k) if isinstance(obj, dict) else None
    return obj


def epoch(text):
    try:
        return calendar.timegm(time.strptime(text, "%Y-%m-%dT%H:%M:%SZ"))
    except (TypeError, ValueError):
        return None


def q(text):
    return urllib.parse.quote(text, safe="/")


# --- 1. repository and PR -----------------------------------------------------

def lookup_repository():
    repo = gh_json(["repo", "view", "--json", "nameWithOwner,defaultBranchRef"],
                   "lookup.repository", "the repository lookup")
    name = get(repo, "nameWithOwner")
    default = get(repo, "defaultBranchRef", "name")
    need(is_str(name) and re.match(r"^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$", name) and is_str(default)
         and default, "lookup.repository", "the repository lookup returned no name and default branch")
    return name, default


def lookup_pr(repo):
    pr = gh_json(["api", "repos/%s/pulls/%d" % (repo, PR)], "lookup.pr", "the PR %d lookup" % PR)
    H, B = get(pr, "head", "sha"), get(pr, "base", "sha")
    base_ref, state = get(pr, "base", "ref"), get(pr, "state")
    mergeable, merge = get(pr, "mergeable"), get(pr, "merge_commit_sha")
    need(is_str(H) and SHA40.match(H) and is_str(B) and SHA40.match(B) and is_str(base_ref) and base_ref
         and is_str(state) and mergeable in (True, False, None) and (merge is None or is_str(merge)),
         "lookup.pr", "the PR %d lookup returned no head, base, state or merge fields" % PR)
    if state != "open":
        blocked("pr.not-open", "PR %d is %s, not open" % (PR, state))
    # "raw" keeps head.repo, base.repo and user unvalidated: only run's precondition reads them (A88 addendum).
    return {"H": H, "B": B, "base_ref": base_ref, "mergeable": mergeable, "merge": merge, "raw": pr}


# --- 2-3. checks and macOS jobs -------------------------------------------------

def lookup_checks():
    try:
        data = json_values(gh_raw(["pr", "checks", str(PR), "--json", "name,state,bucket,link"]))
    except GhFailed as e:
        if "no checks reported" in e.stderr:
            blocked("checks.none", "no checks are reported for PR %d, so nothing can be green" % PR)
        blocked("lookup.checks", "the checks lookup failed: %s" % (one_line(e.stderr) or "gh exited non-zero"))
    except (ValueError, UnicodeDecodeError):
        blocked("lookup.checks", "the checks lookup returned no JSON")
    need(len(data) == 1 and isinstance(data[0], list), "lookup.checks", "the checks lookup returned no list")
    checks = data[0]
    for c in checks:
        need(isinstance(c, dict) and is_str(c.get("name")) and is_str(c.get("bucket"))
             and (c.get("link") is None or is_str(c.get("link"))),
             "lookup.checks", "the checks lookup returned an entry without name and bucket")
    if not checks:
        blocked("checks.none", "no checks are reported for PR %d, so nothing can be green" % PR)
    return checks


def lookup_jobs(repo, H):
    runs = gh_json(["api", "repos/%s/actions/workflows/macos.yml/runs?head_sha=%s&event=pull_request&per_page=100"
                    % (repo, H)], "lookup.runs", "the macOS workflow run lookup")
    total, runs = get(runs, "total_count"), get(runs, "workflow_runs")
    need(isinstance(runs, list) and all(isinstance(r, dict) and is_int(r.get("id")) for r in runs),
         "lookup.runs", "the macOS workflow run lookup returned no run list")
    complete = is_int(total) and total == len(runs)
    runs = [r for r in runs if r.get("head_sha") == H and r.get("event") == "pull_request"]
    if not runs:
        return None, None, None
    run = max(runs, key=lambda r: r["id"])
    jobs = read_jobs(repo, run["id"], "latest")[1]
    byname = {}
    for j in jobs:
        byname.setdefault(j["name"], []).append(j)
    for name in SHARDS:
        if len(byname.get(name, [])) != 1:
            blocked("jobs.ambiguous", "macOS run %d holds %d jobs named %s, not exactly one"
                    % (run["id"], len(byname.get(name, [])), name))
    return run, [byname[name][0] for name in SHARDS], (complete, runs)


def read_jobs(repo, run_id, which):
    """(the response, its job list) of one jobs read of a run; `which` is the filter."""
    data = gh_json(["api", "repos/%s/actions/runs/%d/jobs?filter=%s&per_page=100" % (repo, run_id, which)],
                   "lookup.jobs", "the macOS job lookup")
    jobs = get(data, "jobs")
    need(isinstance(jobs, list), "lookup.jobs", "the macOS job lookup returned no job list")
    for j in jobs:
        need(isinstance(j, dict) and is_int(j.get("id")) and is_str(j.get("name")) and is_str(j.get("status"))
             and (j.get("steps") is None or isinstance(j.get("steps"), list)),
             "lookup.jobs", "the macOS job lookup returned a job without id, name or status")
    return data, jobs


def lookup_history(repo, listing, run, latest):
    """{run id: the jobs of every attempt} for every macOS run of the head (A193 D1); fails closed."""
    complete, runs = listing
    need(complete, "lookup.runs", "the macOS workflow run lookup returned an incomplete run list")
    history = {}
    for r in runs:
        data, jobs = read_jobs(repo, r["id"], "all")
        total = get(data, "total_count")
        need(is_int(total) and total == len(jobs), "lookup.jobs",
             "the job history of macOS run %d is incomplete" % r["id"])
        history[r["id"]] = jobs
    need(set(j["id"] for j in latest) <= set(j["id"] for j in history[run["id"]]), "lookup.jobs",
         "the job history of macOS run %d lacks a latest job" % run["id"])
    return history


def is_copy(job):
    """A job that "rerun one job" carried over: it ended before it existed (A193 D2)."""
    done, created, started = (epoch(job.get(k)) for k in ("completed_at", "created_at", "started_at"))
    return None not in (done, created, started) and done < created and done < started


def annotated_job(job, same_run):
    """The job whose annotation says why this cancelled job did not run: itself, or for a carried-over copy
    its one original in the same run; None when there is no such original (A193 D2)."""
    if not is_copy(job):
        return job
    originals = [o for o in same_run
                 if o["name"] == job["name"] and o.get("completed_at") == job.get("completed_at")
                 and is_int(o.get("run_attempt")) and is_int(job.get("run_attempt"))
                 and o["run_attempt"] < job["run_attempt"] and o["status"] == "completed"
                 and o.get("conclusion") == "cancelled" and not is_copy(o)]
    return originals[0] if len(originals) == 1 else None


def executed(job):
    return any(isinstance(s, dict) and s.get("status") in ("in_progress", "completed")
               for s in (job.get("steps") or []))


def classify(repo, job):
    """green, coverable, coverable-queued, or a jobs.* code."""
    status, conclusion = job["status"], job.get("conclusion")
    if status == "completed":
        if conclusion == "success":
            return "green"
        if executed(job):
            return "jobs.started-failed"
        if conclusion != "cancelled":
            return "jobs.uncoverable"
        return "cancelled"  # coverable only with the runner-acquisition annotation
    if executed(job) or status == "in_progress":
        return "jobs.running"
    if status in ("queued", "pending"):
        created = epoch(job.get("created_at"))
        need(created is not None, "lookup.jobs", "macOS job %d has no creation time" % job["id"])
        return "coverable-queued" if NOW - created >= QUEUE_SECONDS else "jobs.queued"
    return "jobs.unknown-state"


def runner_capacity(repo, job):
    notes = gh_json(["api", "repos/%s/check-runs/%d/annotations" % (repo, job["id"])],
                    "lookup.annotations", "the annotation lookup of %s" % job["name"])
    need(isinstance(notes, list) and all(isinstance(n, dict) for n in notes),
         "lookup.annotations", "the annotation lookup of %s returned no list" % job["name"])
    return any(is_str(n.get("message")) and PHRASE in n["message"] for n in notes)


BLOCKING = ("checks.red", "jobs.started-failed", "jobs.uncoverable", "jobs.unknown-state")
PENDING = ("checks.pending", "jobs.run-absent", "jobs.queued", "jobs.running")
REASONS = {
    "checks.red": "a non-macOS check has not succeeded",
    "jobs.started-failed": "a macOS job started and did not succeed; it can never be covered",
    "jobs.uncoverable": "a macOS job ended without steps for a reason other than runner capacity",
    "jobs.unknown-state": "a macOS job is in a state verify does not know",
    "checks.pending": "a non-macOS check is still pending",
    "jobs.run-absent": "no CI macOS run exists for the PR head yet",
    "jobs.queued": "a macOS job has been queued for less than 20 minutes",
    "jobs.running": "a macOS job has started and is still running",
}


def evaluate_ci(repo, pr):
    checks = lookup_checks()
    run, jobs, listing = lookup_jobs(repo, pr["H"])
    ids = set(j["id"] for j in jobs) if jobs else set()
    found = {}
    reasons = dict(REASONS)

    def note(code, name):
        if name not in found.setdefault(code, []):
            found[code].append(name)

    for c in checks:
        m = LINK.search(c.get("link") or "")
        if m and int(m.group(2)) in ids:
            continue
        if c["bucket"] in ("pass", "skipping"):
            continue
        note("checks.pending" if c["bucket"] == "pending" else "checks.red", c["name"])
    if jobs is None:
        note("jobs.run-absent", "CI macOS")
        jobs = []
    states, cancelled = {}, []
    for j in jobs:
        states[j["name"]] = classify(repo, j)
        if states[j["name"]] == "cancelled":
            cancelled.append(j)
        elif states[j["name"]].startswith(("jobs.", "checks.")):
            note(states[j["name"]], j["name"])
    # A193 D3: a shard that would be covered is judged on every earlier attempt and run of the head too.
    would_cover = [j["name"] for j in jobs if states[j["name"]] in ("cancelled", "coverable-queued")]
    history = {}
    if would_cover and not any(code in found for code in BLOCKING):
        history = lookup_history(repo, listing, run, jobs)
        for h in (h for found_jobs in history.values() for h in found_jobs):
            if h["name"] not in would_cover or not (executed(h) or h["status"] == "in_progress"):
                continue
            if h["status"] != "completed":
                note("jobs.running", h["name"])
            elif h.get("conclusion") != "success":
                note("jobs.started-failed", h["name"])
                reasons["jobs.started-failed"] = (
                    "a macOS job started and did not succeed in an earlier attempt or run for this head; it can "
                    "never be covered; only a hosted rerun of that shard that succeeds lifts this")
    if not any(code in found for code in BLOCKING):
        for j in cancelled:
            source = annotated_job(j, history[run["id"]])
            covers = source is not None and runner_capacity(repo, source)
            states[j["name"]] = "coverable" if covers else "jobs.uncoverable"
            if states[j["name"]] == "jobs.uncoverable":
                note("jobs.uncoverable", j["name"])
    for code in BLOCKING + PENDING:
        if code in found:
            reason = "%s: %s" % (reasons[code], ", ".join(found[code]))
            if code in BLOCKING:
                blocked(code, reason)
            pending(code, reason)
    covered = [j for j in jobs if states[j["name"]] in ("coverable", "coverable-queued")]
    if not covered:
        raise Result("hosted-green", "hosted.green", "every check, including the three macOS jobs, is green")
    queued = any(states[j["name"]] == "coverable-queued" for j in covered)
    return jobs, covered, queued


# --- 4-5. switch and base rules -----------------------------------------------

def read_switch(repo, default, queued):
    try:
        data = gh_raw(["api", "-H", "Accept: application/vnd.github.raw+json",
                       "repos/%s/contents/local-macos-fallback?ref=%s" % (repo, urllib.parse.quote(default, safe=""))])
    except GhFailed as e:
        if "HTTP 404" in e.stderr:
            blocked("switch.absent", "the local macOS fallback is not enabled: %s has no local-macos-fallback "
                    "on %s" % (repo, default), queued)
        blocked("switch.unreadable", "the repository switch local-macos-fallback could not be read: %s"
                % (one_line(e.stderr) or "gh exited non-zero"))
    if data == b"local-macos-fallback=on\n":
        return
    if data == b"local-macos-fallback=off\n":
        blocked("switch.off", "the local macOS fallback is not enabled: local-macos-fallback is off on %s"
                % default, queued)
    blocked("switch.malformed", "local-macos-fallback on %s is neither exactly 'local-macos-fallback=on' nor "
            "'local-macos-fallback=off' plus one LF" % default)


def check_base_rules(repo, base_ref, jobs, queued):
    branch = gh_json(["api", "repos/%s/branches/%s" % (repo, q(base_ref))], "lookup.base-rules",
                     "the protection lookup of %s" % base_ref)
    rules = gh_json(["api", "repos/%s/rules/branches/%s" % (repo, q(base_ref))], "lookup.base-rules",
                    "the ruleset lookup of %s" % base_ref)
    need(isinstance(branch, dict) and isinstance(rules, list), "lookup.base-rules",
         "the base rule lookups of %s returned unexpected data" % base_ref)
    contexts = []
    required = get(branch, "protection", "required_status_checks")
    if isinstance(required, dict):
        contexts += [c for c in (required.get("contexts") or []) if is_str(c)]
        contexts += [get(c, "context") for c in (required.get("checks") or []) if is_str(get(c, "context"))]
    for rule in rules:
        if get(rule, "type") == "required_status_checks":
            for c in (get(rule, "parameters", "required_status_checks") or []):
                if is_str(get(c, "context")):
                    contexts.append(get(c, "context"))
    names = set()
    for j in jobs:
        names.update((j["name"], "CI macOS / " + j["name"]))
    hit = sorted(set(contexts) & names)
    if hit:
        blocked("base.requires-macos", "%s requires the macOS check %s, which GitHub enforces; local "
                "evidence cannot replace it" % (base_ref, ", ".join(hit)), queued)


# --- 6. merge identity ------------------------------------------------------------

def tree(repo, sha, what):
    t = gh_json(["api", "repos/%s/git/trees/%s" % (repo, sha)], "lookup.tree", "the %s tree lookup" % what)
    need(isinstance(t, dict) and t.get("truncated") is False and isinstance(t.get("tree"), list)
         and all(isinstance(e, dict) and is_str(e.get("path")) for e in t["tree"]),
         "lookup.tree", "the %s tree lookup returned no complete, untruncated tree" % what)
    return t["tree"]


def entry(entries, path, kind):
    for e in entries:
        if e.get("path") == path and e.get("type") == kind and is_str(e.get("sha")):
            return e["sha"]
    return None


def merge_identity(repo, pr):
    if pr["mergeable"] is None:
        pending("merge.computing", "GitHub has not computed the merge commit of PR %d yet" % PR)
    if pr["mergeable"] is False:
        blocked("merge.conflict", "PR %d does not merge cleanly into its base" % PR)
    M = pr["merge"]
    need(is_str(M) and SHA40.match(M), "lookup.merge-ref", "PR %d has no merge commit SHA" % PR)
    commit = gh_json(["api", "repos/%s/git/commits/%s" % (repo, M)], "lookup.merge-ref",
                     "the merge commit lookup")
    parents = get(commit, "parents")
    T = get(commit, "tree", "sha")
    need(isinstance(parents, list) and all(is_str(get(p, "sha")) for p in parents) and is_str(T)
         and SHA40.match(T), "lookup.merge-ref", "the merge commit lookup returned no parents and tree")
    if [get(p, "sha") for p in parents] != [pr["B"], pr["H"]]:
        blocked("merge.parents", "merge commit %s does not have the live base then the head as its parents" % M)
    root = tree(repo, T, "merge")
    blob = entry(root, "local-macos-evidence.sh", "blob")
    if blob is None:
        blocked("merge.no-runner", "the merge tree %s has no local-macos-evidence.sh" % T)
    cases = 0
    test = entry(root, "test", "tree")
    if test is not None:
        sub = entry(tree(repo, test, "test"), "cases", "tree")
        if sub is not None:
            cases = sum(1 for e in tree(repo, sub, "test/cases")
                        if e.get("type") == "blob" and e["path"].endswith(".sh"))
    return {"M": M, "tree": T, "blob": blob, "cases": cases}


# --- 7-8. comments and records --------------------------------------------------

def lookup_comments(repo):
    login = gh_json(["api", "user"], "lookup.login", "the login lookup")
    login = get(login, "login")
    need(is_str(login) and login, "lookup.login", "the login lookup returned no login")
    items = gh_pages(["api", "--paginate", "repos/%s/issues/%d/comments?per_page=100" % (repo, PR)],
                     "lookup.comments", "the PR comment lookup")
    comments = []
    for c in items:
        need(isinstance(c, dict) and is_str(c.get("html_url")) and (c.get("body") is None or is_str(c.get("body"))),
             "lookup.comments", "the PR comment lookup returned a comment without URL or body")
        comments.append({"url": c["html_url"], "author": get(c, "user", "login"),
                         "body": (c.get("body") or "").replace("\r\n", "\n")})
    return login, comments


class Bad(Exception):
    def __init__(self, code, reason):
        Exception.__init__(self, code)
        self.code, self.reason = code, reason


def bad_unless(cond, code, reason):
    if not cond:
        raise Bad(code, reason)


def identity_ok(lines):
    return (isinstance(lines, list) and len(lines) == 5 and all(is_str(l) for l in lines)
            and lines[0].startswith("awk:    awk version ")
            and lines[1].startswith("grep:   ") and "BSD grep" in lines[1]
            and lines[2].startswith("bash:   ") and "version 3.2." in lines[2] and "(running: 3.2." in lines[2]
            and lines[3].startswith("locale: ")
            and lines[4] == "locale charmap: UTF-8")


def check_types(r):
    shas = ("head_sha", "base_sha", "merge_sha", "tree_sha", "runner_blob_sha")
    p = r["platform"]
    return (all(is_str(r[k]) and SHA40.match(r[k]) for k in shas)
            and is_str(r["schema"]) and is_str(r["repository"]) and is_int(r["pr"])
            and isinstance(r["commands"], list) and all(is_str(c) for c in r["commands"])
            and isinstance(r["environment"], dict) and all(is_str(v) for v in r["environment"].values())
            and isinstance(p, dict) and set(p) == PLATFORM_KEYS
            and isinstance(p["identity_lines"], list) and all(is_str(l) for l in p["identity_lines"])
            and is_str(p["macos_version"]) and is_str(p["macos_build"]) and is_str(p["architecture"])
            and is_str(r["started_utc"]) and is_str(r["ended_utc"])
            and is_int(r["case_count"]) and r["case_count"] >= 0
            and isinstance(r["exit_codes"], list) and all(is_int(c) for c in r["exit_codes"])
            and isinstance(r["preflight_clean"], bool) and isinstance(r["postflight_clean"], bool)
            and is_str(r["log_sha256"]) and SHA64.match(r["log_sha256"]) and is_str(r["log_url"])
            and is_int(r["log_chunk_count"]) and is_str(r["fields_sha256"]) and SHA64.match(r["fields_sha256"]))


def parse_chunk(body):
    lines = body.split("\n", 1)
    h = CHUNK_HEADER.match(lines[0])
    rest = lines[1] if len(lines) > 1 else ""
    prev, size, payload = CHUNK_PREVIOUS.findall(rest), CHUNK_SIZE.findall(rest), CHUNK_PAYLOAD.findall(rest)
    if not h or len(prev) != 1 or len(size) != 1 or len(payload) != 1:
        return None
    try:
        data = base64.b64decode(payload[0].replace("\n", ""), validate=True)
    except (ValueError, TypeError):
        return None
    return {"run": h.group(1), "index": int(h.group(2)), "total": int(h.group(3)), "prev": prev[0],
            "size": int(size[0][0]), "digest": size[0][1], "data": data}


def walk_log(rec, login, by_url):
    """The log bytes of the record's chain, walked back from log_url in the fetched comments."""
    url = rec["log_url"]
    bad_unless(url in by_url, "log.url", "log_url %s is not a comment on PR %d" % (url, PR))
    parts, seen, run, total, index = [], set(), None, None, None
    while True:
        bad_unless(url not in seen, "log.chunk-order", "the log chain revisits %s" % url)
        seen.add(url)
        c = by_url.get(url)
        bad_unless(c is not None, "log.chunk-missing", "log chunk %s is not a comment on PR %d" % (url, PR))
        bad_unless(c["author"] == login, "log.chunk-author", "log chunk %s is authored by %s, not %s"
                   % (url, c["author"], login))
        ch = parse_chunk(c["body"])
        bad_unless(ch is not None, "log.chunk-format", "log chunk %s is not in the log chunk format" % url)
        if run is None:
            run, total = ch["run"], ch["total"]
            bad_unless(total == rec["log_chunk_count"] and 1 <= total <= MAX_CHUNKS, "log.chunk-count",
                       "the log chain has %d chunks; the record says %d (at most %d)"
                       % (total, rec["log_chunk_count"], MAX_CHUNKS))
            index = total - 1
        bad_unless(ch["run"] == run, "log.chunk-run", "log chunk %s belongs to run %s, not %s" % (url, ch["run"], run))
        bad_unless(ch["total"] == total and ch["index"] == index and (ch["prev"] == "none") == (index == 0),
                   "log.chunk-order", "log chunk %s is chunk %d of %d, expected %d of %d"
                   % (url, ch["index"], ch["total"], index, total))
        bad_unless(len(ch["data"]) == ch["size"] and sha256(ch["data"]) == ch["digest"], "log.chunk-digest",
                   "log chunk %s does not match its stated size and SHA-256" % url)
        parts.append(ch["data"])
        if index == 0:
            break
        url, index = ch["prev"], index - 1
    parts.reverse()
    log = b"".join(parts)
    bad_unless(sha256(log) == rec["log_sha256"], "log.digest", "the log chain's SHA-256 is not the record's log_sha256")
    return log


def check_log_content(rec, log):
    def ok(cond):
        bad_unless(cond, "log.content", "the log does not agree with the record")

    try:
        lines = log.decode("utf-8").split("\n")
    except UnicodeDecodeError:
        ok(False)
    ok(len(lines) >= 11 and lines[-1] == "")
    ok(lines[0].startswith("== local-macos-evidence run: %s PR %d, head %s, base %s, merge %s, tree %s, started "
                           % (rec["repository"], rec["pr"], rec["head_sha"], rec["base_sha"], rec["merge_sha"],
                              rec["tree_sha"])))
    ok(lines[1] == "== local-macos-evidence: " + COMMANDS[0])
    ok(lines[2:7] == rec["platform"]["identity_lines"])
    ok(lines[7] == "== exit 0: " + COMMANDS[0])
    ok(lines[8] == "== local-macos-evidence: " + COMMANDS[1])
    ok(lines[-2] == "== exit 0: " + COMMANDS[1])
    suite = lines[9:-2]
    runs = [l for l in suite if re.match(r"^Cases run: [0-9]+$", l)]
    passes = [l for l in suite if re.match(r"^Tests: [0-9]+ passed\.$", l)]
    ok(len(runs) == 1 and len(passes) == 1)
    ok(int(runs[0].split()[-1]) == rec["case_count"] and int(passes[0].split()[1]) == rec["case_count"])


def check_record(c, ctx):
    """The record of candidate comment c, or Bad with the first failing check's code."""
    blocks = RECORD_BLOCK.findall(c["body"])
    well_formed = False
    if len(blocks) == 1:
        try:
            rec = json.loads(blocks[0])
            well_formed = isinstance(rec, dict) and canonical(rec) == blocks[0]
        except (ValueError, RecursionError):  # a third party's comment may nest JSON arbitrarily deep
            pass
    bad_unless(well_formed, "record.format",
               "record %s does not hold exactly one canonical one-line JSON block" % c["url"])
    bad_unless(set(rec) == KEYS, "record.keys", "record %s does not have exactly the v1 keys" % c["url"])
    bad_unless(check_types(rec), "record.types", "record %s has a field of the wrong type or SHA form" % c["url"])
    bad_unless(rec["schema"] == SCHEMA, "record.schema", "record %s has schema %s" % (c["url"], rec["schema"]))
    rest = dict(rec)
    del rest["fields_sha256"]
    bad_unless(sha256(canonical(rest).encode("utf-8")) == rec["fields_sha256"], "record.digest",
               "record %s does not match its fields_sha256" % c["url"])
    bad_unless(rec["commands"] == COMMANDS, "record.commands", "record %s ran other commands" % c["url"])
    env = rec["environment"]
    bad_unless(set(env) == set(ENVIRONMENT) | {"TEST_JOBS"} and env.get("TEST_JOBS") in TEST_JOBS
               and all(env.get(k) == v for k, v in ENVIRONMENT.items()), "record.environment",
               "record %s ran in another environment" % c["url"])
    bad_unless(rec["exit_codes"] == [0, 0] and rec["preflight_clean"] is True and rec["postflight_clean"] is True,
               "record.result", "record %s is not a clean passing run" % c["url"])
    bad_unless(identity_ok(rec["platform"]["identity_lines"]), "record.platform",
               "record %s does not show BWK awk, BSD grep, bash 3.2 and UTF-8" % c["url"])
    bad_unless(rec["repository"] == ctx["repo"], "record.repository", "record %s is for %s"
               % (c["url"], rec["repository"]))
    bad_unless(rec["pr"] == PR, "record.pr", "record %s is for PR %d" % (c["url"], rec["pr"]))
    check_log_content(rec, walk_log(rec, ctx["login"], ctx["by_url"]))
    live = (ctx["H"], ctx["B"], ctx["M"], ctx["tree"])
    bad_unless((rec["head_sha"], rec["base_sha"], rec["merge_sha"], rec["tree_sha"]) == live, "record.stale",
               "record %s is for head %s, base %s, merge %s; the PR is now head %s, base %s, merge %s"
               % (c["url"], rec["head_sha"][:12], rec["base_sha"][:12], rec["merge_sha"][:12],
                  ctx["H"][:12], ctx["B"][:12], ctx["M"][:12]))
    bad_unless(rec["case_count"] == ctx["cases"], "record.case-count", "record %s counts %d cases; the merge tree has %d"
               % (c["url"], rec["case_count"], ctx["cases"]))
    bad_unless(rec["runner_blob_sha"] == ctx["blob"], "record.runner-blob",
               "record %s ran another local-macos-evidence.sh than the merge tree's" % c["url"])
    return rec


def select_record(ctx, comments, covered, queued):
    valid, failed = [], []
    for c in comments:
        # A candidate is a marker comment by the authenticated login; any other login's marker comment is
        # dropped here and never gives a code (A88 addendum, D858-6). ctx["by_url"] keeps every comment, so
        # the log chain walk still sees another login's chunk (log.chunk-author).
        if c["body"].split("\n", 1)[0] != RECORD_MARK or c["author"] != ctx["login"]:
            continue
        try:
            valid.append((c, check_record(c, ctx)))
        except Bad as e:
            failed.append(e)
    names = ", ".join(j["name"] for j in covered)
    if valid:
        first = valid[0][1]
        for c, rec in valid[1:]:
            diff = [k for k in RESULT_FIELDS if rec[k] != first[k]]
            if diff:
                blocked("record.conflict", "records %s and %s for the same merge tree disagree on %s; delete one"
                        % (valid[0][0]["url"], c["url"], ", ".join(diff)))
        raise Result("local-valid", "local.valid", "%s covered by local evidence record %s"
                     % (names, valid[-1][0]["url"]))
    # The newest failing candidate that is not merely stale decides; stale-only (a moved head, base or merge
    # ref) still needs the run step, so it is capacity-pending with the same run-step reason as no record.
    failing = [e for e in failed if e.code != "record.stale"]
    if failing:
        blocked(failing[-1].code, failing[-1].reason)
    # Never name a local run that run refuses (A88 addendum point 1).
    try:
        check_runnable(ctx["repo"], ctx["pr"], ctx["login"])
    except NotRunnable:
        blocked("pr.not-runnable", NOT_RUNNABLE, queued)
    except CommitsFailed as e:
        blocked("lookup.commits", "the commit list lookup failed: %s" % e)
    pending("record.stale" if failed else "record.missing",
            "%s waits for runner capacity and PR %d has no local evidence record for the current merge tree; "
            "the orchestrating session runs local-macos-evidence.sh run %d" % (names, PR, PR))


# --- run's precondition (A84 addendum; #884) ---------------------------------------------------------

class NotRunnable(Exception):
    """The PR is not wholly the maintainer's; the message names the first failed rule for the operator."""


class CommitsFailed(Exception):
    """The commit-list call failed or printed no JSON: a failed lookup, not a refusal."""


def check_origin(pr, login):
    """Conditions 1 and 2, from the PR lookup alone."""
    head_repo = get(pr, "head", "repo")
    if not isinstance(head_repo, dict):
        raise NotRunnable("Its PR lookup has no valid head.repo.")
    head, base = head_repo.get("full_name"), get(pr, "base", "repo", "full_name")
    for field, value in (("head.repo.full_name", head), ("base.repo.full_name", base)):
        if not is_str(value):
            raise NotRunnable("Its PR lookup has no valid %s." % field)
    if head != base:
        raise NotRunnable("Its head repository %s is not its base repository %s." % (head, base))
    user = get(pr, "user")
    if not isinstance(user, dict):
        raise NotRunnable("Its PR lookup has no valid user.")
    if not is_str(user.get("login")):
        raise NotRunnable("Its PR lookup has no valid user.login.")
    if user["login"] != login:
        raise NotRunnable("Its author %s is not the authenticated login %s." % (user["login"], login))


def commit_page(repo, B, H, k):
    try:
        values = json_values(gh_raw(["api", "repos/%s/compare/%s...%s?per_page=%d&page=%d"
                                     % (repo, B, H, PER_PAGE, k)]))
    except GhFailed as e:
        raise CommitsFailed(one_line(e.stderr) or "gh exited non-zero")
    except (ValueError, UnicodeDecodeError):
        values = None
    if not values or len(values) != 1:
        raise CommitsFailed("page %d is not one JSON value" % k)
    return values[0]


def check_commits(repo, B, H, login):
    """Condition 3: every commit of B...H has login as author and as committer, by GitHub account; committer
    web-flow counts when the author is login. Explicit pages of 100, at most 3, never --paginate; the list must
    be complete and end at H (A84 addendum point 2). The first failure decides."""
    def bad(problem):
        raise NotRunnable("Its commit list %s...%s %s." % (B[:7], H[:7], problem))

    commits, ahead, k, last = [], None, 1, 1
    while k <= last:
        page = commit_page(repo, B, H, k)
        if not isinstance(page, dict):
            bad("page %d is not a JSON object" % k)
        if k == 1:
            ahead = page.get("ahead_by")
            if not is_int(ahead) or ahead < 0:
                bad("has no valid ahead_by")
            if ahead > MAX_COMMITS:
                bad("has %d commits, more than %d" % (ahead, MAX_COMMITS))
            last = max(1, -(-ahead // PER_PAGE))
        elif not is_int(page.get("ahead_by")) or page["ahead_by"] != ahead:
            bad("page %d says ahead_by %r, page 1 says %d" % (k, page.get("ahead_by"), ahead))
        if not isinstance(page.get("commits"), list):
            bad("has no commits list on page %d" % k)
        if k < last and len(page["commits"]) != PER_PAGE:
            bad("page %d holds %d commits, not %d" % (k, len(page["commits"]), PER_PAGE))
        commits.extend(page["commits"])
        k += 1
    if len(commits) != ahead:
        bad("has %d commits, but ahead_by is %d" % (len(commits), ahead))
    seen = set()
    for c in commits:
        sha = get(c, "sha")
        if not (is_str(sha) and SHA40.match(sha)):
            bad("holds a commit without a valid sha")
        if sha in seen:
            bad("repeats commit %s" % sha[:7])
        seen.add(sha)
    if not commits:
        bad("has no commits")
    if commits[-1]["sha"] != H:
        bad("ends at %s, not at the head" % commits[-1]["sha"][:7])
    for c in commits:
        x7 = c["sha"][:7]
        if not isinstance(get(c, "commit", "author"), dict):
            raise NotRunnable("Commit %s has no commit.author." % x7)
        account = {}
        for role in ("author", "committer"):
            account[role] = get(c, role, "login")
            if not is_str(account[role]):
                raise NotRunnable("Commit %s has no mapped %s account." % (x7, role))
        if account["author"] != login:
            raise NotRunnable("Commit %s has author %s, not %s." % (x7, account["author"], login))
        if account["committer"] not in (login, WEB_FLOW):
            raise NotRunnable("Commit %s has committer %s, not %s." % (x7, account["committer"], login))


def check_runnable(repo, pr, login):
    """run's precondition, the one implementation for run and verify (A84 addendum point 5). Raises NotRunnable,
    CommitsFailed, or Result lookup.timeout from the read deadline. A PR that is not open passes after conditions
    1 and 2: run then refuses it as closed with no commit-list read; verify never asks for one."""
    check_origin(pr, login)
    if get(pr, "state") != "open":
        return
    H, B = get(pr, "head", "sha"), get(pr, "base", "sha")
    if not (is_str(H) and SHA40.match(H) and is_str(B) and SHA40.match(B)):
        raise NotRunnable("Its PR lookup has no valid head.sha and base.sha.")
    check_commits(repo, B, H, login)


def runnable(path, login):
    """run's private mode: 0 when the PR may run, else 1 with one stdout line."""
    repo = ENV["LME_REPO"]
    try:
        with open(path, encoding="utf-8") as f:
            check_runnable(repo, json.load(f), login)
        return 0
    except NotRunnable as e:
        line = "%s %s" % (NOT_RUNNABLE, e)
    except CommitsFailed as e:
        line = "PR %d commit list lookup in %s failed: %s" % (PR, repo, e)
    except Result as e:  # the read deadline expired
        line = "PR %d commit list lookup in %s failed: %s" % (PR, repo, e.reason)
    except Exception as e:  # a shape no rule anticipated: fail closed
        line = "PR %d precondition check failed: unexpected %s: %s" % (PR, type(e).__name__, one_line(str(e)))
    sys.stdout.write(" ".join(line.split()) + "\n")
    return 1


# --- main -----------------------------------------------------------------------

def verify():
    repo, default = lookup_repository()
    pr = lookup_pr(repo)
    jobs, covered, queued = evaluate_ci(repo, pr)
    read_switch(repo, default, queued)
    check_base_rules(repo, pr["base_ref"], jobs, queued)
    merge = merge_identity(repo, pr)
    login, comments = lookup_comments(repo)
    ctx = {"repo": repo, "login": login, "H": pr["H"], "B": pr["B"], "M": merge["M"], "tree": merge["tree"],
           "blob": merge["blob"], "cases": merge["cases"], "by_url": dict((c["url"], c) for c in comments),
           "pr": pr["raw"]}
    select_record(ctx, comments, covered, queued)


def main():
    try:
        verify()
        r = Result("blocked", "lookup.unexpected", "verify reached no verdict")
    except Result as e:
        r = e
    except Exception as e:  # a shape no check anticipated is unknown state: never cover
        r = Result("blocked", "lookup.unexpected", "unexpected %s: %s" % (type(e).__name__, one_line(str(e))))
    sys.stdout.write("verdict=%s\ncode=%s\nwaiter=%s\nreason=%s\n"
                     % (r.verdict, r.code, r.waiter(), one_line(r.reason) or r.code))
    sys.stdout.flush()
    sys.exit(EXIT[r.verdict])


if len(sys.argv) == 4 and sys.argv[1] == "runnable":
    sys.exit(runnable(sys.argv[2], sys.argv[3]))
if len(sys.argv) != 1:
    sys.stderr.write("local-macos-evidence: internal: unknown reader mode\n")
    sys.exit(2)
main()
PY
}

# --- arguments --------------------------------------------------------------
case "${1:-}" in
  -h|--help)
    if [ "$#" -ne 1 ]; then usage >&2; exit 2; fi
    usage
    exit 0
    ;;
  verify) shift; verify_main "$@" ;;
  run) ;;
  *) usage >&2; exit 2 ;;
esac
if [ "$#" -ne 2 ]; then usage >&2; exit 2; fi
case "$2" in
  ''|0*|*[!0-9]*) usage >&2; exit 2 ;;
esac
PR="$2"

JOBS="${TEST_JOBS:-}"
case "$JOBS" in
  ''|1|2|3|4) ;;
  *) die 2 "TEST_JOBS must be 1, 2, 3 or 4 (or unset for the default of at most four workers), not '$JOBS'" ;;
esac

DEADLINE_SECONDS="${LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS:-$DEFAULT_DEADLINE_SECONDS}"
case "$DEADLINE_SECONDS" in
  ''|0*|*[!0-9]*) die 2 "LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS must be a positive integer" ;;
esac
# The precondition's commit-list read runs under verify's read deadline.
READ_DEADLINE_SECONDS="$(verify_deadline)" ||
  die 2 "LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS must be a positive integer"

for tool in gh git python3 sw_vers uname mktemp; do
  command -v "$tool" >/dev/null 2>&1 || die 2 "$tool is not on PATH"
done

# The script whose bytes the record binds (runner_blob_sha).
SELF="${BASH_SOURCE[0]}"
case "$SELF" in
  */*) ;;
  *) SELF="$(command -v -- "$SELF")" ;;
esac

# A hook or git alias may export repo-local git variables; they would point
# the clone's git calls at another repository (#377).
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
  GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_PREFIX GIT_NAMESPACE

# --- lock, cleanup, signals -------------------------------------------------
LOCK_DIR="${LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR:-/tmp/local-macos-evidence.$(id -u).lock}"
LOCK_OWNED=0
PUBLISHED=0 # 1 only after publication succeeded; anything else keeps suite.out
WORK=""
CHILD=""

kill_child() {
  [ -n "$CHILD" ] || return 0
  kill -TERM -- "-$CHILD" 2>/dev/null || kill -TERM "$CHILD" 2>/dev/null
  i=0
  while kill -0 -- "-$CHILD" 2>/dev/null && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  kill -KILL -- "-$CHILD" 2>/dev/null
  wait "$CHILD" 2>/dev/null
  CHILD=""
}

# A158 (#1187): copy suite.out out of $WORK, byte for byte and for the owner
# alone, then keep only the five newest such copies. The copy is not evidence:
# it is never posted or read back. A failure warns once and changes nothing.
keep_suite_output() {
  local dir="${HOME:-}/Library/Logs/local-macos-evidence" stamp file path name
  local shape='^[0-9]{8}T[0-9]{6}Z-pr[1-9][0-9]*-[0-9a-f]{12}-[0-9]+\.log$'
  stamp="${STARTED_UTC//-/}"
  file="$dir/${stamp//:/}-pr$PR-${H:0:12}-$$.log"
  if [ -z "${HOME:-}" ] ||
    ! (umask 077 && mkdir -p "$dir" && chmod 700 "$dir" && cat "$WORK/suite.out" >"$file") 2>/dev/null; then
    rm -f "$file" 2>/dev/null # no partial copy
    echo "local-macos-evidence: warning: could not keep the suite output at $file" >&2
    return 0
  fi
  echo "local-macos-evidence: suite output kept at $file" >&2
  # Names start with the run's start time, so name order is age. The new file
  # always stays, with the four newest others; other names are never touched.
  for path in "$dir"/*.log; do
    name="${path##*/}"
    if [ "$path" != "$file" ] && [ -f "$path" ] && [[ $name =~ $shape ]]; then
      printf '%s\n' "$name"
    fi
  done | LC_ALL=C sort -r | tail -n +5 | while IFS= read -r name; do
    rm -f "$dir/$name"
  done
}

cleanup() {
  trap '' INT HUP TERM # a late signal must not cut the cleanup off
  kill_child           # first, so that suite.out is final
  if [ "$PUBLISHED" -ne 1 ] && [ -n "$WORK" ] && [ -f "$WORK/suite.out" ]; then
    keep_suite_output
  fi
  if [ -n "$WORK" ] && [ -d "$WORK" ]; then
    # Also enter directories the suite left unreadable; find and -type d do not follow links.
    find "$WORK" -type d -exec chmod u+rwx {} \; 2>/dev/null
    rm -rf "$WORK"
  fi
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rm -f "$LOCK_DIR/owner"
    rmdir "$LOCK_DIR" 2>/dev/null
  fi
}

# A signal or the expired deadline (A193 D6). The child group ends first, so the
# publisher's markers cannot change while they are read. Markers count only once
# `run` has cleared them after the suite (AFTER_SUITE).
# stop_run <exit code> <what happened> <interruption|deadline>
stop_run() {
  trap '' INT HUP TERM
  kill_child
  if [ "$AFTER_SUITE" -eq 1 ] && [ -f "$WORK/record.posted" ]; then
    PUBLISHED=1
    cat "$WORK/record.posted"
    echo "local-macos-evidence: $2; the record is on PR $PR, posted before the $3." >&2
    exit 0
  fi
  if [ "$AFTER_SUITE" -eq 1 ] && [ -f "$WORK/record.sending" ]; then
    echo "local-macos-evidence: $2 after the record was sent; a record may be on PR $PR. Check with local-macos-evidence.sh verify $PR before a new run." >&2
    exit "$1"
  fi
  echo "local-macos-evidence: $2; the run is invalid and must be redone." >&2
  exit "$1"
}

on_signal() {
  stop_run 130 "interrupted" "interruption"
}

check_deadline() {
  [ "$(date +%s)" -lt "$DEADLINE" ] ||
    stop_run 124 "the ${DEADLINE_SECONDS}-second wall deadline expired" "deadline"
}

# Waits for $CHILD under the wall deadline; sets RC. Waiting with `wait` keeps
# the INT/TERM trap prompt while the child runs.
wait_bounded() {
  while kill -0 "$CHILD" 2>/dev/null; do
    check_deadline
    sleep 0.2 &
    wait $!
  done
  wait "$CHILD"
  RC=$?
  CHILD=""
}
AFTER_SUITE=0

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  echo "local-macos-evidence: another local suite run holds the lock $LOCK_DIR." >&2
  if [ -r "$LOCK_DIR/owner" ]; then
    echo "local-macos-evidence: owner: $(cat "$LOCK_DIR/owner")" >&2
  fi
  echo "local-macos-evidence: if no run is active, it is a stale lock from a crashed run: inspect it, then remove it by hand." >&2
  exit 75
fi
LOCK_OWNED=1
trap cleanup EXIT
trap on_signal INT HUP TERM
printf 'pid %s, started %s, PR %s, from %s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$PR" "$(pwd)" \
  >"$LOCK_DIR/owner"

STARTED_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
DEADLINE=$(( $(date +%s) + DEADLINE_SECONDS ))

WORK="$(mktemp -d "${TMPDIR:-/tmp}/local-macos-evidence.XXXXXX")" || die 1 "cannot create a temporary directory"
WORK="$(cd "$WORK" && pwd -P)"
CLONE="$WORK/clone"
TRUSTED="$WORK/trusted.git" # the clone's .git from before any tested code ran
SUITE_HOME="$WORK/home"
LOG="$WORK/run.log"

# Starts a command in its own process group with default signal dispositions
# (a background job of a non-interactive shell inherits SIGINT ignored, and
# nested suites must be able to trap it), stdin from /dev/null.
SPAWN='import os, signal, sys
os.setpgid(0, 0)
for s in (signal.SIGINT, signal.SIGQUIT, signal.SIGTERM, signal.SIGHUP, signal.SIGPIPE):
    signal.signal(s, signal.SIG_DFL)
fd = os.open(os.devnull, os.O_RDONLY)
os.dup2(fd, 0)
os.execvp(sys.argv[1], sys.argv[1:])'

# run_bounded <output file> <directory> <command...>: runs the command under
# the wall deadline, output to the file; sets RC.
run_bounded() {
  out="$1"
  dir="$2"
  shift 2
  ( cd "$dir" && exec python3 -I -c "$SPAWN" "$@" ) >"$out" 2>&1 &
  CHILD=$!
  wait_bounded
}

# Git on the clone without system or global config, so a caller excludes
# file or alias cannot hide or alter what status and rev-parse report. Only
# for use before the tested code runs: it reads the clone's own .git.
cgit() {
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$CLONE" "$@"
}

# Git on the clone's files with the trusted git directory (A162). It also drops
# config from the caller's environment. --no-optional-locks: status must not
# store file times in the trusted index, or a later check would skip content.
tgit() {
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_COUNT=0 GIT_CONFIG_PARAMETERS='' \
    git --no-optional-locks -C "$CLONE" --git-dir="$TRUSTED" --work-tree="$CLONE" "$@"
}

# Makes the trusted git directory from the preflighted clone; sets INDEX_OF_M.
# A real copy: the suite can write the clone's files, so none may be shared.
make_trusted() {
  cp -R "$CLONE/.git" "$TRUSTED" &&
    rm -f "$TRUSTED/index" && tgit read-tree "$M" && # an index without file times
    mkdir -p "$TRUSTED/info" &&
    echo '* -text -ident -filter !working-tree-encoding' >"$TRUSTED/info/attributes" &&
    : >"$WORK/ignore" || return 1
  if [ -f "$CLONE/.gitignore" ] && [ ! -L "$CLONE/.gitignore" ]; then
    cp "$CLONE/.gitignore" "$WORK/ignore" || return 1
  fi
  INDEX_OF_M="$(tgit ls-files -s)"
}

# The files are exactly M's, plus files that M's root .gitignore ignores. Any
# output counts, also on stderr: git exits 0 after a directory it cannot open.
tree_is_m() {
  local out
  out="$(tgit status --porcelain --untracked-files=no 2>&1)" && [ -z "$out" ] &&
    out="$(tgit ls-files --others --exclude-from="$WORK/ignore" 2>&1)" && [ -z "$out" ]
}

# The clone's own .git still has HEAD at M and M's entries in its index. Reads
# files only; git gets a copy of the index, as data.
clone_state_is_m() {
  local g="$CLONE/.git" out
  [ -d "$g" ] && [ ! -L "$g" ] && [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ] &&
    [ -f "$g/index" ] && [ ! -L "$g/index" ] && cmp -s "$g/HEAD" "$TRUSTED/HEAD" &&
    cp "$g/index" "$WORK/clone-index" &&
    out="$(GIT_INDEX_FILE="$WORK/clone-index" tgit ls-files -s 2>/dev/null)" &&
    [ "$out" = "$INDEX_OF_M" ]
}

# Live H, B and state of the PR, from one lookup: sets PR_HEAD PR_BASE.
# `lookup_pr precondition` (the first lookup only) also applies run's
# precondition before the open check (A84 addendum points 3-5): a PR that is
# not wholly the maintainer's exits 2 before anything is cloned.
lookup_pr() {
  local mode="${1:-}" refusal
  gh api "repos/$REPO/pulls/$PR" >"$WORK/pr.json" 2>"$WORK/pr.err" ||
    die 2 "PR $PR lookup in $REPO failed: $(cat "$WORK/pr.err")"
  fields="$(lme_py pr "$WORK/pr.json")" || die 2 "PR $PR lookup returned malformed data"
  # Three alphanumeric words (the helper validated them): split on purpose.
  # shellcheck disable=SC2086
  set -- $fields
  [ "$#" -eq 3 ] && is_sha "$1" && is_sha "$2" || die 2 "PR $PR lookup returned no head and base SHA"
  if [ "$mode" = precondition ]; then
    refusal="$(LME_PR="$PR" LME_DEADLINE="$READ_DEADLINE_SECONDS" LME_REPO="$REPO" \
      verify_py runnable "$WORK/pr.json" "$LOGIN")" ||
      die 2 "${refusal:-PR $PR precondition check failed}"
  fi
  [ "$3" = "open" ] || die 1 "PR $PR is $3, not open"
  PR_HEAD="$1"
  PR_BASE="$2"
}

# The remote as the trusted git directory names it, with the caller's system and
# global config (authentication). Empty when it cannot be read, which is not M.
remote_merge_sha() {
  git -C "$WORK" --git-dir="$TRUSTED" ls-remote origin "refs/pull/$PR/merge" 2>/dev/null | cut -f1
}

ensure_newline() {
  if [ -s "$1" ] && [ "$(tail -c 1 "$1" | od -An -c | tr -d ' ')" != '\n' ]; then
    printf '\n' >>"$1"
  fi
}

# --- python helper: JSON, canonical record, publication ---------------------
lme_py() {
  python3 -I - "$@" <<'PY'
import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

CHUNK_BYTES = 30 * 1024
LOG_SCHEMA = "sdg.local-macos-evidence-log/1"
HEADER = re.compile(r"^<!-- " + re.escape(LOG_SCHEMA) +
                    r" run=([0-9a-f]{16}) index=([0-9]+) total=([0-9]+) -->$", re.M)
PREVIOUS = re.compile(r"^Previous chunk: (none|https://\S+)$", re.M)
PAYLOAD = re.compile(r"^~~~base64\n((?:[A-Za-z0-9+/=]+\n)+)~~~$", re.M)


def die(msg):
    sys.stderr.write("local-macos-evidence: " + msg + "\n")
    sys.exit(1)


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def gh(args, what):
    p = subprocess.run(["gh"] + args, stdin=subprocess.DEVNULL,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        die("%s failed: %s" % (what, p.stderr.decode("utf-8", "replace").strip()))
    try:
        return json.loads(p.stdout.decode("utf-8"))
    except ValueError:
        die("%s returned no JSON" % what)


def cmd_pr(path):
    with open(path, encoding="utf-8") as f:
        pr = json.load(f)
    head = (pr.get("head") or {}).get("sha")
    base = (pr.get("base") or {}).get("sha")
    state = pr.get("state")
    for v in (head, base, state):
        if not isinstance(v, str) or not re.match(r"^[0-9A-Za-z]+$", v):
            sys.exit(1)
    print(head, base, state)


def cmd_publish():
    env = os.environ
    repo, pr, login, work = env["LME_REPO"], int(env["LME_PR"]), env["LME_LOGIN"], env["LME_WORK"]
    comments = "repos/%s/issues/%d/comments" % (repo, pr)

    def post(body, what):
        fd, tmp = tempfile.mkstemp(dir=work)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump({"body": body}, f)
        c = gh(["api", "--method", "POST", comments, "--input", tmp], what)
        os.unlink(tmp)
        url = c.get("html_url") if isinstance(c, dict) else None
        if not isinstance(url, str) or not url.startswith("https://"):
            die("%s returned no comment URL" % what)
        return url

    def fetch(url, what):
        m = re.search(r"#issuecomment-([0-9]+)$", url)
        if not m:
            die("%s: %s is not a PR comment URL" % (what, url))
        c = gh(["api", "repos/%s/issues/comments/%s" % (repo, m.group(1))], what)
        author = ((c.get("user") or {}).get("login")) if isinstance(c, dict) else None
        if author != login:
            die("%s: comment %s is authored by %r, not the authenticated %r" % (what, url, author, login))
        body = c.get("body")
        if not isinstance(body, str):
            die("%s: comment %s has no body" % (what, url))
        return body.replace("\r\n", "\n")

    with open(env["LME_LOG"], "rb") as f:
        log = f.read()
    log_sha = hashlib.sha256(log).hexdigest()
    with open(env["LME_IDENTITY"], encoding="utf-8") as f:
        identity = f.read().splitlines()
    if len(identity) != 5:
        die("the identity check printed %d lines, expected 5" % len(identity))

    # 1. The complete log as a linked chain of comments, in order.
    parts = [log[i:i + CHUNK_BYTES] for i in range(0, len(log), CHUNK_BYTES)] or [b""]
    total = len(parts)
    run_id = os.urandom(8).hex()
    prev = None
    for index, part in enumerate(parts):
        b64 = base64.b64encode(part).decode("ascii")
        lines = "".join(b64[i:i + 76] + "\n" for i in range(0, len(b64), 76))
        body = ("<!-- %s run=%s index=%d total=%d -->\n"
                "Local macOS evidence log of PR #%d, chunk %d of %d (run %s).\n"
                "Previous chunk: %s\n"
                "Chunk: %d raw bytes, SHA-256 %s. The raw bytes are the base64 lines below.\n"
                "\n~~~base64\n%s~~~\n"
                % (LOG_SCHEMA, run_id, index, total, pr, index + 1, total, run_id,
                   prev or "none", len(part), hashlib.sha256(part).hexdigest(), lines))
        prev = post(body, "posting log chunk %d of %d" % (index + 1, total))
    log_url = prev

    # 2. Walk the chain back from the last chunk and recompute the digest.
    url, recovered = log_url, []
    for index in range(total - 1, -1, -1):
        what = "reading back log chunk %d of %d" % (index + 1, total)
        body = fetch(url, what)
        h, p, d = HEADER.search(body), PREVIOUS.search(body), PAYLOAD.search(body)
        if not (h and p and d):
            die("%s: the chunk is not in the log chunk format" % what)
        if (h.group(1), int(h.group(2)), int(h.group(3))) != (run_id, index, total):
            die("%s: found run %s chunk index %s of %s" % (what, h.group(1), h.group(2), h.group(3)))
        if (p.group(1) == "none") != (index == 0):
            die("%s: wrong previous-chunk link %s" % (what, p.group(1)))
        try:
            recovered.append(base64.b64decode(d.group(1).replace("\n", ""), validate=True))
        except (ValueError, TypeError):
            die("%s: the payload is not valid base64" % what)
        url = p.group(1)
    recovered.reverse()
    if hashlib.sha256(b"".join(recovered)).hexdigest() != log_sha:
        die("the log read back from the comment chain does not match the run log digest")

    # 3. The canonical v1 record, posted only after the log is retained.
    jobs = env.get("LME_TEST_JOBS") or "<unset>"
    record = {
        "schema": env["LME_SCHEMA"],
        "repository": repo,
        "pr": pr,
        "head_sha": env["LME_HEAD"],
        "base_sha": env["LME_BASE"],
        "merge_sha": env["LME_MERGE"],
        "tree_sha": env["LME_TREE"],
        "commands": [env["LME_IDENTITY_COMMAND"], env["LME_SUITE_COMMAND"]],
        "environment": {"HOME": "<temporary>", "PATH": env["LME_SUITE_PATH"],
                        "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8",
                        "TEST_SHARD": "<unset>", "TEST_JOBS": jobs},
        "platform": {"identity_lines": identity, "macos_version": env["LME_MACOS_VERSION"],
                     "macos_build": env["LME_MACOS_BUILD"], "architecture": env["LME_ARCH"]},
        "started_utc": env["LME_STARTED"],
        "ended_utc": env["LME_ENDED"],
        "case_count": int(env["LME_CASES"]),
        "exit_codes": [0, 0],
        "preflight_clean": True,
        "postflight_clean": True,
        "runner_blob_sha": env["LME_BLOB"],
        "log_sha256": log_sha,
        "log_url": log_url,
        "log_chunk_count": total,
    }
    record["fields_sha256"] = hashlib.sha256(canonical(record).encode("utf-8")).hexdigest()
    line = canonical(record)
    body = ("<!-- %s -->\n"
            "Local macOS evidence record for PR #%d: merge %s (tree %s) of head %s into base %s; "
            "%d cases passed on macOS %s (%s, %s).\n"
            "\n~~~json\n%s\n~~~\n\n"
            "Complete log: %d linked comment(s), SHA-256 %s, last chunk %s\n\n%s\n"
            % (env["LME_SCHEMA"], pr, record["merge_sha"], record["tree_sha"], record["head_sha"],
               record["base_sha"], record["case_count"], env["LME_MACOS_VERSION"],
               env["LME_MACOS_BUILD"], env["LME_ARCH"], line, total,
               log_sha, log_url, env["LME_LIMIT"]))
    # The markers tell `run` whether a record may be, or is, on the PR (A193 D6).
    with open(os.path.join(work, "record.sending"), "w"):
        pass
    record_url = post(body, "posting the record comment")
    posted = os.path.join(work, "record.posted")
    with open(posted + ".tmp", "w", encoding="utf-8") as f:
        f.write("record_comment_url=%s\nlog_url=%s\n" % (record_url, log_url))
    os.replace(posted + ".tmp", posted)
    if line + "\n" not in fetch(record_url, "reading back the record comment"):
        die("the record comment read back from %s does not hold the posted record" % record_url)


if sys.argv[1] == "pr":
    cmd_pr(sys.argv[2])
elif sys.argv[1] == "publish":
    cmd_publish()
else:
    die("internal: unknown helper command")
PY
}

# --- 1. repository, identity of the account and PR --------------------------
REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>"$WORK/repo.err")" ||
  die 2 "cannot resolve the GitHub repository of $(pwd): $(cat "$WORK/repo.err")"
case "$REPO" in
  */*/*|/*|*/|*[!A-Za-z0-9._/-]*|'') die 2 "malformed repository name '$REPO'" ;;
  */*) ;;
  *) die 2 "malformed repository name '$REPO'" ;;
esac
LOGIN="$(gh api user --jq .login 2>"$WORK/user.err")" || die 2 "gh is not authenticated: $(cat "$WORK/user.err")"
[ -n "$LOGIN" ] && [ "$LOGIN" != "null" ] || die 2 "gh returned no authenticated login"
MACOS_VERSION="$(sw_vers -productVersion 2>/dev/null)" || MACOS_VERSION=""
MACOS_BUILD="$(sw_vers -buildVersion 2>/dev/null)" || MACOS_BUILD=""
ARCH="$(uname -m)"
[ -n "$MACOS_VERSION" ] && [ -n "$MACOS_BUILD" ] && [ -n "$ARCH" ] ||
  die 2 "cannot read the macOS version, build and architecture"

lookup_pr precondition
H="$PR_HEAD"
B="$PR_BASE"
echo "local-macos-evidence: $REPO PR $PR, head $H, base $B" >&2

# --- 2. fresh clone, H and M ------------------------------------------------
run_bounded "$WORK/setup.log" "$WORK" gh repo clone "$REPO" "$CLONE" -- --quiet --no-checkout
[ "$RC" -eq 0 ] || die 1 "cloning $REPO failed: $(cat "$WORK/setup.log")"
run_bounded "$WORK/setup.log" "$CLONE" git fetch --quiet --no-tags origin \
  "+refs/pull/$PR/head:refs/local-macos-evidence/head"
[ "$RC" -eq 0 ] || die 1 "fetching refs/pull/$PR/head failed: $(cat "$WORK/setup.log")"
run_bounded "$WORK/setup.log" "$CLONE" git fetch --quiet --no-tags origin \
  "+refs/pull/$PR/merge:refs/local-macos-evidence/merge"
[ "$RC" -eq 0 ] || die 1 "GitHub's merge ref refs/pull/$PR/merge is missing or cannot be fetched; H alone is never tested"

FETCHED_H="$(cgit rev-parse --verify -q 'refs/local-macos-evidence/head^{commit}')"
[ "$FETCHED_H" = "$H" ] || die 1 "the fetched PR head $FETCHED_H is not the live head $H"
M="$(cgit rev-parse --verify -q 'refs/local-macos-evidence/merge^{commit}')"
is_sha "$M" || die 1 "the merge ref does not resolve to a commit"
PARENTS="$(cgit rev-list --parents -n 1 "$M")"
[ "$PARENTS" = "$M $B $H" ] ||
  die 1 "merge ref $M does not have the live base $B then the head $H as its parents (found:${PARENTS#"$M"})"
TREE="$(cgit rev-parse "$M^{tree}")"

lookup_pr
[ "$PR_HEAD" = "$H" ] && [ "$PR_BASE" = "$B" ] ||
  die 1 "the PR moved after the first lookup (head $PR_HEAD, base $PR_BASE)"

# --- 3. the runner in M, checkout, preflight --------------------------------
BLOB="$(git hash-object --no-filters -- "$SELF")"
BLOB_IN_M="$(cgit rev-parse -q --verify "$M:local-macos-evidence.sh" 2>/dev/null)" ||
  die 1 "M has no local-macos-evidence.sh; refusing to certify a runner that is not in the tested tree"
[ "$BLOB" = "$BLOB_IN_M" ] ||
  die 1 "the running local-macos-evidence.sh (blob $BLOB) differs from the one in M ($BLOB_IN_M)"

cgit checkout --quiet --detach "$M" || die 1 "checking out M failed"
[ -z "$(cgit status --porcelain --untracked-files=all)" ] || die 1 "the preflight tree is not clean"
[ "$(cgit rev-parse HEAD)" = "$M" ] && [ "$(cgit rev-parse 'HEAD^{tree}')" = "$TREE" ] ||
  die 1 "the preflight revision or tree is not M"
CASES="$(cgit ls-tree --name-only "$M" test/cases/ | grep -c '^test/cases/[^/]*\.sh$')"
[ "$CASES" -gt 0 ] || die 1 "M has no test/cases/*.sh"

# The last moment at which the clone can be trusted (A162). The checks that
# follow the suite run once here, so that a tree they cannot pass stops now.
make_trusted || die 1 "cannot make the trusted copy of the clone's git directory"
case $'\n'"$INDEX_OF_M" in
  *$'\n160000 '*) die 1 "M has a submodule, which the checks after the suite do not support" ;;
esac
tree_is_m && clone_state_is_m || die 1 "the untouched tree of M does not pass the checks that follow the suite"

# --- 4. the two commands, in the controlled environment ---------------------
# From here on the clone may have changed: no cgit, only tgit and remote_merge_sha.
mkdir "$SUITE_HOME" || die 1 "cannot create the temporary HOME"
JOBS_ARG=""
[ -z "$JOBS" ] || JOBS_ARG="TEST_JOBS=$JOBS"
# The command is one of the two fixed strings above: split on purpose.
# shellcheck disable=SC2086
suite_env() {
  run_bounded "$1" "$CLONE" /usr/bin/env -i HOME="$SUITE_HOME" PATH="$SUITE_PATH" \
    LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 ${JOBS_ARG:+"$JOBS_ARG"} \
    SDG_EPIC_ERROR_DIR="${HOME:+$HOME/Library/Logs/sdg-epic-errors}" $2
}
log_command() {
  # log_command <command> <output file> <exit code>
  ensure_newline "$2"
  {
    printf '== local-macos-evidence: %s\n' "$1"
    cat "$2"
    printf '== exit %s: %s\n' "$3" "$1"
  } >>"$LOG"
}
show_failure() {
  echo "local-macos-evidence: last lines of '$1':" >&2
  tail -n 40 "$2" >&2
}

printf '== local-macos-evidence run: %s PR %s, head %s, base %s, merge %s, tree %s, started %s\n' \
  "$REPO" "$PR" "$H" "$B" "$M" "$TREE" "$STARTED_UTC" >"$LOG"

echo "local-macos-evidence: $IDENTITY_COMMAND" >&2
suite_env "$WORK/identity.out" "$IDENTITY_COMMAND"
IDENTITY_RC="$RC"
log_command "$IDENTITY_COMMAND" "$WORK/identity.out" "$IDENTITY_RC"
if [ "$IDENTITY_RC" -ne 0 ]; then
  show_failure "$IDENTITY_COMMAND" "$WORK/identity.out"
  die 1 "the platform identity check failed (exit $IDENTITY_RC); the suite did not run"
fi
[ "$(grep -c '' "$WORK/identity.out")" -eq 5 ] ||
  die 1 "the platform identity check did not print exactly five identity lines"

echo "local-macos-evidence: $SUITE_COMMAND (76 to 80 minutes; output in $WORK/suite.out)" >&2
suite_env "$WORK/suite.out" "$SUITE_COMMAND"
SUITE_RC="$RC"
log_command "$SUITE_COMMAND" "$WORK/suite.out" "$SUITE_RC"
if [ "$SUITE_RC" -ne 0 ]; then
  show_failure "$SUITE_COMMAND" "$WORK/suite.out"
  die 1 "the suite failed (exit $SUITE_RC)"
fi

# --- 5. complete count, postflight, live identity ---------------------------
summary_count() {
  # summary_count <regex with one number>: the number of the only matching line
  if [ "$(LC_ALL=C grep -c "$1" "$WORK/suite.out")" -ne 1 ]; then
    return 1
  fi
  LC_ALL=C grep "$1" "$WORK/suite.out" | tr -cd '0-9'
}
RUN_COUNT="$(summary_count '^Cases run: [0-9][0-9]*$')" ||
  die 1 "the suite output has no single 'Cases run: N' summary"
PASS_COUNT="$(summary_count '^Tests: [0-9][0-9]* passed\.$')" ||
  die 1 "the suite output has no single passing 'Tests: N passed.' summary"
[ "$RUN_COUNT" = "$CASES" ] && [ "$PASS_COUNT" = "$CASES" ] ||
  die 1 "the suite ran $RUN_COUNT cases ($PASS_COUNT passed), but M has $CASES test/cases/*.sh files"

# Everything after the counts runs as one child under the wall deadline and the
# signal traps (A193 D5): tree checks, live lookups, publication (section 6).
after_suite() {
  tree_is_m || die 1 "the run changed the tested tree, or it cannot be checked (postflight status is not clean)"
  clone_state_is_m || die 1 "the run changed the clone's tested revision or index, or they cannot be read"
  ENDED_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  lookup_pr
  [ "$PR_HEAD" = "$H" ] && [ "$PR_BASE" = "$B" ] ||
    die 1 "the PR moved during the run (head $PR_HEAD, base $PR_BASE)"
  [ "$(remote_merge_sha)" = "$M" ] || die 1 "GitHub's merge ref moved during the run"

  # --- 6. publication ---------------------------------------------------------
  echo "local-macos-evidence: publishing the log and the record on PR $PR" >&2
  LME_REPO="$REPO" LME_PR="$PR" LME_LOGIN="$LOGIN" LME_WORK="$WORK" LME_LOG="$LOG" \
    LME_IDENTITY="$WORK/identity.out" LME_SCHEMA="$SCHEMA" LME_HEAD="$H" LME_BASE="$B" \
    LME_MERGE="$M" LME_TREE="$TREE" LME_IDENTITY_COMMAND="$IDENTITY_COMMAND" \
    LME_SUITE_COMMAND="$SUITE_COMMAND" LME_SUITE_PATH="$SUITE_PATH" LME_TEST_JOBS="$JOBS" \
    LME_MACOS_VERSION="$MACOS_VERSION" LME_MACOS_BUILD="$MACOS_BUILD" LME_ARCH="$ARCH" \
    LME_STARTED="$STARTED_UTC" LME_ENDED="$ENDED_UTC" LME_CASES="$CASES" LME_BLOB="$BLOB" \
    LME_LIMIT="$LIMIT_TEXT" lme_py publish && return 0
  # Once the record was sent, the parent says what may be on the PR.
  [ ! -f "$WORK/record.sending" ] || exit 1
  die 1 "publication failed"
}

# The tested code could have written markers of its own into the work directory.
rm -rf "$WORK/record.sending" "$WORK/record.posted" || die 1 "cannot clear the publication markers"
AFTER_SUITE=1
check_deadline
# Its own process group, so that stopping it also ends a blocked git or gh.
set -m
(
  set +m
  trap - EXIT INT HUP TERM
  after_suite
) </dev/null &
CHILD=$!
set +m
wait_bounded

if [ "$RC" -ne 0 ]; then
  if [ -f "$WORK/record.sending" ]; then
    url="$(sed -n 's/^record_comment_url=//p' "$WORK/record.posted" 2>/dev/null)"
    echo "local-macos-evidence: publication failed after the record was sent; a record may be on PR $PR${url:+ ($url)}. Check with local-macos-evidence.sh verify $PR before a new run." >&2
    exit 1
  fi
  exit "$RC" # the child said why
fi
trap '' INT HUP TERM # the record is posted: a late signal changes nothing
cat "$WORK/record.posted" || die 1 "publication failed"
PUBLISHED=1
