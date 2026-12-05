#!/usr/bin/env bash
# S751 — The Module changes no session and depends on no unreleased work (#716; AC10)
# Covers: F75
#
# Seam: the set of files this branch changes against its main merge base, read
# with git; the added lines of each changed file; session-context.sh output on
# fixture projects. The forbidden references of AC10 (the opt-in marker file
# and the rules-directory path; A64-A66 are on main since v0.9.0 and are no
# longer unreleased work) are built from fragments here, so this file does not hold them itself. The scan
# is proven on planted repositories: each forbidden reference is flagged, a
# clean change is not. These are preservation assertions: they are green on
# this head and must stay green; S713 is rerun by the Developer (S318 was retired by A66, #750).

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"

# the forbidden references, assembled
f_opt="opt-in"; f_loaded="-loaded"; f_rules=".claude"; f_slash="/rules/"
FORBIDDEN_ERE="${f_opt}${f_loaded}|${f_rules//./\\.}${f_slash}"

# scan_changed <repo> <base>: prints "<file>: <line>" for each added line (and
# each line of an untracked file) that holds a forbidden reference.
scan_changed() {
  local repo="$1" base="$2" f
  git -C "$repo" diff --no-color -U0 "$base" 2>/dev/null | awk '
    /^\+\+\+ b\// { file = substr($0, 7); next }
    /^\+\+\+/ { next }
    /^\+/ { print file "\t" substr($0, 2) }' | grep -E -- "$FORBIDDEN_ERE"
  git -C "$repo" ls-files -o --exclude-standard | while IFS= read -r f; do
    grep -E -- "$FORBIDDEN_ERE" "$repo/$f" 2>/dev/null | sed "s|^|$f\t|"
  done
  return 0
}

changed_files() { # <repo> <base>
  git -C "$1" diff --name-only "$2" 2>/dev/null
  git -C "$1" ls-files -o --exclude-standard
}

# --- controls: the scan flags each reference and passes a clean change --------------------------------------------------
mk_repo() { # <name> <added text>
  local d="$SANDBOX/scan-$1"
  mkdir -p "$d"
  git -C "$d" init -q -b main
  printf 'base\n' >"$d/a.txt"
  git -C "$d" add -A
  git -C "$d" -c user.name=t -c user.email=t@example.invalid commit -q -m base
  printf '%s\n' "$2" >>"$d/a.txt"
  printf '%s' "$d"
}
d="$(mk_repo clean "A67 is fine, A63 too, A660 is not a match, nor are A64, A65 and A66 (on main since v0.9.0)")"
[ -z "$(scan_changed "$d" HEAD)" ] || fail "S751/control-clean-passes — the scan flags a clean change: $(scan_changed "$d" HEAD)"
for ref in "the ${f_opt}${f_loaded} file" "under ${f_rules}${f_slash}x"; do
  d="$(mk_repo "r$RANDOM" "$ref")"
  [ -n "$(scan_changed "$d" HEAD)" ] || fail "S751/control-flags-$ref — the scan misses '$ref' in an added line"
done
d="$(mk_repo untracked "fine")"
printf 'new file mentions the %s%s file\n' "$f_opt" "$f_loaded" >"$d/new.txt"
[ -n "$(scan_changed "$d" HEAD)" ] || fail "S751/control-flags-untracked — the scan misses a forbidden reference in a new untracked file"

# --- the real change set ----------------------------------------------------------------------------------------------------------
base=""
for ref in origin/main main; do
  if git -C "$R" rev-parse --verify -q "$ref" >/dev/null 2>&1; then
    base="$(git -C "$R" merge-base HEAD "$ref" 2>/dev/null)" && [ -n "$base" ] && break
  fi
done
if [ -z "$base" ]; then
  echo "    NOTE: S751 — no main ref to compare against here (shallow clone?); the change-set assertions were skipped" >&2
else
  hits="$(scan_changed "$R" "$base")"
  [ -z "$hits" ] || fail "S751/no-forbidden-reference — a changed file refers to the opt-in marker or the rules directory: $(printf '%s' "$hits" | head -n 3 | tr '\n' ';')"
  changed="$(changed_files "$R" "$base")"
  for path in session-context.sh skills/role-contracts/ORCHESTRATOR.md skills/role-contracts/orchestrator-rules.tsv route-child.sh CHANGES.md; do
    grep -qx -- "$path" <<<"$changed" && fail "S751/untouched-$path — $path is changed (AC10 and the issue's out-of-scope list)"
  done
  grep -q '^hooks/' <<<"$changed" && fail "S751/untouched-hooks — a file under hooks/ is changed (out of scope, #757)"
  grep -q '^settings/' <<<"$changed" && fail "S751/untouched-settings — a file under settings/ is changed"
  for c in s713_route_adoption_row s309_session_context_slots_within_budget; do
    grep -qx -- "test/cases/$c.sh" <<<"$changed" && fail "S751/untouched-$c — the case test/cases/$c.sh is changed (S713 must pass unchanged)"
  done
fi

# --- no session text names the Module -----------------------------------------------------------------------------------------------
for path in session-context.sh skills/role-contracts/ORCHESTRATOR.md skills/role-contracts/orchestrator-rules.tsv hooks/agent-dispatch hooks/agent-dispatch.py; do
  grep -q 'role-process' "$R/$path" && fail "S751/session-text-silent-$path — $path names role-process (no session text tells the Orchestrator yet)"
done

# --- session output is the same for every answer of the opt-in row ----------------------------------------------------------------------
rc_init
for rt in claude codex; do
  first=""
  for answer in yes no pending absent; do
    rc_answer "$answer"
    out="$("$R/session-context.sh" --runtime "$rt" "$RC_TOP" 2>&1; printf x)"
    if [ -z "$first" ]; then first="$out"
    elif [ "$out" != "$first" ]; then fail "S751/session-output-$rt-$answer — session-context.sh output for '$answer' differs from 'yes'"; fi
  done
done

test_done
