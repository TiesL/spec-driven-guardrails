#!/usr/bin/env bash
# skills/pre-merge-review/scenario-gate.sh — Link 2 (scenario -> issue) as
# a gate in pre-merge-review (W20, F13 decision d).
#
# Usage:
#   scenario-gate.sh <project_dir> [<pr-number>]
#
# #767 (A71): in a project whose WORKFLOW-ADOPTION.md answers
# traceability-link-2 yes, the gate runs link2_gate below instead (yes
# mode); everywhere else the code after it runs unchanged and a second
# argument is ignored. Yes mode, with a PR number: one issue read (the
# same call and limit, plus `number`), one REST read of the PR, and the raw
# TEST-SCENARIOS.md at the PR head and at the base ref's tip; the local
# file is not read. lib/link2.py classifies:
#   "link2-new: <id> is added by PR #<n> and covered by no issue (link 2)"
#     (blocks: the Reviewer's verdict and the merge guard)
#   "link2-pre-existing: <id> is covered by no issue (link 2)"
#     (informational; none is printed after a full 500-issue read)
# Fail-open: no gh, or a failed read, prints "link2-unchecked: <reason>"
# plus a warning, never link2-new. Without a PR number: a
# link2-unchecked line, then the unsplit lines from the local file.
# Warnings (non-token Covers pieces, a full read) go to stderr. Exit 0.
#
# For every scenario ID from <project_dir>/TEST-SCENARIOS.md: is it named
# in the **Covers:** field of at least one issue (open or closed)? Only
# that field counts — same grammar and same "only the field counts" rule
# as templates/check-traceability.sh (link 1), applied here to issues
# instead of to PRD.md/TEST-SCENARIOS.md against each other. An ID that
# happens to appear in a sentence is not a reference.
#
# W42/#114: issue bodies match both **Covers:** and the pre-migration
# **Dekt:** field, permanently — unlike PRD.md/TEST-SCENARIOS.md (which get
# a real cutover), a historical, possibly already-closed issue is not
# something this migration rewrites. Confirmed with TiesL.
#
# Fail-open without gh or network: warn, don't block — same ground rule as
# the deploy-guards and the merge guard (W10b).
#
# Output on stdout: one line per uncovered scenario:
#   "<id> is covered by no issue (link 2)"
#
# No `eval`. TEST-SCENARIOS.md and issue text aren't fully under their own
# control. Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

set -uo pipefail

project_dir="${1:?usage: scenario-gate.sh <project_dir>}"
scenarios="$project_dir/TEST-SCENARIOS.md"

own_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
link2_lib="$own_dir/../../lib/link2.py"

# Yes mode only with both libs readable and python3 present; otherwise
# today's code below.
link2_active() {
  [ -r "$own_dir/../../lib/changes.sh" ] && [ -r "$link2_lib" ] || return 1
  command -v python3 >/dev/null 2>&1 || return 1
  # shellcheck source=lib/changes.sh
  . "$own_dir/../../lib/changes.sh" || return 1
  answered_yes "$project_dir" traceability-link-2
}

link2_unchecked() { # <reason>
  echo "link2-unchecked: $1"
  echo "warning: scenario-gate couldn't check link 2 ($1) and is skipping it." >&2
}

# link2_fetch_file <ref> <outfile>: raw TEST-SCENARIOS.md at <ref>. Exit 0
# read, 4 for an HTTP 404 (no such file at that ref), 1 for any other failure.
link2_fetch_file() {
  local err rc
  err="$(cd "$project_dir" && gh api -H 'Accept: application/vnd.github.raw' \
    "repos/{owner}/{repo}/contents/TEST-SCENARIOS.md?ref=$1" 2>&1 >"$2")"
  rc=$?
  [ "$rc" -eq 0 ] && return 0
  case "$err" in *"HTTP 404"*) return 4 ;; esac
  return 1
}

link2_gate() { # [<pr-number>]
  local pr="$1" issues head base status pull refs head_sha base_ref
  if ! command -v gh >/dev/null 2>&1; then
    link2_unchecked "gh not found"
    return 0
  fi
  case "$pr" in
    '') ;;
    *[!0-9]*) link2_unchecked "PR number '$pr' is not a number"; return 0 ;;
  esac
  # Global, not local: the EXIT trap runs after this function returns.
  tmp="$(mktemp -d)" || { link2_unchecked "no temporary directory"; return 0; }
  trap 'rm -rf "${tmp:-}"' EXIT
  issues="$tmp/issues.json"
  head="$tmp/head.md"
  base="$tmp/base.md"

  if [ -z "$pr" ]; then
    echo "link2-unchecked: no PR number, so PR-added IDs are unknown"
    [ -f "$scenarios" ] || return 0
  fi
  if ! (cd "$project_dir" && gh issue list --state all --limit 500 --json number,body) >"$issues" 2>"$tmp/err"; then
    link2_unchecked "the issue read failed"
    cat "$tmp/err" >&2
    return 0
  fi
  if [ -z "$pr" ]; then
    python3 -I "$link2_lib" classify --issues "$issues" --head "$scenarios" --no-base --limit 500 \
      || link2_unchecked "lib/link2.py could not classify"
    return 0
  fi

  if ! pull="$(cd "$project_dir" && gh api "repos/{owner}/{repo}/pulls/$pr" 2>"$tmp/err")"; then
    link2_unchecked "the read of PR #$pr failed"
    cat "$tmp/err" >&2
    return 0
  fi
  refs="$(printf '%s' "$pull" | python3 -I -c '
