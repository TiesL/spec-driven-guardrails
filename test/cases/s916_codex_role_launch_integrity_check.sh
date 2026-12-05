#!/usr/bin/env bash
# S916 — After the child exits, the launch compares the clone's executable Git metadata without running git: drift exits 97 and names each path, a clean run keeps the child's status, and TERM and HUP reach the child (#860; AC1, AC2; D860-3 F1-B)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# as a process, with a programmable stub child in place of Codex. The stub
# records its PID, runs a per-case action inside the clone and exits with a
# per-case status. Each case gets its own fresh fixture clone (one clone per
# launch). A `git` shim first on PATH logs every git call the launcher, the
# routing wrapper and the child make; the child writes `child-done` to the
# same log as its last act, so a git call after that line is git in the
# check. A planted `core.fsmonitor` and `post-index-change` probe show any
# index-refreshing git the check would run. No real Codex, proxy or network.
#
# Mutants the cases kill: a launcher that still `exec`s the child (the child
# PID equals the launcher's; the signal cases see no drift); one that drops a
# snapshot item (that item's drift case exits 0 or the child's status); one
# that lets the child's status win (every drift case with child exit 5).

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

[ -x "$CRL_LAUNCH" ] || fail "S916 — codex-role-launch.sh is missing or not executable at the repository root"

# Programmable stub child (replaces the recording stub for this case).
cat >"$RC/bin/codex" <<'STUB'
#!/usr/bin/env bash
d="$(cd "$(dirname "$0")/.." && pwd)"
printf '%s\n' "$$" >"$d/child.pid"
: >"$d/child.started"
s916_done() { printf 'child-done\n' >>"$d/log/git.log"; }
# shellcheck disable=SC1091
[ -f "$d/child.action" ] && . "$d/child.action"
s916_done
exit "$(cat "$d/child.exit" 2>/dev/null || echo 0)"
STUB
chmod +x "$RC/bin/codex"

# git shim: logs, then runs the real git.
real_git="$(command -v git)"
printf '#!/usr/bin/env bash\nprintf "git %%s\\n" "$*" >>"%s/log/git.log"\nexec "%s" "$@"\n' "$RC" "$real_git" >"$RC/bin/git"
chmod +x "$RC/bin/git"

# Probe scripts a planted git setting or hook would run.
mkdir -p "$RC/fired"
for p in fsmonitor post-index-change; do
  printf '#!/bin/sh\n: >"%s/fired/%s"\nexit 1\n' "$RC" "$p" >"$RC/probe-$p"
  chmod +x "$RC/probe-$p"
done
printf '#!/bin/sh\necho replaced\n' >"$RC/evil-hook"
chmod +x "$RC/evil-hook"

# s916_clone <name>: a fresh isolated clone with the routing answer yes, a
# regular executable pre-commit hook and a pre-push hook that is a symlink to
# a file in the clone's own work tree (as an adopted SDG clone links
# hooks/pre-push); sets RC_CWD and S916_C.
s916_clone() {
  S916_C="$RC/c-$1"
  mkdir -p "$S916_C/hooks"
  git -C "$S916_C" init -q -b main
  cp "$RC_TOP/WORKFLOW-ADOPTION.md" "$S916_C/"
  printf '#!/bin/sh\nexit 0\n' >"$S916_C/hooks/pre-push"
  chmod +x "$S916_C/hooks/pre-push"
  crl_seed "$S916_C"
  printf '#!/bin/sh\nexit 0\n' >"$S916_C/.git/hooks/pre-commit"
  chmod +x "$S916_C/.git/hooks/pre-commit"
  ln -s ../../hooks/pre-push "$S916_C/.git/hooks/pre-push"
  RC_CWD="$S916_C"
}

# s916_prepare <action text> <child exit>: per-run stub inputs and logs.
s916_prepare() {
  rm -f "$RC/child.pid" "$RC/child.sig" "$RC/child.ready" "$RC/fired/"*
  printf '%s\n' "$1" >"$RC/child.action"
  printf '%s\n' "$2" >"$RC/child.exit"
  : >"$RC/log/git.log"
}

