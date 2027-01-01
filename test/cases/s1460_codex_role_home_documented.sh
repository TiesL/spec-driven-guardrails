#!/usr/bin/env bash
# S1460 — The documented role home: the block in docs/codex-role-launch.md makes a home the launcher accepts and changes no other home (#1238; AC3)
# Covers: F81
#
# Seam: the `sh` block of the section "The role home", taken from the document
# and run by bash with a scratch HOME and a PATH whose `codex` only records a
# call; then the launcher over the home it made, with the stub `codex`. No
# login, no real Codex and no file outside the case's sandbox (A189 D3).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/codex-role-launch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/codex-role-launch-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
crl_init

DOC="$TEST_REPO_ROOT/docs/codex-role-launch.md"
fake="$RC/s1460-bin"
mkdir -p "$fake"
printf '#!/bin/sh\necho called >>"%s"\n' "$RC/s1460-codex-called" >"$fake/codex"
chmod +x "$fake/codex"

# s1460_section <doc> <block out>: prints the section's text and writes its
# block; problems go to stderr.
s1460_section() {
  python3 -I - "$1" "$2" <<'PY'
import re, sys
try:
    lines = open(sys.argv[1], encoding="utf-8").read().split("\n")
except OSError:
    sys.exit("the document cannot be read")
section, level = [], 0
fenced = False
for line in lines:
    head = None if fenced else re.match(r"(#{1,6}) +(.*?)\s*$", line)
    if line.lstrip().startswith("```"):
        fenced = not fenced
    if level:
        if head and len(head.group(1)) <= level:
            break
        section.append(line)
    elif head and head.group(2) == "The role home":
        level = len(head.group(1))
if not level:
    sys.exit("no section 'The role home'")
blocks, body = [], None
for line in section:
    if body is None and re.match(r"```(sh|bash|shell)\s*$", line):
        body = []
    elif body is not None and re.match(r"```\s*$", line):
        blocks.append("\n".join(body) + "\n")
        body = None
    elif body is not None:
        body.append(line)
made = [b for b in blocks if ".codex-sdg-roles/config.toml" in b]
if len(made) != 1:
    sys.exit("the section holds %d blocks at the left margin that write .codex-sdg-roles/config.toml, not one" % len(made))
open(sys.argv[2], "w", encoding="utf-8").write(made[0])
print("\n".join(section))
PY
}

# s1460_run <block> <HOME>: the block, with nothing of the caller's environment.
s1460_run() {
  (cd "$2" && env -i HOME="$2" PATH="$fake:/usr/bin:/bin" /bin/bash "$1") >"$RC/s1460.out" 2>&1
}

# s1460_problems <doc> <tag>: one line per thing that fails; empty when all holds.
s1460_problems() {
  local doc="$1" d="$RC/s1460-$2" block h h2 role text before
  mkdir -p "$d/fresh" "$d/used/.codex"
  block="$d/block.sh"
  text="$(s1460_section "$doc" "$block" 2>&1)" || { printf '%s\n' "$text"; return 0; }
  for need in 'CODEX_HOME="$HOME/.codex-sdg-roles" codex login' 'merge-risk-run' 'approve' 'fetch'; do
    grep -qF -e "$need" <<<"$text" || printf 'the section does not name %s\n' "$need"
  done
  # shellcheck disable=SC2016 # the literal text of the document
  [ "$(grep -cF -e 'CODEX_HOME="$HOME/.codex-sdg-roles"' <<<"$text")" -ge 2 ] \
    || printf 'the section does not give the CODEX_HOME of a launch beside that of the login\n'
  grep -qE 'codex-role-launch\.sh|role-process\.sh' <<<"$text" || printf 'the section names no launch command\n'
  h="$d/fresh"
  rm -f "$RC/s1460-codex-called"
  s1460_run "$block" "$h" || printf 'the block fails in an empty HOME: %s\n' "$(cat "$RC/s1460.out")"
  [ ! -e "$RC/s1460-codex-called" ] || printf 'the block runs codex\n'
  [ ! -e "$h/.codex" ] || printf 'the block makes $HOME/.codex\n'
  role="$h/.codex-sdg-roles"
  [ -f "$role/config.toml" ] || { printf 'the block makes no .codex-sdg-roles/config.toml\n'; return 0; }
  python3 -I - "$TEST_REPO_ROOT/lib/codex-home.py" "$role/config.toml" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("codex_home", sys.argv[1])
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)
data = reader.parse(open(sys.argv[2], encoding="utf-8").read())
features = data.get("features") if isinstance(data.get("features"), dict) else {}
for name, got, want in (("cli_auth_credentials_store", data.get("cli_auth_credentials_store"), "file"),
                        ("web_search", data.get("web_search"), "disabled"),
                        ("features.apps", features.get("apps"), "false"),
                        ("features.plugins", features.get("plugins"), "false")):
    if got != want:
        print("the home's config.toml has %s = %r, not %r" % (name, got, want))