import json, sys
p = json.load(sys.stdin)
print(p["head"]["sha"] + "\t" + p["base"]["ref"])' 2>/dev/null)"
  head_sha="${refs%%$'\t'*}"
  base_ref="${refs#*$'\t'}"
  if [ -z "$refs" ] || [ -z "$head_sha" ] || [ -z "$base_ref" ] || [ "$head_sha" = "$refs" ]; then
    link2_unchecked "PR #$pr's head SHA or base ref could not be read"
    return 0
  fi

  link2_fetch_file "$head_sha" "$head"
  status=$?
  case "$status" in
    0) ;;
    4) : >"$head" ;;
    *) link2_unchecked "TEST-SCENARIOS.md at PR #$pr's head could not be read"; return 0 ;;
  esac
  local base_arg="--base"
  link2_fetch_file "$base_ref" "$base"
  status=$?
  case "$status" in
    0) ;;
    4) base_arg="--no-base" ;;
    *) link2_unchecked "TEST-SCENARIOS.md at the base $base_ref could not be read"; return 0 ;;
  esac
  if [ "$base_arg" = "--base" ]; then
    python3 -I "$link2_lib" classify --issues "$issues" --head "$head" --base "$base" --limit 500 --pr "$pr" \
      || link2_unchecked "lib/link2.py could not classify"
  else
    python3 -I "$link2_lib" classify --issues "$issues" --head "$head" --no-base --limit 500 --pr "$pr" \
      || link2_unchecked "lib/link2.py could not classify"
  fi
  return 0
}

if link2_active; then
  link2_gate "${2:-}"
  exit 0
fi

[ -f "$scenarios" ] || exit 0

# The heading rule of check-traceability.sh (link 1), A91 decisions 2 and 4 and
# A105: only headings count, the prefix isn't fixed (F/S is customary,
# R/A/B/P/OP occur), `### S5: x`, `### S5. x` and `### S5—x` are IDs, and a
# heading inside a fenced code block is not. lib/link2.py reads the same rule
# in yes mode; one parity case keeps the three readers equal.
scenario_ids="$(LC_ALL=C awk '
  function runlen(s, c,   n) {
    n = 0
    while (substr(s, n + 1, 1) == c) n++
    return n
  }
  BEGIN { em = "\342\200\224"; fence = 0 }
  {
    line = $0
    sub(/\r$/, "", line)
    s = line
    sub(/^[[:space:]]+/, "", s)
    if (fence) {
      n = runlen(s, fch)
      if (n >= flen && substr(s, n + 1) ~ /^[[:space:]]*$/) fence = 0
      next
    }
    c = substr(s, 1, 1)
    if (c == "`" || c == "~") {
      n = runlen(s, c)
      if (n >= 3 && !(c == "`" && index(substr(s, n + 1), "`") > 0)) {
        fence = 1; fch = c; flen = n
        next
      }
    }
    if (line ~ /^#+[[:space:]]+/) {
      t = line
      sub(/^#+[[:space:]]+/, "", t)
      if (match(t, /^[A-Z][A-Z]?[0-9]+[a-z]?/)) {
        r = substr(t, RLENGTH + 1)
        if (r == "" || r ~ /^[[:space:]]/ || r ~ /^[:.]([[:space:]]|$)/ || substr(r, 1, 3) == em)
          print substr(t, 1, RLENGTH)
      }
    }
  }
' "$scenarios")"
[ -n "$scenario_ids" ] || exit 0

if ! command -v gh >/dev/null 2>&1; then
  echo "warning: scenario-gate can't find gh and is skipping link 2." >&2
  exit 0
fi

issuebodies="$(gh issue list --state all --limit 500 --json body --jq '.[].body' 2>&1)"
status=$?
if [ "$status" -ne 0 ]; then
  echo "warning: scenario-gate couldn't consult issues (no network or no access) and is skipping link 2." >&2
  echo "$issuebodies" >&2
  exit 0
fi

# Same shape as covers_raw/covers_tokens in check-traceability.sh: only the
# **Covers:** field at the start of a line counts, comma-separated. Also
# matches the pre-migration **Dekt:** field (permanent exception, see
# above) — hence the alternation in the grep patterns below.
gedekt="$(printf '%s\n' "$issuebodies" \
  | grep -E '^\*\*(Covers|Dekt):\*\*' \
  | sed 's/^\*\*Covers:\*\*[[:space:]]*//; s/^\*\*Dekt:\*\*[[:space:]]*//' \
  | tr ',' '\n' \
  | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' \
  | grep -v '^$' \
  | sort -u)"

printf '%s\n' "$scenario_ids" | while IFS= read -r id; do
  [ -n "$id" ] || continue
  # <<< here-string, not a piped printf | grep -q: SIGPIPE/pipefail race,
  # see issue #218.
  if ! grep -qxF "$id" <<<"$gedekt"; then
    echo "$id is covered by no issue (link 2)"
  fi
done
