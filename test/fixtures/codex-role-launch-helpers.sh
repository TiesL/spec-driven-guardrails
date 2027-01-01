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
  # The launcher refuses a Codex home with an MCP server (#1238; A189 D2), so its cases use their own config.
  rc_codex_config no-mcp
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

# The settings the launcher inserts itself beside A87's set (#1035, A107
# addendum 6 §3; #1238, A189 D1): no network, no web search, no account
# connectors and no plugins, whatever config.toml says. `mcp_servers={}` is gone
# (it removed nothing); the launcher's own refusal takes its place.
CRL_OWN=('sandbox_workspace_write.network_access=false' 'web_search="disabled"' 'features.apps=false' 'features.plugins=false')

# The variables the launcher removes from the child (the same section).
CRL_TOKENS="GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN"

# crl_set_tokens: puts a fixture value for each of CRL_TOKENS on the run
# environment.
crl_set_tokens() {
  local n
  for n in $CRL_TOKENS; do rc_env_set "$n=fixture-$n"; done
}

# crl_widening: prints every child argument that widens the sandbox or the
# network beyond workspace-write plus one grant: a bypass flag, a working-root
# change, danger-full-access, a writable_roots override, the network-enabling
# sandbox_permissions, a managed worktree, --search, and any network_access,
# web_search, mcp_servers, features or connectors setting other than the
# launcher's own (CRL_OWN), each allowed once directly after `-c`.
crl_widening() {
  [ -e "$RC/child.args" ] || return 0
  python3 -I - "$RC/child.args" "${CRL_OWN[@]}" <<'PY'
import re, sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
if "--" in args:
    args = args[:args.index("--")]  # after a lone --: prompt text, not options
for own in sys.argv[2:]:
    for i in range(len(args) - 1):
        if args[i] == "-c" and args[i + 1] == own:
            del args[i:i + 2]
            break
bad = re.compile(r"^(--dangerously-bypass-approvals-and-sandbox|--full-auto|--worktree|-C|--cd(=.*)?|--search(=.*)?)$"
                 r"|danger-full-access|network_access|writable_roots|sandbox_permissions|network-access"
                 r"|web_search|mcp_servers|features|connectors")
for a in args:
    if bad.search(a):
        print(a)
PY
}

# crl_role_tmp: the role temporary directory A87 (D860-2) names for the
# current clone: the canonical .git directory plus /codex-role-tmp.
crl_role_tmp() {
  printf '%s/codex-role-tmp' "$CRL_GIT"
}

# crl_inserted_problem <n caller args>: empty when the child's arguments are
# `exec`, at most one F75 routing `-c model_provider...` pair, then exactly
# A87's inserted set (D860-2) with CRL_OWN's `-c` pairs once each anywhere
# within it (A107 addendum 6 §3; A189 D1), then the last <n> (caller)
# arguments; else one line naming what the child got instead. So each inserted
# part is present once, before the caller's arguments, in every routing form.
crl_inserted_problem() {
  [ -e "$RC/child.args" ] || { echo "no child arguments"; return 0; }
  python3 -I - "$RC/child.args" "$1" "$CRL_GIT" "${CRL_OWN[@]}" <<'PY'
import sys
args = [a.decode("utf-8", "replace") for a in open(sys.argv[1], "rb").read().split(b"\0")[:-1]]
n = int(sys.argv[2])
ins = ["-s", "workspace-write", "-c", 'approval_policy="never"', "--ignore-rules",
       "-c", "sandbox_workspace_write.exclude_slash_tmp=true",
       "-c", "sandbox_workspace_write.exclude_tmpdir_env_var=true",
       "--add-dir", sys.argv[3]]
head = args[:len(args) - n] if n else args
missing = []
for own in sys.argv[4:]:
    for i in range(1, len(head) - 1):
        if head[i] == "-c" and head[i + 1] == own:
            del head[i:i + 2]
            break
    else:
        missing.append(own)
if missing:
    print("the launch's own arguments lack -c %s: got %r" % (", -c ".join(missing), head))
    sys.exit(0)
ok = head == ["exec"] + ins or (
    len(head) == 3 + len(ins) and head[0] == "exec" and head[1] == "-c"
    and head[2].startswith("model_provider") and head[3:] == ins)
if not ok:
    print("the launch's own arguments are not exec [routing -c pair] + the A87 inserted set once: got %r, expected %r" % (head, ["exec"] + ins))
PY
}

# crl_role_tmp_problem: empty when the child's TMPDIR is literally the role
# temporary directory and that is a real (not symlinked) directory with mode
# 700; else one line saying what is wrong.
crl_role_tmp_problem() {
  [ -e "$RC/child.env" ] || { echo "no child environment"; return 0; }
  python3 -I - "$RC/child.env" "$(crl_role_tmp)" <<'PY'
import os, stat, sys
env = {}
for item in open(sys.argv[1], "rb").read().split(b"\0"):
    if item:
        k, _, v = item.partition(b"=")
        env[k.decode("utf-8", "replace")] = v.decode("utf-8", "replace")
want = sys.argv[2]
got = env.get("TMPDIR")
if got != want:
    print("the child's TMPDIR is %r, expected the role temporary directory %r" % (got, want)); sys.exit(0)
if os.path.islink(want) or not os.path.isdir(want):
    print("the role temporary directory %s is not a real directory" % want); sys.exit(0)
if os.path.realpath(want) != want:
    print("the role temporary directory %s is not canonical" % want); sys.exit(0)
mode = stat.S_IMODE(os.stat(want).st_mode)
if mode != 0o700:
    print("the role temporary directory %s has mode %o, expected 700" % (want, mode))
PY
}

