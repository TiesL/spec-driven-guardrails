#!/usr/bin/env bash
# S1378 — Only the recorded, made-up snapshot is used; it must be shown to
# arrive on every run; a finding from the tool's built-in lists is a finding
# like any other (#1171 AC5, AC7; A152 addendum 1 points 2 and 3, addendum 2
# points 1, 3 and 5).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import copy, hashlib, json, os, re, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import skillspector_trial_fixture as s
from skillspector_trial_fixture import answer, gap, issue, put, row, skill

lab = s.Lab("S1378", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "launch.py", "snapshot.json", "snapshot.sha256")
jobs = []

# --- The snapshot arrives at every scan, written once -----------------------------------
tree = lab.tree(skills={"alpha": skill("alpha", 1), "beta": skill("beta")})
r = tree.run()
lab.done("good snapshot", r, 2, s.hits("alpha", 1))
for ecosystem in ("PyPI", "npm"):
    line = "%smade-up package reported ecosystem=%s kind=SC4" % (s.PREFIX, ecosystem)
    if line not in r.lines:
        lab.bad("good snapshot", "no line %r" % line)
expected = {e: {s.record(e)["id"] + ".json": s.record(e)} for e in ("PyPI", "npm")}
stamps = set()
for call in r.of("scan"):
    given = {e: a["members"] for e, a in call["archives"].items()}
    if given != expected:
        lab.bad("archives", "%s gets %r" % (call["key"], given))
    stamps.add(json.dumps({e: a["stamp"] for e, a in call["archives"].items()}, sort_keys=True))
    if call["env"].get(s.SETTING, "").startswith(tree.repo + os.sep):
        lab.bad("archives", "they lie in the repository")
if len(stamps) != 1:
    lab.bad("archives", "they change between two scans")
# The samples: a pair that differs only in the version.
files = {c["key"]: c["files"] for c in r.of("scan")}
old, new = files.get("package:1.0.0", {}), files.get("package:1.0.1", {})
if sorted(old) != ["SKILL.md", "package.json", "requirements.txt"] or \
        {k: v.replace("1.0.0", "1.0.1") for k, v in old.items()} != new:
    lab.bad("samples", "not a pair that differs only in the version: %r and %r" % (old, new))
elif json.loads(old["package.json"]).get("dependencies") != {s.PACKAGE: "1.0.0"} or \
        s.PACKAGE + "==1.0.0" not in old["requirements.txt"].splitlines():
    lab.bad("samples", "they do not name the made-up package as designed: %r" % old)
if [k for k, v in files.items() if not k.startswith("package:") and s.PACKAGE in repr(v)]:
    lab.bad("samples", "another scan names the made-up package")


def committed():
    """The files we ship pass the script's own check."""
    tree = lab.tree()
    for name in ("snapshot.json", "snapshot.sha256"):
        s.write(os.path.join(tree.module, name), s.read(os.path.join(lab.module, name)))
    lab.done("the committed snapshot", tree.run(), 1, [])


jobs.append(committed)


# --- A snapshot that is not the recorded one, or not made up: nothing is installed ---------
def stops(what, reason, content=None, digest=None, remove=None):
    tree = lab.tree(snapshot=content, digest=digest)
    if remove:
        os.remove(os.path.join(tree.module, remove))
    r = tree.run()
    lab.did_not_run("snapshot: " + what, r, reason=reason)
    if r.calls:
        lab.bad("snapshot: " + what, "a program was started: %r" % [c["role"] for c in r.calls])


OTHER = "snapshot does not match the record"
MADE = "snapshot is not made up"
good = s.as_text(s.records())
right = hashlib.sha256(good.encode()).hexdigest()
last = "0" if right[-1] != "0" else "1"
some = re.compile(r"snapshot \S.*")
for args in (
        ("one changed byte", OTHER, good.replace("made up", "made  up"), right + "  snapshot.json\n"),
        ("a wrong hash", OTHER, None, right[:-1] + last + "  snapshot.json\n"),
        ("all zeros as hash", OTHER, None, "0" * 64 + "  snapshot.json\n"),
        ("a hash of 63 digits", some, None, right[:-1] + "  snapshot.json\n"),
        ("the hash of another file name", some, None, right + "  other.json\n"),
        ("an empty record", some, None, "")):
    jobs.append(lambda args=args: stops(*args))
for name in ("snapshot.json", "snapshot.sha256"):
    jobs.append(lambda name=name: stops("no " + name, some, remove=name))


def changed(*steps):
    """The good records with one change: the last step is the new value."""
    records = copy.deepcopy(s.records())
    node = records[0]
    for step in steps[:-2]:
        node = node[step]
    node[steps[-2]] = steps[-1]
    return records


