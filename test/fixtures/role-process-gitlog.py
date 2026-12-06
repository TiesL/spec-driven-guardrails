#!/usr/bin/env python3
"""test/fixtures/role-process-gitlog.py — reads the git call log of a Codex run
(A69 addendum 3: no git runs in the role clone after the launch starts).

  role-process-gitlog.py after <log> <clone> <top>       the calls after the child started
  role-process-gitlog.py violations <log> <clone> <top>  those calls that run git in or on the clone
  role-process-gitlog.py fetches <log> <clone> <top>     the allowed fetch calls (one line each)
  role-process-gitlog.py verbs <log> <clone> <top>       the git verb of every call after the child started

The log is written by the PATH git shim of test/fixtures/role-process-helpers.sh:
one line per call, the working directory first, then the arguments, tab separated,
and a `CHILD-START<TAB><cwd>` line written by the stub `codex` when the child
starts. Only the last CHILD-START counts for `after`. A call is a violation when
its working directory is the clone or below it, or an argument points git at the
clone (-C, --git-dir, --work-tree, a path or a file:// URL), except the one
fetch of F1-A: run in the invoking clone's top level, `fetch file://<clone> ...`.
A test fixture, not a test: run with python3 -I.
"""
import os
import sys


def real(p):
    return os.path.realpath(p)


def calls(log):
    out = []
    started = False
    for line in open(log, encoding="utf-8", errors="replace").read().split("\n"):
        if not line:
            continue
        f = line.split("\t")
        if f[0] == "CHILD-START":
            out = []
            started = True
            continue
        if started:
            out.append(f)
    return out


def verb(args):
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"):
            i += 2
            continue
        if a.startswith("-"):
            i += 1
            continue
        return a
    return ""


def in_clone(path, clone):
    r = real(path) if os.path.isabs(path) else path
    return r == clone or r.startswith(clone + os.sep)


def is_allowed_fetch(f, clone, top):
    cwd, args = f[0], f[1:]
    if real(cwd) != top or verb(args) != "fetch":
        return False
    urls = [a for a in args if a.startswith("file://")]
    return len(urls) == 1 and real(urls[0][len("file://"):]) == clone


def violates(f, clone, top):
    if is_allowed_fetch(f, clone, top):
        return False
    cwd, args = f[0], f[1:]
    if in_clone(cwd, clone):
        return True
    i = 0
    while i < len(args):
        a = args[i]
        vals = []
        if a in ("-C", "--git-dir", "--work-tree") and i + 1 < len(args):
            vals.append(args[i + 1])
        for pre in ("--git-dir=", "--work-tree="):
            if a.startswith(pre):
                vals.append(a[len(pre):])
        if a.startswith("file://"):
            vals.append(a[len("file://"):])
        if os.path.isabs(a):
            vals.append(a)
        for v in vals:
            base = v
            if os.path.basename(base) == ".git":
                base = os.path.dirname(base)
            if in_clone(v, clone) or in_clone(base, clone):
                return True
        i += 1
    return False


def main():
    if len(sys.argv) != 5:
        sys.stderr.write(__doc__)
        return 2
    mode, log, clone, top = sys.argv[1:5]
    clone, top = real(clone), real(top)
    cs = calls(log)
    if mode == "after":
        for f in cs:
            print("\t".join(f))
    elif mode == "violations":
        for f in cs:
            if violates(f, clone, top):
                print("\t".join(f))
    elif mode == "fetches":
        for f in cs:
            if is_allowed_fetch(f, clone, top):
                print("\t".join(f[1:]))
    elif mode == "verbs":
        for f in cs:
            print(verb(f[1:]))
    else:
        sys.stderr.write(__doc__)
        return 2
    return 0


sys.exit(main())
