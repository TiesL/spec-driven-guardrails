#!/usr/bin/env python3
"""Scenario driver for S1434 (#1219; A174 Decision 4): the local evidence run sets the epic error folder, and no
GitHub workflow does.

Usage: python3 -I lme-1219.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and exits 1 on any failure.

Seam: the public `local-macos-evidence.sh run <pr>` with the A84 adapters of test/fixtures/lme-857.py, as in S1384.
The simulated suite here also records the variable as it sees it.
"""
import importlib.util
import os
import sys

# lme-857.py reads the same two arguments and $SANDBOX when it is imported; its main() does not run.
sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location(
    "lme857", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lme-857.py"))
lme = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(lme)
check = lme.check

NAME = "SDG_EPIC_ERROR_DIR"
ENVIRONMENT_KEYS = {"HOME", "PATH", "LANG", "LC_ALL", "TEST_SHARD", "TEST_JOBS"}


class Fixture(lme.Fixture):
    """lme-857's fixture, whose simulated suite first records the variable."""

    def _suite(self, mode, lines):
        record = 'printf "%%s" "${%s-<unset>}" > %s/epic_dir\n' % (NAME, lme.q(self.out))
        return lme.Fixture._suite(self, mode, lines).replace("#!/bin/bash\n", "#!/bin/bash\n" + record, 1)


def arm(name, label, caller):
    fx = Fixture(name)
    rc, out, err = fx.run(extra=caller(fx))
    rec = lme.expect_ok(fx, rc, out, err, label)
    path = os.path.join(fx.out, "epic_dir")
    seen = "(the suite did not run)"
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            seen = f.read()
    want = fx.home + "/Library/Logs/sdg-epic-errors"
    check(seen == want, "%s: the suite saw %s=%r, expected %r" % (label, NAME, seen, want))
    check(not os.path.exists(os.path.join(fx.home, "Library")), "%s: the passing run made $HOME/Library" % label)
    if rec:
        check(set(rec.get("environment") or {}) == ENVIRONMENT_KEYS,
              "%s: record environment keys are %s, expected %s"
              % (label, sorted(rec.get("environment") or {}), sorted(ENVIRONMENT_KEYS)))


def workflows():
    folder = os.path.join(lme.ROOT, ".github", "workflows")
    names = sorted(os.listdir(folder)) if os.path.isdir(folder) else []
    check(names, "no workflow file found in .github/workflows")
    for name in names:
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            check(NAME not in f.read(), ".github/workflows/%s names %s" % (name, NAME))


os.environ.pop(NAME, None)
arm("s1434", "no value in the caller's shell", lambda fx: {})
arm("s1434-caller", "a value in the caller's shell", lambda fx: {NAME: os.path.join(fx.dir, "callers-own")})
workflows()
sys.exit(1 if lme.failures else 0)