# crl_expected_env_diff [<routing diff lines>]: the crl_env_diff a launched
# child must show against a direct run: the routing form's own difference
# (the loopback lines when routed, nothing otherwise), TMPDIR set to the role
# temporary directory (A87, D860-2), and each of CRL_TOKENS that the run
# environment holds removed (A107 addendum 6 §3), sorted by line.
crl_expected_env_diff() {
  local n e
  {
    [ -n "${1:-}" ] && printf '%s\n' "$1"
    printf '+TMPDIR=%s\n' "$(crl_role_tmp)"
    for n in $CRL_TOKENS; do
      for e in "${RC_ENV[@]}"; do
        case "$e" in "$n="*) printf '%s\n' "-$n" ;; esac
      done
    done
  } | LC_ALL=C sort
}

# crl_env_diff: rc_env_diff, sorted by line as crl_expected_env_diff is.
crl_env_diff() {
  rc_env_diff | LC_ALL=C sort
}

# crl_launch_ok <label> [caller args after `exec`...]: runs the launcher with
# `-- $RC/bin/codex exec <caller args>` and asserts the A87 launch shape:
# exit 0, the child started, `exec` first, exactly one grant, literally the
# clone's canonical .git directory, sandbox mode exactly `workspace-write`
# once, no widening argument, the caller's arguments kept, in order, at the
# end, the full D860-2 inserted set once directly before them
# (crl_inserted_problem) and TMPDIR redirected (crl_role_tmp_problem).
crl_launch_ok() {
  local label="$1" grants modes wid tail n want p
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
  p="$(crl_inserted_problem "$n")"
  [ -z "$p" ] || fail "$label — $p"
  p="$(crl_role_tmp_problem)"
  [ -z "$p" ] || fail "$label — $p"
  return 0
}

# --- #1238 (A189 D2): the launcher's refusals of a Codex home or clone -------
CRL_FORMS="routed off not-yes-no not-yes-absent"

# crl_files <form>: a fresh set of Codex files (only the user config.toml, with no
# MCP server) and that form's adoption answer and run environment.
crl_files() {
  rm -rf "$RC/home/.codex" "$CRL_CLONE/.codex" "$RC/codexhome/.env"
  rc_codex_config no-mcp
  rc_env_reset
  case "$1" in
    routed) rc_answer yes ;;
    off) rc_answer yes; rc_env_set "SDG_MODEL_ROUTE=off" ;;
    not-yes-no) rc_answer no ;;
    not-yes-absent) rc_answer absent ;;
  esac
}

# crl_where <home|default-home|clone>: after crl_files; sets CRL_FILE, the
# config.toml the case adds to, and CRL_NAMED, the end of its path. For
# default-home CODEX_HOME is unset and the user config moves to $HOME/.codex.
crl_where() {
  case "$1" in
    home) CRL_FILE="$RC/codexhome/config.toml"; CRL_NAMED=codexhome/config.toml ;;
    default-home)
      rc_env_del CODEX_HOME
      mkdir -p "$RC/home/.codex"
      mv "$RC/codexhome/config.toml" "$RC/home/.codex/config.toml"
      CRL_FILE="$RC/home/.codex/config.toml"; CRL_NAMED=home/.codex/config.toml ;;
    clone) CRL_FILE="$CRL_CLONE/.codex/config.toml"; CRL_NAMED=proj/.codex/config.toml ;;
  esac
}

# crl_toml <file> <top|end> <text>: adds <text> before or after the file's
# content; an absent file starts with one unrelated table.
crl_toml() {
  mkdir -p "$(dirname "$1")"
  [ -e "$1" ] || printf '[history]\npersistence = "none"\n' >"$1"
  if [ "$2" = top ]; then
    { printf '%s\n' "$3"; cat "$1"; } >"$1.new"
    mv "$1.new" "$1"
  else
    printf '\n%s\n' "$3" >>"$1"
  fi
}

# crl_code_problems <code> [text of the file...]: runs the launcher and sets
# CRL_PROBLEM to what differs from A189 D2's refusal with <code> for the file
# ending CRL_NAMED: exit 2, no child, no probe, no role temporary directory,
# that first stderr line, no `remove the setting` and none of the texts.
crl_code_problems() {
  local code="$1" p="" first s
  shift
  rm -rf "$(crl_role_tmp)"
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_status" = 2 ] || p="$p exit $rc_status, not the launcher's 2;"
  [ "$rc_started" = 0 ] || p="$p the child was started;"
  [ "$rc_probe_calls" = 0 ] || p="$p the probe ran;"
  [ ! -e "$(crl_role_tmp)" ] || p="$p the role temporary directory was made;"
  first="${rc_err%%$'\n'*}"
  case "$first" in
    "codex-role-launch: $code: "*"$CRL_NAMED"*) ;;
    *) p="$p the first stderr line is not 'codex-role-launch: $code: ...$CRL_NAMED ...' but '$first';" ;;
  esac
  case "$rc_err" in *"remove the setting"*) p="$p the message says to remove the setting;" ;; esac
  for s in "$@"; do
    case "$rc_out$rc_err" in *"$s"*) p="$p the output holds '$s';" ;; esac
  done
  CRL_PROBLEM="$p"
}

# crl_starts <label>: a control: the launcher starts the child and exits 0. It
# says nothing about the child's arguments (crl_launch_ok does).
crl_starts() {
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_status" = 0 ] && [ "$rc_started" = 1 ] \
    || fail "$1 — the launch did not start the child: exit $rc_status, stderr: $rc_err"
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