if data.get("mcp_servers"):
    print("the home's config.toml has an MCP server")
PY
  # The launcher accepts the home.
  rc_env_reset
  rc_answer no
  rc_env_set "HOME=$h"
  rc_env_set "CODEX_HOME=$role"
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_status" = 0 ] && [ "$rc_started" = 1 ] \
    || printf 'the launcher does not accept the home: exit %s, %s\n' "$rc_status" "$rc_err"
  # A second run changes nothing, also after the maintainer's own edit.
  printf '# s1460 marker\n' >>"$role/config.toml"
  before="$(rc_tree_hash "$role")"
  s1460_run "$block" "$h" || true
  [ "$(rc_tree_hash "$role")" = "$before" ] || printf 'a second run changes the role home\n'
  # An existing .codex is byte-identical.
  h2="$d/used"
  printf 'model = "s1460"\n' >"$h2/.codex/config.toml"
  printf '{"s1460":"synthetic"}\n' >"$h2/.codex/auth.json"
  before="$(rc_tree_hash "$h2/.codex")"
  s1460_run "$block" "$h2" || printf 'the block fails beside an existing .codex\n'
  [ "$(rc_tree_hash "$h2/.codex")" = "$before" ] || printf 'the block changes an existing $HOME/.codex\n'
}

# Controls, on a document written here from A189 D3: it passes, and two mutants
# of it are caught.
good="$RC/s1460-good.md"
cat >"$good" <<'DOC'
# Fixture

## The role home

Run this once:

```sh
mkdir -m 700 "$HOME/.codex-sdg-roles" &&
cat >"$HOME/.codex-sdg-roles/config.toml" <<'TOML'
cli_auth_credentials_store = "file"
web_search = "disabled"

[features]
apps = false
plugins = false
TOML
```

Log in with `CODEX_HOME="$HOME/.codex-sdg-roles" codex login`. Put
`CODEX_HOME="$HOME/.codex-sdg-roles"` in front of `codex-role-launch.sh`, and of
`merge-risk-run` `fetch` and `approve`.

## Next
DOC
p="$(s1460_problems "$good" control)"
[ -z "$p" ] || fail "S1460/control — the fixture document is rejected: $p"
sed 's/^mkdir -m 700 "\$HOME\/\.codex-sdg-roles" &&$/mkdir -p "$HOME\/.codex" "$HOME\/.codex-sdg-roles" \&\&/' "$good" >"$RC/s1460-m1.md"
p="$(s1460_problems "$RC/s1460-m1.md" mutant1)"
case "$p" in *'the block makes $HOME/.codex'*) ;; *) fail "S1460/mutant/makes-codex — not caught: $p" ;; esac
sed 's/^mkdir -m 700 /mkdir -p -m 700 /' "$good" >"$RC/s1460-m2.md"
p="$(s1460_problems "$RC/s1460-m2.md" mutant2)"
case "$p" in *'a second run changes the role home'*) ;; *) fail "S1460/mutant/overwrites — not caught: $p" ;; esac

p="$(s1460_problems "$DOC" doc)"
[ -z "$p" ] || fail "S1460/$DOC — $p"

test_done
