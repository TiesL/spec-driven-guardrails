#!/usr/bin/env bash
# test/fixtures/link2-helpers.sh — shared fixture helpers for the #767
# scenarios (S758-S773, A71; #780 for S771-S773). Source after test/lib.sh and
# test/fixtures/pipeline-371-helpers.sh. Not a test case.
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.
# Hermetic: no network. The fake `gh` is a small Python program serving
# state files from $FAKE_LINK2 (byte-exact bodies), logging every call.
#
# State files in $FAKE_LINK2:
#   calls.log                  one line per call: the arguments, space-joined
#   issues.json                `gh issue list ...` answer, [{number, body}]
#   fail-issue-list            makes the issue list call fail
#   comment-<id>.json          `issues/comments/<id>` answer
#   issue-<n>.body             issue <n>'s current body (raw bytes)
#   issue-read-<k>.body        the k-th issue read (1-based) answers this body
#   fail-issue-read-<k>        the k-th issue read fails (network error)
#   patch-<k>.json             the k-th PATCH request body, as received
#   fail-patch-<k>             the k-th PATCH fails and changes nothing
#   truncate-patch-<k>         a byte count: the k-th PATCH stores only that
#                              many leading bytes of the body it received (a
#                              partial landing every later read serves) (#780)
#   edit-before-read-<k>.body  written into issue-<n>.body just before the
#                              k-th issue read is served: a third party's
#                              saved edit that persists (#780)
#   pr-<n>.json                `pulls/<n>` answer; fail-pr makes it fail
#   ts-<ref>.md                raw TEST-SCENARIOS.md at <ref> ("/" -> "_");
#                              missing is an HTTP 404; fail-ts-<ref> a 500
#   no-review-marker           `gh pr view` carries no review marker
#   fail-all                   every call fails (no network)

LINK2_HEAD_SHA="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

