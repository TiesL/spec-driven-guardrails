#!/usr/bin/env bash
# S1357 — The planted sample is found on its line and both controls are refused
# before a real file is scanned, or the run says it did not run (#1170 AC4,
# AC5; A148 addendum 1).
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
import zizmor_trial_fixture as z

lab = z.Lab("S1357", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "sample.yml")
two = {"a.yml": z.workflow("a"), "b.yml": z.workflow("b")}

# A tool error text with runner commands in it, longer than the 300 printed.
noisy = "::error file=zzqa::boom <x> $(id) `y`\n::stop-commands::zzqa\n" + "x" * 400
cleaned = re.sub(r"[^A-Za-z0-9 .,_/-]", "?", noisy)


def said(what, r):
    for line in r.lines:
        if line.startswith(z.SAID):
            text = line[len(z.SAID):]
            if len(text) > 300:
                lab.bad(what, "'tool said' holds %d characters" % len(text))
            if not re.fullmatch(r"[A-Za-z0-9 .,_/?-]*", text):
                lab.bad(what, "'tool said' is not cleaned: %r" % text[:80])
            if not text.startswith(cleaned[:60]):
                lab.bad(what, "'tool said' is not the start of the error text: %r" % text[:80])


def stops(what, responses, reason=None, sample_ok=False):
    r = lab.tree(files=two, responses=responses).run()
    lab.did_not_run(what, r, reason=reason, tool_said=True, sample_ok=sample_ok)
    said(what, r)
    if r.real_calls():
        lab.bad(what, "a real file was scanned")
    if not r.calls:
        lab.bad(what, "the program was not started")


def passes(what, responses):
    r = lab.tree(files=two, responses=responses).run()
    lab.done(what, r, 2, [])
    return r


# Order: the sample, then both controls, then the real files.
r = passes("all as designed", {})
kinds = [c["kind"] for c in r.calls]
if kinds[:1] != ["sample"] or sorted(kinds[1:3]) != ["content", "syntax"] \
        or sorted(kinds[3:]) != ["a", "b"]:
    lab.bad("order", "expected sample, the two controls, then a and b; got %r" % kinds)

passes("sample with several lines, the highest on the title",
       {"sample": z.answer(14, [z.found(rows=["title", 0, 1])])})
passes("sample with another finding beside it",
       {"sample": z.answer(14, [z.found("excessive-permissions", "Medium", ["title+1"]),
                                z.found(rows=["title"])])})
passes("controls refused with the other code",
       {"syntax": z.answer(3), "content": z.answer(1)})

# The sample is missed, or found on another line.
for what, spec in (
        ("no finding", z.answer(0, stdout="[]", stderr=noisy)),
        ("another kind on the line",
         z.answer(12, [z.found("excessive-permissions", "Low", ["title"])], stderr=noisy)),
        ("one line too low", z.answer(14, [z.found(rows=["title-1"])], stderr=noisy)),
        ("one line too high", z.answer(14, [z.found(rows=["title+1"])], stderr=noisy)),
        ("a higher line than the title",
         z.answer(14, [z.found(rows=["title", "title+1"])], stderr=noisy))):
    stops("sample: " + what, {"sample": spec}, reason="sample not found")

# The scan of the sample fails.
for code in (1, 2, 3, 101):
    stops("sample: exit %d" % code, {"sample": z.answer(code, stderr=noisy)},
          reason="sample scan exit=%d" % code)
for what, spec in (
        ("exit 0 with findings", z.answer(0, [z.found(rows=["title"])], stderr=noisy)),
        ("exit 14 with no finding", z.answer(14, stdout="[]", stderr=noisy)),
        ("output that is not JSON", z.answer(14, stdout="zzqa", stderr=noisy))):
    stops("sample: " + what, {"sample": spec})

# A control that is not refused.
for name in ("syntax", "content"):
    for code, spec in (
            (0, z.answer(0, stdout="[]", stderr=noisy)),
            (14, z.answer(14, [z.found()], stderr=noisy)),
            (2, z.answer(2, stderr=noisy)),
            (101, z.answer(101, stderr=noisy))):
        stops("control %s, exit %d" % (name, code), {name: spec},
              reason="control %s not refused exit=%d" % (name, code), sample_ok=None)
CASE
[ $? -eq 0 ] || fail "S1357 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
