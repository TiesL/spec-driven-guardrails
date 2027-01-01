#!/usr/bin/env bash
# S1372 — The trial installs only on GitHub Actions, from a well-formed pin,
# with one exact pip call and no weaker second attempt (#1171 AC3, AC7; A152
# Decision 2). Also: a pin file that pip could read differently from the form
# check is refused (#1217 AC2; A152 addendum 5 point 2).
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
import skillspector_trial_fixture as s

lab = s.Lab("S1372", root, sandbox)
lab.selfcheck()
lab.require("trial.py", "launch.py")


def refused(what, r, started=(), **expect):
    lab.did_not_run(what, r, **expect)
    roles = [c["role"] for c in r.calls]
    if roles != list(started):
        lab.bad(what, "expected the calls %r, got %r" % (list(started), roles))


# --- The good pin: one environment, one pip call, then the control -------------
tree = lab.tree()
r = tree.run()
lab.done("good pin", r, 1, [])
roles = [c["role"] for c in r.calls]
if roles[:4] != ["venv", "pip", "sudo", "control"] or roles.count("venv") != 1 \
        or roles.count("pip") != 1 or "other" in roles:
    lab.bad("good pin", "expected one venv, one pip, then the control first: %r" % roles)
for call in r.of("venv", "pip"):
    env = {k: v for k, v in call["env"].items() if k not in s.ENV_NOISE}
    if set(env) - {"PATH", "HOME", "PIP_CONFIG_FILE"}:
        lab.bad(call["role"], "the environment is not emptied: %r" % sorted(env))
for call in r.of("pip"):
    env = call["env"]
    if env.get("PIP_CONFIG_FILE") != "/dev/null":
        lab.bad("pip", "a configuration file can change the install: %r" % env.get("PIP_CONFIG_FILE"))
    if not env.get("PATH") or not env.get("HOME") or env["HOME"] == tree.home:
        lab.bad("pip", "no PATH, or no scratch HOME")
    if not call["program"].startswith(tree.tmp + os.sep):
        lab.bad("pip", "not the pip of a scratch environment: %r" % call["program"])
    given = []
    for word in call["rest"][:-1]:
        given += word.split("=", 1) if word.startswith("--") else [word]
    if sorted(given) != sorted(s.PIP):
        lab.bad("pip", "expected %r and the pin, got %r" % (s.PIP, call["rest"]))
    if call["pin"] != s.PIN:
        lab.bad("pip", "installs from something else than pin.txt: %r" % call["pin"])

# --- The guard: elsewhere nothing is read or started ----------------------------
for what, value in (("GITHUB_ACTIONS unset", None), ("GITHUB_ACTIONS=false", "false"),
                    ("GITHUB_ACTIONS empty", "")):
    tree = lab.tree()
    r = tree.run(actions=value)
    refused(what, r, annotated=False)
    os.remove(tree.pin_path)
    without_pin = tree.run(actions=value)
    if without_pin.out != r.out:
        lab.bad(what, "the pin is read before the guard: %r and %r" % (r.out, without_pin.out))

# --- A pin that is not well formed starts nothing ---------------------------------
good, other = s.PIN.splitlines()[1:]
name, digest = good.split(" --hash=sha256:")
pins = [
    ("no file", None), ("empty", ""), ("comments only", "# nothing\n"),
    ("the tool is not in it", other + "\n"),
    ("no hash", name + "\n" + other + "\n"),
    ("no hash on another package", good + "\n" + other.split(" ")[0] + "\n"),
    ("two hashes", good + " --hash=sha256:" + "0" * 63 + "c\n"),
    ("hash of 63 digits", good[:-1] + "\n"), ("hash of 65 digits", good + "0\n"),
    ("hash that is not hex", name + " --hash=sha256:" + "g" * 64 + "\n"),
    ("another hash type", name + " --hash=sha512:" + digest + "\n"),
    ("a range", good.replace("==", ">=") + "\n"), ("a wildcard", good.replace("9.9.9", "9.*") + "\n"),
    ("no version", good.replace("==9.9.9", "") + "\n"),
    ("a marker", good.replace(" --hash", " ; python_version > '3' --hash") + "\n"),
    ("a URL", good + "\nzzqa-url @ https://zzqa.invalid/a.whl --hash=sha256:" + digest + "\n"),
    ("an option line", "--extra-index-url https://zzqa.invalid/simple\n" + good + "\n"),
    ("another file", good + "\n-r other.txt\n"),
    ("a doubled name", good + "\n" + other + "\n" + other + "\n"),
]


def malformed(what, pin):
    refused("pin: " + what, lab.tree(pin=pin).run())


lab.each([lambda a=a: malformed(*a) for a in pins])

# --- Text that pip could read as more than a comment (#1217; A152 addendum 5) ------
# pip ends a line at more characters than "\n", and follows a declared encoding.
hidden = "zzqa-hidden==1.0.0 --hash=sha256:" + "0" * 63 + "d"
first, rest = s.PIN.split("\n", 1)
# In UTF-7, +AAo- is a line end.
utf7 = "# zzqa+AAo-" + hidden + "\n"
disguised = [("a pin behind %r" % end, s.PIN + "# zzqa" + end + hidden + "\n")
             for end in ("\r", "\x0b", "\x0c", "\x1c", "\x1d", "\x1e", "\x85", "\u2028",
                         "\u2029")]
disguised += [
    ("an option line behind U+2028",
     s.PIN + "# zzqa\u2028--extra-index-url https://zzqa.invalid/simple\n"),
    ("UTF-7 declared in line 1", "# coding: utf-7\n" + s.PIN + utf7),
    ("UTF-7 declared in line 2", first + "\n# coding: utf-7\n" + rest + utf7),
    ("UTF-7 declared with =", "# coding=utf-7\n" + s.PIN + utf7),
]


def disguise(what, pin):
    refused("pin: " + what, lab.tree(pin=pin).run(), reason="pin is not well formed")


lab.each([lambda a=a: disguise(*a) for a in disguised])

# --- A failed install ends the run: no second call, nothing scanned ----------------
# The error text is longer than the 300 printed and holds runner commands.
noisy = "zzqa-start " + "x" * 400 + "::error file=zzqa::boom <x> $(id) `y`\n::stop-commands::zzqa end"
tail = s.cleaned(noisy[-300:])


def failed(what, stderr, code, expected):
    r = lab.tree(answers={"pip": {"exit": code, "stderr": stderr}}).run()
    refused(what, r, ["venv", "pip"], tool_said=True)
    said = [l[len(s.SAID):] for l in r.lines if l.startswith(s.SAID)]
    if said != [expected]:
        lab.bad(what, "expected tool said %r, got %r" % (expected, said))


lab.each([
    lambda: failed("pip exit 1", noisy, 1, tail),
    lambda: failed("pip exit 2", "zzqa short text", 2, "zzqa short text"),
    lambda: failed("a word on packages in the text", "zzqa Vulnerable package", 1, "withheld"),
    lambda: failed("another such word", "zzqa see the ADVISORY", 1, "withheld"),
    lambda: failed("the third such word", "zzqa OSV said no", 1, "withheld"),
    lambda: failed("such a word before the printed part", "osv " + noisy, 1, tail),
    lambda: refused("no environment", lab.tree(answers={"venv": {"exit": 1, "stderr": "zzqa"}}).run(),
                    ["venv"], tool_said=None),
])
CASE
[ $? -eq 0 ] || fail "S1372 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done
