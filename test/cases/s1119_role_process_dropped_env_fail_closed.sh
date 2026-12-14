#!/usr/bin/env bash
# S1119 — A dropped settings source that exists but cannot be read as a JSON object with an object `env` fails a Claude launch or resume closed: no child, exit 1, `failed reason=exit` and one stderr.log line naming the file; a missing file names no keys, and a Codex launch is unchanged (#1069; AC3, F91 item 1; A69 addendum 6 "Fail closed")
# Covers: F91
#
# Seam: `role-process.sh launch`, `resume` and `wait` as processes through `rp_run`
# (`env -i`), the guardrails clone's real route-child.sh with the adoption answer
# absent (it execs the child directly and checks no settings file, so any refusal here
# is the supervisor's own), and the PATH stub `claude`, whose call count shows whether
# a child started. Broken plants, one at a time: the user `settings.json` not JSON, a
# JSON array, an object whose `env` is a list, unreadable (mode 000); the project's
# `.claude/settings.local.json` not JSON. Controls: no user settings file at all, and
# valid files, both end `done`; a Codex launch with the broken user file still starts
# its child (Codex is unchanged).
# Red on QA's head (8d9e048 plus this commit): role-process.sh reads none of these
# files, so the child starts and the run ends `done` (the finding `inherited-user-env`,
# Review round 1 of PR #1070; the design's fail-closed rule is A69 addendum 6).

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

sandbox_create
trap 'chmod 644 "$RC/cfg/settings.json" 2>/dev/null; rp_cleanup; sandbox_destroy' EXIT
rp_init

[ -x "$RP_SCRIPT" ] || fail "S1119/exists — role-process.sh is missing or not executable in the clone"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
mkdir -p "$RP_PROJ/.claude"
printf '.claude/settings.local.json\n' >"$RP_PROJ/.gitignore"
git -C "$RP_PROJ" add .gitignore
git -C "$RP_PROJ" commit -q -m "ignore local settings"
USER_FILE="$RC/cfg/settings.json"
LOCAL_FILE="$RP_PROJ/.claude/settings.local.json"

# names_file <stderr-log> <path>: the log names the path as given or as its physical path.
names_file() {
  grep -qF -- "$2" "$1" 2>/dev/null || grep -qF -- "$(rp_real "$(dirname "$2")")/$(basename "$2")" "$1" 2>/dev/null
}

# closed <tag> <file> <verb...>: runs launch (verb "launch") or resume of $BASE_RUN (verb
# "resume") and expects the fail-closed outcome for the broken <file>.
closed() {
  local tag="$1" file="$2" verb="$3" n run
  n="$(rp_claude_calls)"
  if [ "$verb" = launch ]; then
    rp_launch QA claude "issue:$RP_WORK_ITEM"
    run="$RP_RUN"
  else
    rp_run resume "$BASE_RUN" "$RP/prompts/cont.md"
    run="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
  fi
  [ "$rp_st" = 0 ] && [ -d "$run" ] || { fail "S1119/$tag-run-made — $verb exited $rp_st and made no run directory (the refusal is the supervisor's, reported by wait): $rp_all"; return 0; }
  rp_until 20 test -e "$run/exit" || { fail "S1119/$tag-run-ends — no exit sentinel"; return 0; }
  [ "$(rp_claude_calls)" = "$n" ] || fail "S1119/$tag-no-child — a Claude child started although $(basename "$file") is broken (the stub was called $(( $(rp_claude_calls) - n )) time(s))"
  [ "$(cat "$run/exit" 2>/dev/null)" = 1 ] || fail "S1119/$tag-exit-1 — the exit sentinel holds '$(cat "$run/exit" 2>/dev/null)', expected 1"
  rp_wait "$run"
  case "$rp_l1" in failed*reason=exit*) ;; *) fail "S1119/$tag-failed-reason-exit — wait line 1 is '$rp_l1', expected failed reason=exit" ;; esac
  names_file "$run/stderr.log" "$file" || fail "S1119/$tag-stderr-names-file — stderr.log does not name $file: $(head -c 300 "$run/stderr.log" 2>/dev/null | tr '\n' ' ')"
}

# ok <tag>: a launch with these files starts its child and ends done (control).
ok() {
  local n
  n="$(rp_claude_calls)"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit" || { fail "S1119/control-$1-run-ends — no exit sentinel"; return 0; }
  [ "$(rp_claude_calls)" = "$((n + 1))" ] || fail "S1119/control-$1-child — the child did not start once"
  rp_wait "$RP_RUN"
  [ "$rp_l1" = "done" ] || fail "S1119/control-$1-done — the run is '$rp_l1': $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"
}

# --- controls: a missing file names no keys; valid files run -------------------------------------
rm -f "$USER_FILE" "$LOCAL_FILE"
ok missing-files
printf '{"env": {"K_USER": "x"}}\n' >"$USER_FILE"
printf '{"env": {"K_LOCAL": "y"}, "permissions": {}}\n' >"$LOCAL_FILE"
ok valid-files
printf '{"permissions": {}}\n' >"$USER_FILE"
ok user-file-without-env
BASE_RUN="$RP_RUN"

# --- launch: each broken dropped source fails closed --------------------------------------------
printf '{"env": {"K_USER": "x"' >"$USER_FILE"
closed user-not-json "$USER_FILE" launch
printf '["env"]\n' >"$USER_FILE"
closed user-not-object "$USER_FILE" launch
printf '{"env": ["K_USER"]}\n' >"$USER_FILE"
closed user-env-not-object "$USER_FILE" launch
printf '{"env": {"K_USER": "x"}}\n' >"$USER_FILE"
chmod 000 "$USER_FILE"
if [ -r "$USER_FILE" ]; then
  echo "    note: S1119/user-unreadable skipped — the file stays readable at mode 000 (running as root)"
else
  closed user-unreadable "$USER_FILE" launch
fi
chmod 644 "$USER_FILE"
printf '{"permissions": {}}\n' >"$USER_FILE"
printf 'not json\n' >"$LOCAL_FILE"
closed local-not-json "$LOCAL_FILE" launch
printf '{"env": {"K_LOCAL": "y"}}\n' >"$LOCAL_FILE"

# --- resume: the same rule on the resume path -------------------------------------------------------
printf '{"env": "K_USER"}\n' >"$USER_FILE"
closed resume-user-env-not-object "$USER_FILE" resume
printf '{"permissions": {}}\n' >"$USER_FILE"

# --- Codex: unchanged, a broken user file does not stop its child -----------------------------------
printf '{"env": {"K_USER": "x"' >"$USER_FILE"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CODEX_MODEL")"
n="$(rp_codex_calls)"
rp_launch QA codex "issue:$RP_WORK_ITEM"
rp_until 30 test -e "$RP_RUN/exit" || fail "S1119/codex-run-ends — no exit sentinel"
[ "$(rp_codex_calls)" = "$((n + 1))" ] || fail "S1119/codex-unchanged — the Codex child did not start with a broken user settings file (Codex children are unchanged): $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"

test_done
