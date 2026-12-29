#!/usr/bin/env bash
# S1358 — Each real workflow file is scanned offline on its own, and the run
# ends with findings and counts, or says it did not run and shows none (#1170
# AC3, AC5; A148 D2 and addendum 1).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import json, os, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import zizmor_trial_fixture as z

lab = z.Lab("S1358", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "sample.yml")
at = ".github/workflows/"
two = {"a.yml": z.workflow("a"), "b.yml": z.workflow("b")}

# --- A clean run, and how every call is made -----------------------------------
# b.yaml has CR LF, a byte that is not UTF-8 and no final newline.
files = {"a.yml": z.workflow("a").encode(),
         "b.yaml": b"# standin-key: b\r\nname: \xff\r\njobs: {}",
         "notes.txt": z.workflow("notes").encode(),
         "sub/c.yml": z.workflow("c").encode()}
tree = lab.tree(files=files)
r = tree.run()
lab.done("clean", r, 2, [])
kinds = sorted(c["kind"] for c in r.real_calls())
if kinds != ["a", "b"]:
    lab.bad("clean", "expected one call each for a.yml and b.yaml, got %r" % kinds)
for call in r.calls:
    what = "call on " + call["kind"]
    if sorted(call["argv"]) != sorted(z.OPTIONS + [z.SCAN_PATH]):
        lab.bad(what, "arguments %r" % call["argv"])
    if call["files"] != [z.SCAN_PATH]:
        lab.bad(what, "the working directory holds %r" % call["files"])
    if call["cwd"].startswith(os.path.realpath(tree.repo)):
        lab.bad(what, "runs inside the repository: %r" % call["cwd"])
    env = call["env"]
    extra = sorted(set(env) - z.ENV_ALLOWED)
    if extra:
        lab.bad(what, "the environment is not emptied: %r" % extra)
    if not env.get("PATH") or not env.get("HOME"):
        lab.bad(what, "no PATH or no HOME")
    elif env["HOME"] == tree.home:
        lab.bad(what, "HOME is the caller's HOME")
    for key, name in (("a", "a.yml"), ("b", "b.yaml")):
        if call["kind"] == key and call["data"] != files[name].decode("latin-1"):
            lab.bad(what, "the copy differs from the file")
if len(set(c["cwd"] for c in r.calls)) != len(r.calls):
    lab.bad("clean", "two calls share a working directory")

# --- Findings, exact lines and counts, all four finding codes ------------------
files = {"a.yml": z.workflow("a"), "b.yaml": z.workflow("b"),
         "c.yml": z.workflow("c"), "d.yml": z.workflow("d")}
responses = {
    "a": z.answer(14, [z.found(rows=[4, 1, 4]), z.found("unpinned-uses", "High", [0])]),
    "b": z.answer(11, [z.found("kind-2", "Informational", [2])]),
    "c": z.answer(12, [z.found("artipacked", "Low", [9])]),
    "d": z.answer(13, [z.found("excessive-permissions", "Medium", [1])]),
}
r = lab.tree(files=files, responses=responses, curl_sleep=2).run()
seconds = lab.done("findings", r, 4, [
    (at + "a.yml", "2,5", "template-injection", "High"),
    (at + "a.yml", "1", "unpinned-uses", "High"),
    (at + "b.yaml", "3", "kind-2", "Informational"),
    (at + "c.yml", "10", "artipacked", "Low"),
    (at + "d.yml", "2", "excessive-permissions", "Medium")])
if seconds is not None and seconds < 2:
    lab.bad("findings", "seconds=%d leaves out the install, which took 2" % seconds)
for text in ("scan.yml", "zzqa-tool-text"):
    if text in r.out:
        lab.bad("findings", "the output holds %r" % text)

# --- A file name cannot make a line of its own ----------------------------------
names = ["sp ace.yml", "x\n::error::y.yml", "x\r::error::z.yml"]
files = {name: z.workflow("n%d" % i) for i, name in enumerate(names)}
responses = {"n%d" % i: z.answer(14, [z.found()]) for i in range(len(names))}
r = lab.tree(files=files, responses=responses).run()
stray = [l for l in r.lines
         if not l.startswith((z.PREFIX, "::notice::" + z.PREFIX))]
if stray or r.code != 0:
    lab.bad("unusual names", "exit %r, lines of another form: %r" % (r.code, stray))
if sum(l.startswith(z.PREFIX + "finding file=") for l in r.lines) != 3 \
        or not any(l.startswith(z.PREFIX + "done ") and " files=3 findings=3 " in l
                   for l in r.lines):
    lab.bad("unusual names", "expected 3 finding lines and files=3 findings=3: %r" % r.out[:600])

# --- No workflow file is a failure ----------------------------------------------
for what, files in (("an empty directory", {}),
                    ("no .yml or .yaml directly in it",
                     {"notes.txt": "x\n", "sub/c.yml": z.workflow("c")}),
                    ("no directory", None)):
    r = lab.tree(files=files).run()
    lab.did_not_run(what, r, tool_said=False)
    if r.real_calls():
        lab.bad(what, "a file was scanned")

# --- A real file fails: no finding and no count, also after other findings ------
hit = [z.found()]