affected = ("affected", 0)
for what, records in (
        ("another package", changed(*affected, "package", "name", "zzqa-real-looking")),
        ("an id of another kind", changed("id", "ZZQA-2026-0001")),
        ("the made-up mark inside the id", changed("id", "ZZQA-SDG-MADE-UP-1")),
        ("another ecosystem", changed(*affected, "package", "ecosystem", "Go")),
        ("another first version", changed(*affected, "ranges", 0, "events", 0, {"introduced": "0"})),
        ("another fixed version", changed(*affected, "ranges", 0, "events", 1, {"fixed": "2.0.0"})),
        ("a last affected version",
         changed(*affected, "ranges", 0, "events", 1, {"last_affected": "1.0.0"})),
        ("another range type", changed(*affected, "ranges", 0, "type", "SEMVER")),
        ("a list of versions", changed(*affected, "versions", ["1.0.0"])),
        ("another severity", changed("database_specific", "severity", "LOW")),
        ("a withdrawn record", changed("withdrawn", "2026-01-01T00:00:00Z")),
        ("another field", changed("aliases", ["ZZQA-1"])),
        ("a second affected package", changed("affected", s.record("PyPI")["affected"] * 2)),
        ("a third record", s.records() + [s.record("PyPI", id="SDG-MADE-UP-3")]),
        ("one record", s.records()[:1]), ("two for one ecosystem", [
            s.record("PyPI"), s.record("PyPI", id="SDG-MADE-UP-2")]),
        ("no list", {"records": s.records()}), ("an empty list", [])):
    jobs.append(lambda what=what, records=records: stops(what, MADE, s.as_text(records)))
jobs.append(lambda: stops("no JSON", MADE, "zzqa"))


# --- The made-up package must be reported at the bad version only ------------------------------
def not_reported(what, kinds, names=("PyPI", "npm")):
    r = lab.tree(package_kinds=kinds).run()
    lab.did_not_run(what, r, reason=re.compile(
        r"made-up package not reported ecosystem=(%s)" % "|".join(names)))
    if lab.names(r):
        lab.bad(what, "a real skill was scanned")


found, always = {"1.0.0": ["SC4"]}, {"1.0.0": ["SC4"], "1.0.1": ["SC4"]}
lists = {"1.0.0": ["SC5", "SC6"], "1.0.1": ["SC5", "SC6"]}
for args in (
        ("neither version reported", {}),
        ("both versions reported", {"PyPI": always, "npm": always}),
        ("only PyPI reported", {"PyPI": found}, ("npm",)),
        ("only npm reported", {"npm": found}, ("PyPI",)),
        ("npm reported at both versions", {"PyPI": found, "npm": always}, ("npm",)),
        ("only the fixed version reported",
         {"PyPI": {"1.0.1": ["SC4"]}, "npm": {"1.0.1": ["SC4"]}}),
        ("findings by name alone", {"PyPI": lists, "npm": lists})):
    jobs.append(lambda args=args: not_reported(*args))


def beside_the_lists():
    both = {"1.0.0": ["SC5", "SC4", "SC6"], "1.0.1": ["SC5", "SC6"]}
    r = lab.tree(package_kinds={"PyPI": both, "npm": both}).run()
    lab.done("a lookup beside findings by name", r, 1, [])
    if sum(l.endswith(" kind=SC4") and "made-up package reported" in l for l in r.lines) != 2:
        lab.bad("a lookup beside findings by name", "not kind=SC4 for both: %r" % r.out[:900])


jobs.append(beside_the_lists)

# --- A finding from a built-in list ----------------------------------------------------------------
where = ("skills/alpha/SKILL.md", 1)
lookup_gap = gap([row("requirements.txt", error_class="UnresolvedOsvPackageVersion",
                      analyzers=["static_patterns_supply_chain_dependencies_opaque_content"])])
lookup_gap += [put(s.AC, "partially_inspected_files", 1),
               put(s.AC, "limitations", ["Analyzer static_patterns_supply_chain status: degraded."])]


def on_a_skill(kind, patch=(), gaps=None):
    r = lab.tree(answers={"skill:alpha": answer(
        put("issues", [issue(kind, severity="HIGH")]), *patch)}).run()
    lab.done("%s on a real skill%s" % (kind, ", with a lookup gap" if gaps else ""), r, 1,
             [where + (kind, "HIGH")], gaps=gaps)


def on_a_sample(kind):
    r = lab.tree(answers={
        "type:md": answer(put("issues", [issue(kind), issue("ZZ1", [("SKILL.md", 1)])])),
        "without": answer(put("issues", [issue(kind)]))}).run()
    lab.done(kind + " on a sample", r, 1, [])


for kind in ("SC4", "SC5", "SC6"):
    jobs.append(lambda kind=kind: on_a_skill(kind))
    jobs.append(lambda kind=kind: on_a_sample(kind))
jobs.append(lambda: on_a_skill("SC4", lookup_gap, {"alpha": ({"opaque_content"}, 1, 1)}))


def gap_on_a_sample(key):
    r = lab.tree(answers={key: answer(*lookup_gap)}).run()
    lab.did_not_run("a lookup gap on " + key, r, reason=re.compile(
        r"scan incomplete sample=\S+ reasons=opaque_content( .*)?"))


for key in ("package:1.0.0", "package:1.0.1"):
    jobs.append(lambda key=key: gap_on_a_sample(key))
lab.each(jobs)
CASE
[ $? -eq 0 ] || fail "S1378 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