# fake_gh_link2: builds the fake, echoes its bin directory. Needs
# FAKE_LINK2 exported (link2_state does that).
fake_gh_link2() {
  local bin="$SANDBOX/fakegh-link2"
  mkdir -p "$bin"
  cat > "$bin/gh" <<'GHEOF'
#!/usr/bin/env python3
import json, os, subprocess, sys
D = os.environ["FAKE_LINK2"]
args = sys.argv[1:]
with open(os.path.join(D, "calls.log"), "a") as log:
    log.write(" ".join(args) + "\n")

def has(name):
    return os.path.exists(os.path.join(D, name))

def path(name):
    return os.path.join(D, name)

def fail(msg="gh: could not connect (network error)"):
    sys.stderr.write(msg + "\n")
    sys.exit(1)

def bump(name):
    p = path(name)
    k = int(open(p).read()) + 1 if os.path.exists(p) else 1
    open(p, "w").write(str(k))
    return k

def out_json(obj, jq):
    text = json.dumps(obj)
    if jq:
        r = subprocess.run(["jq", "-r", jq], input=text.encode(), stdout=subprocess.PIPE)
        sys.stdout.buffer.write(r.stdout)
        sys.exit(r.returncode)
    sys.stdout.write(text)
    sys.exit(0)

if has("fail-all"):
    fail()

if args[:2] == ["issue", "list"]:
    if has("fail-issue-list"):
        fail()
    issues = json.load(open(path("issues.json"), encoding="utf-8")) if has("issues.json") else []
    if "--jq" in args:
        for i in issues:
            sys.stdout.write((i.get("body") or "") + "\n")
        sys.exit(0)
    sys.stdout.write(json.dumps(issues))
    sys.exit(0)

if args[:2] == ["pr", "view"]:
    sha = "1111111111111111111111111111111111111111"
    body = "no review yet" if has("no-review-marker") else "<!-- pre-merge-review:done sha=%s -->" % sha
    sys.stdout.write(json.dumps({"headRefOid": sha, "comments": [{"body": body}]}))
    sys.exit(0)

if not args or args[0] != "api":
    fail("gh: unknown command for this fake")

method, ep, inp, jq, i = "GET", None, None, None, 1
while i < len(args):
    a = args[i]
    if a in ("-X", "--method"):
        method = args[i + 1]; i += 2
    elif a == "--input":
        inp = args[i + 1]; i += 2
    elif a in ("--jq", "-q"):
        jq = args[i + 1]; i += 2
    elif a in ("-H", "--header", "-f", "-F"):
        i += 2
    elif a.startswith("-"):
        i += 1
    else:
        if ep is None:
            ep = a
        i += 1
ep = ep or ""
if ep.startswith("repos/"):
    ep = ep.split("/", 3)[3] if ep.count("/") >= 3 else ""

parts = ep.split("?")[0].split("/")
if parts[:2] == ["issues", "comments"] and len(parts) == 3:
    if not has("comment-%s.json" % parts[2]):
        fail("gh: Not Found (HTTP 404)")
    out_json(json.load(open(path("comment-%s.json" % parts[2]), encoding="utf-8")), jq)

if parts[0] == "issues" and len(parts) == 2:
    n = parts[1]
    if method == "PATCH":
        k = bump("patches")
        raw = open(inp, "rb").read()
        open(path("patch-%d.json" % k), "wb").write(raw)
        if has("fail-patch-%d" % k):
            fail()
        body = json.loads(raw.decode("utf-8"))["body"].encode("utf-8", "surrogatepass")
        if has("truncate-patch-%d" % k):
            body = body[:int(open(path("truncate-patch-%d" % k)).read())]
        open(path("issue-%s.body" % n), "wb").write(body)
        out_json({"number": int(n)}, None)
    k = bump("issue-reads")
    if has("edit-before-read-%d.body" % k):
        open(path("issue-%s.body" % n), "wb").write(open(path("edit-before-read-%d.body" % k), "rb").read())
    if has("fail-issue-read-%d" % k):
        fail()
    src = "issue-read-%d.body" % k if has("issue-read-%d.body" % k) else "issue-%s.body" % n
    if not has(src):
        fail("gh: Not Found (HTTP 404)")
    body = open(path(src), "rb").read().decode("utf-8", "surrogatepass")
    out_json({"number": int(n), "body": body}, jq)

if parts[0] == "pulls" and len(parts) == 2:
    if has("fail-pr") or not has("pr-%s.json" % parts[1]):
        fail()
    out_json(json.load(open(path("pr-%s.json" % parts[1]))), jq)

if parts[:2] == ["contents", "TEST-SCENARIOS.md"]:
    ref = ep.split("ref=", 1)[1] if "ref=" in ep else ""
    key = ref.replace("/", "_")
    if has("fail-ts-%s" % key):
        fail("gh: Server Error (HTTP 500)")
    if not has("ts-%s.md" % key):
        fail("gh: Not Found (HTTP 404)")
    sys.stdout.buffer.write(open(path("ts-%s.md" % key), "rb").read())
    sys.exit(0)

fail("gh: Not Found (HTTP 404)")
GHEOF
  chmod +x "$bin/gh"
  echo "$bin"
}

# link2_state: a fresh, empty $FAKE_LINK2 (exported). Call once per case
# before writing state files; call again to reset.
link2_state() {
  FAKE_LINK2="$SANDBOX/link2-state"
  export FAKE_LINK2
  rm -rf "$FAKE_LINK2"
  mkdir -p "$FAKE_LINK2"
  : > "$FAKE_LINK2/calls.log"
}

# link2_project <name> <answer>: a git project on a feature branch whose
# WORKFLOW-ADOPTION.md answers traceability-link-2 <answer>. <answer> is
# yes, no, pending, "absent" (a file without that row) or "nofile".
link2_project() {
  local p
  p="$(fresh_project "$1")"
  git -C "$p" commit -q --allow-empty -m start
  git -C "$p" checkout -q -b feature/work
  case "$2" in
    nofile) ;;
    absent) write_adoption "$p/WORKFLOW-ADOPTION.md" traceability-link-1 yes ;;
    *) write_adoption "$p/WORKFLOW-ADOPTION.md" traceability-link-2 "$2" ;;
  esac
  echo "$p"
}