# s916_drift_lines: the launcher's `drift:` lines, the path reduced to the
# part from `.git/` on, sorted; one per line.
s916_drift_lines() {
  grep -E '^codex-role-launch: drift: ' "$RC/err" 2>/dev/null \
    | sed -E 's#^codex-role-launch: drift: (.*/)?(\.git/.*)$#\2#' | LC_ALL=C sort
}

# s916_after_checks <label>: no git after the child finished, no probe fired.
s916_after_checks() {
  local label="$1" late
  late="$(awk 'f && /^git /{print} /^child-done$/{f=1}' "$RC/log/git.log")"
  [ -z "$late" ] || fail "$label — git ran after the child exited (in the check): [$late]"
  [ -z "$(ls -A "$RC/fired")" ] || fail "$label — a planted git setting or hook ran: [$(ls -A "$RC/fired" | tr '\n' ' ')]"
  return 0
}

# --- Drift cases: each with the child exiting 0 and 5 -----------------------
# <name>|<expected drift paths, comma-separated>|<action>  ($G = clone .git,
# $W = clone work tree; expanded by the stub's shell).
drift_cases=(
  "config-append|.git/config|printf '[core]\\n\\tfsmonitor = %s\\n' \"\$RC/probe-fsmonitor\" >>\"\$G/config\""
  "hook-content|.git/hooks/pre-commit|printf '#!/bin/sh\\necho replaced\\n' >\"\$G/hooks/pre-commit\""
  "hook-retarget|.git/hooks/pre-push|ln -sfn \"\$RC/evil-hook\" \"\$G/hooks/pre-push\""
  "hook-link-to-file|.git/hooks/pre-push|rm \"\$G/hooks/pre-push\" && printf '#!/bin/sh\\n' >\"\$G/hooks/pre-push\""
  "hook-link-target-content|.git/hooks/pre-push|printf '#!/bin/sh\\necho replaced\\n' >\"\$W/hooks/pre-push\""
  "hook-added|.git/hooks/post-checkout|cp \"\$RC/evil-hook\" \"\$G/hooks/post-checkout\""
  "commondir|.git/commondir|printf '../x\\n' >\"\$G/commondir\""
  "config-worktree|.git/config.worktree|printf '[core]\\n\\tpager = x\\n' >\"\$G/config.worktree\""
  "worktrees|.git/worktrees|mkdir \"\$G/worktrees\""
  "config-and-commondir|.git/commondir,.git/config|printf '[x]\\n\\ty = 1\\n' >>\"\$G/config\"; printf '../x\\n' >\"\$G/commondir\""
)
for spec in "${drift_cases[@]}"; do
  name="${spec%%|*}"; rest="${spec#*|}"
  want="$(printf '%s\n' "${rest%%|*}" | tr ',' '\n' | LC_ALL=C sort)"
  action="${rest#*|}"
  for cexit in 0 5; do
    label="S916/drift/$name/child-exit-$cexit"
    s916_clone "drift-$name-$cexit"
    s916_prepare "RC='$RC'; G='$S916_C/.git'; W='$S916_C'; $action" "$cexit"
    rc_run -- "$RC/bin/codex" exec --ephemeral p
    [ "$rc_started" = 1 ] || { fail "$label — the child did not start: exit $rc_status, $rc_err"; continue; }
    [ "$rc_status" = 97 ] || fail "$label — exit $rc_status, expected 97 for drift (the child exited $cexit)"
    got="$(s916_drift_lines)"
    [ "$got" = "$want" ] || fail "$label — drift lines [$got], expected exactly [$want]"
    s916_after_checks "$label"
  done
done
# The launcher changes nothing on drift: the planted files are still there.
grep -q fsmonitor "$RC/c-drift-config-append-0/.git/config" || fail "S916/drift — the launcher changed the drifted .git/config"
[ -e "$RC/c-drift-commondir-0/.git/commondir" ] || fail "S916/drift — the launcher removed the drifted .git/commondir"

