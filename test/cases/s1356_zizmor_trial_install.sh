#!/usr/bin/env bash
# S1356 — The trial's program starts only on GitHub Actions, from a well-formed
# pin, after its hash matched (#1170 AC2, AC5; A148 D2).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import os, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import zizmor_trial_fixture as z

lab = z.Lab("S1356", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "sample.yml")
one = {"a.yml": z.workflow("a")}


def refused(what, r, fetched, **expect):
    lab.did_not_run(what, r, sample_ok=False, **expect)
    if r.calls:
        lab.bad(what, "the program was started")
    if fetched and not r.curl:
        lab.bad(what, "curl was not started")
    if not fetched and r.curl:
        lab.bad(what, "curl was started: %r" % r.curl)


# Control: the good pin runs, through the curl on PATH.
tree = lab.tree(files=one)
r = tree.run()
lab.done("good pin", r, 1, [])
if not any(tree.pin["url"] in c for c in r.curl):
    lab.bad("good pin", "curl was not started on the pinned URL: %r" % r.curl)
if not r.calls:
    lab.bad("good pin", "the program was not started")

# Guard: without GITHUB_ACTIONS=true nothing is read, fetched or started.
for what, value in (("GITHUB_ACTIONS unset", None), ("GITHUB_ACTIONS=false", "false"),
                    ("GITHUB_ACTIONS empty", "")):
    tree = lab.tree(files=one)
    r = tree.run(actions=value)
    refused(what, r, False, annotated=False)
    os.remove(tree.pin_path)
    without_pin = tree.run(actions=value)
    if without_pin.out != r.out:
        lab.bad(what, "the pin is read before the guard: %r and %r" % (r.out, without_pin.out))

# A pin that is not well formed stops the run before any download.
tree = lab.tree(files=one)
rows = ["%s\t%s\n" % (k, tree.pin[k]) for k in z.KEYS]
digest = tree.pin["sha256"]
pins = []
for i, key in enumerate(z.KEYS):
    pins.append(("missing " + key, "".join(rows[:i] + rows[i + 1:])))
    pins.append(("doubled " + key, "".join(rows + [rows[i]])))
    pins.append(("empty " + key, "".join(rows[:i] + [key + "\t\n"] + rows[i + 1:])))
pins.append(("unknown row", "".join(rows) + "mirror\tfile:///zzqa\n"))
pins.append(("blank row", rows[0] + "\n" + "".join(rows[1:])))
for what, value in (("hash of 63 digits", digest[:-1]), ("hash of 65 digits", digest + "0"),
                    ("hash that is not hex", "g" * 64), ("hash with a prefix", "sha256:" + digest)):
    pins.append((what, "".join(rows[:2] + ["sha256\t%s\n" % value] + rows[3:])))
for what, text in pins:
    tree.write_pin(text)
    refused("pin: " + what, tree.run(), False)
os.remove(tree.pin_path)
refused("pin: no file", tree.run(), False)

# A wrong hash: fetched, and never started.
last = "0" if digest[-1] != "0" else "1"
for what, value in (("all zeros", "0" * 64), ("last digit wrong", digest[:-1] + last)):
    tree.pin["sha256"] = value
    tree.write_pin()
    r = tree.run()
    refused("wrong hash, " + what, r, True)
# The bytes are compared before the archive is opened: junk bytes under the
# same wrong hash end exactly as a good archive does.
z.write(tree.archive, b"zzqa: not an archive")
junk = tree.run()
refused("wrong hash, junk bytes", junk, True)
if junk.out != r.out:
    lab.bad("wrong hash", "the archive is opened before the hash is compared: %r and %r"
            % (r.out, junk.out))

tree = lab.tree(files=one)
tree.pin["url"] += ".gone"
tree.write_pin()
refused("failed download", tree.run(), True)

tree = lab.tree(files=one, members=[("zzqa.txt", "no program here\n")])
refused("archive without the member", tree.run(), True)
tree = lab.tree(files=one)
tree.pin["member"] = "zzqa-other"
tree.write_pin()
refused("member name not in the archive", tree.run(), True)

tree = lab.tree(files=one, members=[("zizmor", "#!/nonexistent/zzqa-interpreter\n")])
refused("program that cannot start", tree.run(), True, reason="program did not start")

# Only the one named member is written out.
tree = lab.tree(files=one)
tree.pack([("zzqa-extra", "extra\n"), ("../zzqa-escape", "escape\n"),
           ("zizmor", tree.program)])
tree.pin["sha256"] = z.hashlib.sha256(z.read(tree.archive)).hexdigest()
tree.write_pin()
r = tree.run()
lab.done("archive with more members", r, 1, [])
if any("zzqa-extra" in c["beside"] or c["above"] for c in r.calls):
    lab.bad("archive with more members", "another member was written beside the program")
for directory, _, names in os.walk(sandbox):
    for name in names:
        if name in ("zzqa-extra", "zzqa-escape"):
            lab.bad("archive with more members", "written out: %s" % name)
CASE
[ $? -eq 0 ] || fail "S1356 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