# link2_issues <num> <body> [<num> <body> ...]: writes issues.json.
link2_issues() {
  python3 -I -c '
import json, sys
a = sys.argv[2:]
json.dump([{"number": int(a[i]), "body": a[i + 1]} for i in range(0, len(a), 2)],
          open(sys.argv[1], "w", encoding="utf-8"))' "$FAKE_LINK2/issues.json" "$@"
}

# link2_comment <id> <issue> <body-file>: a REST comment object on <issue>.
link2_comment() {
  python3 -I -c '
import json, sys
body = open(sys.argv[3], "rb").read().decode("utf-8")
json.dump({"id": int(sys.argv[1]), "body": body,
           "issue_url": "https://api.github.com/repos/o/r/issues/" + sys.argv[2],
           "html_url": "https://github.com/o/r/issues/%s#issuecomment-%s" % (sys.argv[2], sys.argv[1])},
          open(sys.argv[4], "w", encoding="utf-8"))' "$1" "$2" "$3" "$FAKE_LINK2/comment-$1.json"
}

# link2_pr <n> <base-ref>: pulls/<n> with LINK2_HEAD_SHA as head.
link2_pr() {
  printf '{"number":%s,"head":{"sha":"%s"},"base":{"ref":"%s"}}' "$1" "$LINK2_HEAD_SHA" "$2" \
    > "$FAKE_LINK2/pr-$1.json"
}

# link2_patches: how many PATCH calls the fake received.
link2_patches() {
  grep -c -- '-X PATCH' "$FAKE_LINK2/calls.log"
}

# link2_qa_comment <file> [<covers-line>]: a QA Test report body, marker on
# line 1, one column-0 Covers line (default the S767 line).
link2_qa_comment() {
  printf '%s\n## QA report: Test\n\nSome text naming S9 in passing.\n\n%s\n' \
    '<!-- model-record: stage=Test model="claude-opus-5-5" -->' \
    "${2:-**Covers:** F13, S1, S2b}" > "$1"
}

# --- #780 (S770-S772): truncation, re-read order, saved copies ----------------

# link2_truncate_patch <k> <prefix-file>: the k-th PATCH lands as only as many
# leading bytes as <prefix-file> holds.
link2_truncate_patch() {
  wc -c < "$2" | tr -d ' ' > "$FAKE_LINK2/truncate-patch-$1"
}

# link2_read_before_patch <k>: the 1-based ordinal (among issue reads) of the
# issue read logged immediately before the k-th PATCH; 0 when the call just
# before it is not an issue read; -1 when there is no k-th PATCH.
link2_read_before_patch() {
  python3 -I -c '
import re, sys
k = int(sys.argv[2]); reads = patches = prev = 0
read = re.compile(r"^api repos/[^ ]*/issues/[0-9]+$")
for line in open(sys.argv[1]):
    line = line.rstrip("\n")
    if line.startswith("api ") and " PATCH " in line:
        patches += 1
        if patches == k:
            print(prev)
            sys.exit(0)
        prev = 0
    elif read.match(line):
        reads += 1
        prev = reads
    else:
        prev = 0
print(-1)' "$FAKE_LINK2/calls.log" "$1"
}

# link2_patch_sent <k> <file>: exit 0 when the k-th PATCH sent <file>'s bytes.
link2_patch_sent() {
  python3 -I -c '
import json, sys
sent = json.load(open(sys.argv[1], encoding="utf-8"))["body"].encode("utf-8", "surrogatepass")
sys.exit(0 if sent == open(sys.argv[2], "rb").read() else 1)' "$FAKE_LINK2/patch-$1.json" "$2"
}