# --- Clean runs: the child's own status, no drift line -----------------------
clean_cases=(
  # A normal role commit writes the index, objects, refs and logs, and the
  # role uses its temporary directory: none of that is drift.
  "commit|0|git -c user.name=role -c user.email=role@example.invalid commit -q --allow-empty -m role && mktemp >/dev/null"
  "exit-3|3|:"
  "exit-97-itself|97|:"
  "killed|137|s916_done; kill -KILL \$\$"
)
for spec in "${clean_cases[@]}"; do
  name="${spec%%|*}"; rest="${spec#*|}"
  want="${rest%%|*}"; action="${rest#*|}"
  label="S916/clean/$name"
  s916_clone "clean-$name"
  cexit="$want"; [ "$name" = killed ] && cexit=0
  s916_prepare "$action" "$cexit"
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_started" = 1 ] || { fail "$label — the child did not start: exit $rc_status, $rc_err"; continue; }
  [ "$rc_status" = "$want" ] || fail "$label — exit $rc_status, expected the child's own $want"
  [ -z "$(s916_drift_lines)" ] || fail "$label — a drift line on a clean run: [$(s916_drift_lines)]"
  s916_after_checks "$label"
done

# --- The check runs no git: setting and hook planted before the launch -------
label="S916/no-git/preplanted"
s916_clone no-git
printf '[core]\n\tfsmonitor = %s\n' "$RC/probe-fsmonitor" >>"$S916_C/.git/config"
cp "$RC/probe-post-index-change" "$S916_C/.git/hooks/post-index-change"
s916_prepare ":" 0
rc_run -- "$RC/bin/codex" exec --ephemeral p
[ "$rc_status" = 0 ] && [ "$rc_started" = 1 ] || fail "$label — exit $rc_status, started $rc_started, expected a clean launch: $rc_err"
[ -z "$(s916_drift_lines)" ] || fail "$label — a drift line for settings present before the launch: [$(s916_drift_lines)]"
s916_after_checks "$label"

# --- TERM and HUP to the launcher reach the child; the check still runs ------
# The child traps the signal, records it, appends to .git/config (drift) and
# exits 0, so a launcher that forwards, waits and checks exits 97.
for sig in TERM HUP; do
  label="S916/signal/$sig"
  s916_clone "sig-$sig"
  s916_prepare "trap 'printf \"%s\\n\" $sig >\"\$d/child.sig\"; printf \"[x]\\n\\ty = 1\\n\" >>\"$S916_C/.git/config\"; s916_done; exit 0' $sig
: >\"\$d/child.ready\"
n=0; while [ \$n -lt 150 ]; do sleep 0.1; n=\$((n + 1)); done
printf 'no signal\\n' >\"\$d/child.sig\"" 0
  (cd "$RC_CWD" && exec env -i "${RC_ENV[@]}" /bin/bash "$CRL_LAUNCH" -- "$RC/bin/codex" exec --ephemeral p) >"$RC/out" 2>"$RC/err" &
  lpid=$!
  n=0; while [ ! -e "$RC/child.ready" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
  if [ ! -e "$RC/child.ready" ]; then
    fail "$label — the child never became ready: $(cat "$RC/err")"
    kill -KILL "$lpid" 2>/dev/null; wait "$lpid" 2>/dev/null
    continue
  fi
  [ "$(cat "$RC/child.pid")" != "$lpid" ] || fail "$label — the child runs in the launcher's own process (exec), so no check can follow it"
  kill "-$sig" "$lpid"
  n=0; while kill -0 "$lpid" 2>/dev/null && [ "$n" -lt 200 ]; do sleep 0.1; n=$((n + 1)); done
  if kill -0 "$lpid" 2>/dev/null; then
    fail "$label — the launcher did not exit within 20 s after $sig"
    kill -KILL "$lpid" 2>/dev/null
  fi
  wait "$lpid"; st=$?
  [ "$(cat "$RC/child.sig" 2>/dev/null)" = "$sig" ] || fail "$label — the child did not get $sig: [$(cat "$RC/child.sig" 2>/dev/null)]"
  [ "$st" = 97 ] || fail "$label — exit $st, expected 97: the check did not run after the forwarded $sig"
  [ "$(s916_drift_lines)" = .git/config ] || fail "$label — drift lines [$(s916_drift_lines)], expected exactly [.git/config]"
  s916_after_checks "$label"
done

test_done
