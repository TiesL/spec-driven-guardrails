#!/usr/bin/env bash
# test/fixtures/codex-role-launch-helpers.sh — fixture builders for the
# S910-S913 cases (#860, A87, F81): the Codex role launch Interface
# `codex-role-launch.sh -- codex exec [args...]`, run from the top level of an
# isolated role clone. Built on route-child-helpers.sh: the same stub `codex`
# (records its arguments and environment), probe stub and fixture project, so
# the launch is checked in F75's routed, off and not-yes forms. No case here
# starts a real Codex, reaches a proxy or uses the network.
#
# Source after test/lib.sh and test/fixtures/route-child-helpers.sh, after
# sandbox_create. Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

CRL_LAUNCH="$TEST_REPO_ROOT/codex-role-launch.sh"

# crl_init: rc_init, then the launcher as RC_LAUNCH, the fixture project
# ($RC_TOP, a standalone repository with a real .git directory and one
# commit) as the isolated role clone and the working directory.
#   CRL_CLONE  the clone's top level;  CRL_GIT  its canonical .git directory
#   CRL_OTHER  an unrelated isolated clone (also with a real .git directory)
crl_init() {
  rc_init
  RC_LAUNCH=(/bin/bash "$CRL_LAUNCH")
  CRL_CLONE="$RC_TOP"
  RC_CWD="$CRL_CLONE"
  crl_seed "$CRL_CLONE"
  CRL_GIT="$(crl_real "$CRL_CLONE/.git")"
  CRL_OTHER="$RC/other"
  mkdir -p "$CRL_OTHER"
  git -C "$CRL_OTHER" init -q -b main
  crl_seed "$CRL_OTHER"
}

# crl_seed <repo>: commits whatever is in <repo> (at least one file), with
# hooks disabled and the test identity from sandbox_create.
crl_seed() {
  [ -e "$1/README" ] || echo fixture >"$1/README"
  git -C "$1" add -A
  git -C "$1" -c core.hooksPath=/dev/null commit -q -m seed --allow-empty
}

# crl_real <path>: the canonical absolute path (symlinks resolved).
crl_real() {
  python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"
}

# crl_child_args: the stub child's arguments, one per line (newlines inside an
# argument shown as \n). Empty when no child started.
crl_child_args() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" <<'PY'
import sys
data = open(sys.argv[1], "rb").read()
for a in data.split(b"\0")[:-1]:
    print(a.decode("utf-8", "replace").replace("\n", "\\n"))
PY
}

# crl_grants: one line per writable-root grant in the child's arguments, as
# `--add-dir <DIR>` or `--add-dir=<DIR>`; prints each DIR exactly as given
# (A87: the launch passes the canonical path, so no resolving here).
crl_grants() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" <<'PY'
import sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
if "--" in args:
    args = args[:args.index("--")]  # after a lone --: prompt text, not options
i = 0
while i < len(args):
    a = args[i]
    if a == "--add-dir":
        print(args[i + 1] if i + 1 < len(args) else "<missing value>")
        i += 2
        continue
    if a.startswith("--add-dir="):
        print(a.split("=", 1)[1])
    i += 1
PY
}

# crl_sandbox_mode: the sandbox modes the child's arguments select, one per
# line (`-s X`, `--sandbox X`, `--sandbox=X`, `-sX`).
crl_sandbox_mode() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" <<'PY'
import sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
if "--" in args:
    args = args[:args.index("--")]  # after a lone --: prompt text, not options
i = 0
while i < len(args):
    a = args[i]
    if a in ("-s", "--sandbox"):
        print(args[i + 1] if i + 1 < len(args) else "<missing value>")
        i += 2
        continue
    if a.startswith("--sandbox="):
        print(a.split("=", 1)[1])
    elif a.startswith("-s") and len(a) > 2 and not a.startswith("--"):
        print(a[2:])
    i += 1
PY
}

