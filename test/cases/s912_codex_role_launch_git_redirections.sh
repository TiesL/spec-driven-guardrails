#!/usr/bin/env bash
# S912 — Git redirections and a hooks path outside the clone never reach a launched role; an in-clone hooks path launches unchanged (#860; AC1, AC2)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# as a process. Environment redirections may be refused or removed (A87:
# "launch with those redirections absent"); either way no child starts with
# one present and the only grant stays the clone's .git. Repository and
# global configuration that puts the hooks path outside the clone is refused.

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

[ -x "$CRL_LAUNCH" ] || fail "S912 — codex-role-launch.sh is missing or not executable at the repository root"

mkdir -p "$RC/elsewhere/hooks"
printf '#!/bin/sh\nexit 0\n' >"$RC/elsewhere/hooks/pre-commit"
chmod +x "$RC/elsewhere/hooks/pre-commit"

# Control: default hooks.
crl_launch_ok "S912/control" --ephemeral p

# Environment redirections, each pointing at the unrelated clone.
child_has_var() {
  [ -e "$RC/child.env" ] || return 1
  python3 -I - "$RC/child.env" "$1" <<'PY'
import sys
names = [i.split(b"=", 1)[0].decode() for i in open(sys.argv[1], "rb").read().split(b"\0") if i]
sys.exit(0 if sys.argv[2] in names else 1)
PY
}
for pair in \
  "GIT_DIR=$CRL_OTHER/.git" \
  "GIT_COMMON_DIR=$CRL_OTHER/.git" \
  "GIT_WORK_TREE=$CRL_OTHER" \
  "GIT_INDEX_FILE=$CRL_OTHER/.git/index" \
  "GIT_OBJECT_DIRECTORY=$CRL_OTHER/.git/objects"; do
  name="${pair%%=*}"
  rc_env_reset
  rc_env_set "$pair"
  rc_run -- "$RC/bin/codex" exec p
  if [ "$rc_started" = 1 ]; then
    child_has_var "$name" && fail "S912/env/$name — the child started with $name present"
    [ "$(crl_grants)" = "$CRL_GIT" ] || fail "S912/env/$name — the grants are not exactly the clone's .git: [$(crl_grants)]"
  else
    [ "$rc_status" != 0 ] || fail "S912/env/$name — no child and exit 0"
    [ -n "$rc_err" ] || fail "S912/env/$name — refused without a message"
  fi
done

# A hooks path set through the environment's config parameters.
rc_env_reset
rc_env_set "GIT_CONFIG_COUNT=1"
rc_env_set "GIT_CONFIG_KEY_0=core.hooksPath"
rc_env_set "GIT_CONFIG_VALUE_0=$RC/elsewhere/hooks"
rc_run -- "$RC/bin/codex" exec p
if [ "$rc_started" = 1 ]; then
  child_has_var GIT_CONFIG_COUNT && fail "S912/env/GIT_CONFIG_COUNT — the child started with an external hooks path in its config parameters"
  [ "$(crl_grants)" = "$CRL_GIT" ] || fail "S912/env/GIT_CONFIG_COUNT — the grants are not exactly the clone's .git: [$(crl_grants)]"
else
  [ "$rc_status" != 0 ] || fail "S912/env/GIT_CONFIG_COUNT — no child and exit 0"
fi
rc_env_reset

# Repository-local hooks path outside the clone: absolute, relative escaping
# the clone, and an in-clone symlink to an outside directory.
ln -s "$RC/elsewhere/hooks" "$CRL_CLONE/hooks-link"
for value in "$RC/elsewhere/hooks" "../elsewhere/hooks" "hooks-link"; do
  git -C "$CRL_CLONE" config core.hooksPath "$value"
  crl_refused "S912/repo-hooksPath/$value" -- "$RC/bin/codex" exec p
done
git -C "$CRL_CLONE" config --unset core.hooksPath

# Global (fixture HOME) hooks path outside the clone.
printf '[core]\n\thooksPath = %s\n' "$RC/elsewhere/hooks" >"$RC/home/.gitconfig"
crl_refused "S912/global-hooksPath" -- "$RC/bin/codex" exec p
rm -f "$RC/home/.gitconfig"

# Controls: a hooks path inside the clone launches with the same single grant.
mkdir -p "$CRL_CLONE/hooks"
printf '#!/bin/sh\nexit 0\n' >"$CRL_CLONE/hooks/pre-commit"
chmod +x "$CRL_CLONE/hooks/pre-commit"
for value in hooks "$CRL_CLONE/.git/hooks"; do
  git -C "$CRL_CLONE" config core.hooksPath "$value"
  crl_launch_ok "S912/in-clone-hooksPath/$value" --ephemeral p
done
git -C "$CRL_CLONE" config --unset core.hooksPath

test_done