# A link with a workflow name stops the run: to a file outside the directory, and
# to a directory (#1183 AC8). a.yml stands beside it and is scanned first.
for what, directory in (("a link to a file", False), ("a link to a directory", True)):
    tree = lab.tree(files={"a.yml": two["a.yml"]}, responses={"a": z.answer(14, hit)})
    target = os.path.join(tree.base, "outside")
    if directory:
        os.mkdir(target)
    else:
        z.write(target, z.workflow("linked"))
    os.symlink(target, os.path.join(tree.repo, at + "b.yml"))
    r = tree.run()
    lab.did_not_run(what, r, reason="not a regular file file=" + at + "b.yml",
                    tool_said=False)
    kinds = [c["kind"] for c in r.real_calls()]
    if kinds != ["a"]:
        lab.bad(what, "expected a.yml alone to be scanned, got %r" % kinds)


def broken(what, spec, file="b", reason=None):
    other = "a" if file == "b" else "b"
    r = lab.tree(files=two, responses={file: spec, other: z.answer(14, hit)}).run()
    lab.did_not_run(what, r, reason=reason, tool_said=False)
    if not any(c["kind"] == file for c in r.calls):
        lab.bad(what, "the failing file was not scanned")
    return r


# Both orders, so that one of them fails after the other file had findings.
for code, file in ((1, "a"), (1, "b"), (2, "b"), (3, "b"), (4, "b"), (10, "b"),
                   (15, "b"), (101, "b")):
    broken("exit %d on %s.yml" % (code, file), z.answer(code, hit), file,
           reason="scan failed file=%s%s.yml exit=%d" % (at, file, code))

# The code and the output must agree.
broken("exit 0 with findings", z.answer(0, hit))
for code in (11, 12, 13, 14):
    broken("exit %d with no finding" % code, z.answer(code, stdout="[]"))

# Output of another shape. Each variant differs from this entry in one thing.
where = {"key": {"Local": {"verbatim_path": z.SCAN_PATH}}}
good = {"ident": "template-injection",
        "determinations": {"severity": "High", "confidence": "High"},
        "locations": [{"symbolic": where,
                       "concrete": {"location": {"start_point": {"row": 1, "column": 4}}}}]}
# Control: the entry itself is accepted, so each variant fails for its change.
r = lab.tree(files=two,
             responses={"b": z.answer(14, stdout=json.dumps([good]))}).run()
lab.done("the unchanged entry", r, 2, [(at + "b.yml", "2", "template-injection", "High")])


def changed(**parts):
    entry = dict(good)
    for key, value in parts.items():
        if value is None:
            del entry[key]
        else:
            entry[key] = value
    return json.dumps([entry])


def located(point):
    return changed(locations=[{"symbolic": where,
                               "concrete": {"location": {"start_point": point}}}])


for what, text in (("nothing", ""), ("an object", "{}"), ("null", "null"),
                   ("text after the array", "[] zzqa")):
    broken("exit 0, output " + what, z.answer(0, stdout=text))
for what, text in (
        ("not JSON", "zzqa"), ("an object", json.dumps({"findings": [good]})),
        ("a number as entry", "[1]"), ("no ident", changed(ident=None)),
        ("an empty ident", changed(ident="")), ("an ident with a space", changed(ident="a b")),
        ("an ident with a command", changed(ident="x::error::y")),
        ("no determinations", changed(determinations=None)),
        ("no severity", changed(determinations={"confidence": "High"})),
        ("a severity with a space", changed(determinations={"severity": "Hi gh"})),
        ("no locations", changed(locations=None)), ("an empty location list", changed(locations=[])),
        ("no row", located({"column": 1})), ("a row that is no number", located({"row": "x"})),
        ("a good entry and a broken one", json.dumps([good, {}]))):
    broken("exit 14, output " + what, z.answer(14, stdout=text))

# For a real file the tool's own text stays unprinted.
for what, spec in (
        ("failed scan", z.answer(1, stdout="zzqa-own-text ::error::boom",
                                 stderr="zzqa-own-text ::error::boom\n")),
        ("broken output", z.answer(14, stdout="zzqa-own-text", stderr="zzqa-own-text\n"))):
    r = broken("tool text, " + what, spec)
    if "zzqa-own-text" in r.out + r.err:
        lab.bad("tool text, " + what, "the tool's text is printed")

# --- One deadline covers all calls ----------------------------------------------
tree = lab.tree(files=two)
tree.deadline("changed deadline", 60)
lab.done("a changed deadline and no hang", tree.run(), 2, [])


def hang(what, seconds, **options):
    tree = lab.tree(**options)
    tree.deadline(what, seconds)
    r = tree.run(timeout=60)
    lab.did_not_run(what, r)
    if r.seconds > 40:
        lab.bad(what, "took %d s" % r.seconds)
    return r


hang("hang on the sample", 8, files=two,
     responses={"sample": z.answer(14, [z.found(rows=["title"])], sleep=50)})
for file, other in (("a", "b"), ("b", "a")):
    hang("hang on %s.yml" % file, 8, files=two,
         responses={file: z.answer(0, stdout="[]", sleep=50), other: z.answer(14, hit)})
# Seven calls of 1.2 s each: every one is short, all together are not.
hang("many slow calls", 4, sleep=1.2,
     files={"%s.yml" % k: z.workflow(k) for k in "abcd"})
CASE
[ $? -eq 0 ] || fail "S1358 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