# crl_approvals: the approval_policy overrides the child's arguments carry
# before a lone `--`, one raw value per line (`-c K=V`, `-cK=V`, `--config K=V`,
# `--config=K=V`).
crl_approvals() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" <<'PY2'
import sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
if "--" in args:
    args = args[:args.index("--")]  # after a lone --: prompt text, not options
i = 0
while i < len(args):
    a = args[i]
    v = None
    if a in ("-c", "--config"):
        v = args[i + 1] if i + 1 < len(args) else ""
        i += 1
    elif a.startswith("--config="):
        v = a[len("--config="):]
    elif a.startswith("-c") and not a.startswith("--"):
        v = a[2:]
    if v is not None and v.split("=", 1)[0].strip() == "approval_policy":
        print(v.split("=", 1)[1] if "=" in v else "")
    i += 1
PY2
}

# crl_widening: prints every child argument that widens the sandbox or the
# network beyond workspace-write plus one grant: a bypass flag, a working-root
# change, danger-full-access, a writable_roots or network_access override,
# the network-enabling sandbox_permissions, a managed worktree.
crl_widening() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" <<'PY'
import re, sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
if "--" in args:
    args = args[:args.index("--")]  # after a lone --: prompt text, not options
bad = re.compile(r"^(--dangerously-bypass-approvals-and-sandbox|--full-auto|--worktree|-C|--cd(=.*)?)$"
                 r"|danger-full-access|network_access|writable_roots|sandbox_permissions|network-access")
for a in args:
    if bad.search(a):
        print(a)
PY
}

# crl_launch_ok <label> [caller args after `exec`...]: runs the launcher with
# `-- $RC/bin/codex exec <caller args>` and asserts the A87 launch shape:
# exit 0, the child started, `exec` first, exactly one grant, literally the
# clone's canonical .git directory, sandbox mode exactly `workspace-write`
# once, no widening argument, and the caller's arguments kept, in order, at
# the end.
crl_launch_ok() {
  local label="$1" grants modes wid tail n want
  shift
  rc_run -- "$RC/bin/codex" exec "$@"
  [ "$rc_status" = 0 ] && [ "$rc_started" = 1 ] \
    || { fail "$label — the launch did not start the child: exit $rc_status, stderr: $rc_err"; return 0; }
  [ "$(crl_child_args | head -n 1)" = exec ] || fail "$label — the child's first argument is not exec: $(crl_child_args | head -n 1)"
  grants="$(crl_grants)"
  [ "$grants" = "$CRL_GIT" ] || fail "$label — the grants are not exactly the clone's .git once: got [$grants], expected [$CRL_GIT]"
  modes="$(crl_sandbox_mode)"
  [ "$modes" = workspace-write ] || fail "$label — the sandbox mode is not exactly workspace-write once: [$modes]"
  wid="$(crl_widening)"
  [ -z "$wid" ] || fail "$label — the child gets a widening argument: [$wid]"
  n=$#
  if [ "$n" -gt 0 ]; then
    tail="$(crl_child_args | tail -n "$n")"
    want="$(printf '%s\n' "$@")"
    [ "$tail" = "$want" ] || fail "$label — the caller's arguments are not kept at the end: got [$tail], expected [$want]"
  fi
  return 0
}

# crl_refused <label> [args for the launcher...]: runs the launcher and
# asserts a refusal before launch: non-zero exit, no child started, no probe
# call (route-child.sh not reached), a non-empty message. Prints nothing.
crl_refused() {
  local label="$1"
  shift
  rc_run "$@"
  [ "$rc_status" != 0 ] || fail "$label — exit 0, expected a refusal"
  [ "$rc_started" = 0 ] || fail "$label — the child was started: $(crl_child_args | tr '\n' ' ')"
  [ "$rc_probe_calls" = 0 ] || fail "$label — the probe ran, so the refusal came after routing began"
  [ -n "$rc_err" ] || fail "$label — the refusal has no message"
  return 0
}
