#!/usr/bin/env bash
# wait-for-ci.sh — Enforces a CI-polling cadence as a script instead of a
# prose instruction an agent could improvise around
# (TiesL/spec-driven-guardrails#265, TiesL/spec-driven-guardrails#562). The
# cadence follows this project's real CI: a short fixed interval produces a
# dozen-plus premature "still pending" checks before CI ever finishes
# (TiesL/spec-driven-guardrails#215), and a fixed long one goes stale when
# CI gets slower or faster.
#
# Usage:
#   ./wait-for-ci.sh <pr-number>
#
# Waits 85% of the median duration (updatedAt - createdAt) of the last 10
# successful runs of the `CI` workflow without checking at all, then polls
# `gh pr checks` every 5% of it (minimum 30s) until every check reaches a
# terminal state. With fewer than 3 successful runs, or if `gh run list`
# fails or can't be parsed, it says so on stdout and falls back to 300s
# then 60s. A failed history lookup never changes the exit code. Exits 0
# if every check's terminal state counts as passing (SUCCESS, SKIPPED,
# NEUTRAL), non-zero otherwise — printing each check's name and state
# either way, so the caller doesn't have to re-query to see what failed.
#
# Requires gh; exits non-zero if it's missing or a lookup fails, rather
# than silently reporting success. This script's only job is answering
# "is it safe to ask for merge confirmation yet" — a false "yes" here is
# worse than a loud failure.
#
# In spec-driven-guardrails itself (SDG: its `origin` is
# github.com/TiesL/spec-driven-guardrails), and only there, each poll asks
# `local-macos-evidence.sh verify <pr-number>` (spec-driven-guardrails) from this script's directory
# instead of reading the check states itself (spec-driven-guardrails A88, A83; TiesL/spec-driven-guardrails#858). A
# capacity-only macOS verdict is terminal only after current local evidence
# verifies; other pending checks still wait. Each cycle prints
# `wait-for-ci: verify <verdict> <code>: <reason>`; it exits 0 on
# hosted-green or local-valid, keeps waiting while verify says
# waiter=continue, and exits 1 otherwise, each time after listing the checks.
# When the missing step is a local evidence record, the reason says so: the
# orchestrating session runs spec-driven-guardrails `local-macos-evidence.sh run <pr-number>`; this
# script never starts it. Every other repository keeps the behaviour below.
#
# Overridable via env vars: WAIT_FOR_CI_WORKFLOW (default CI),
# WAIT_FOR_CI_INITIAL_WAIT and WAIT_FOR_CI_POLL_INTERVAL (each beats the
# derived and the fallback value).
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

set -uo pipefail

pr_number="${1:?usage: wait-for-ci.sh <pr-number>}"

workflow="${WAIT_FOR_CI_WORKFLOW:-CI}"
history_window=10
min_history=3
fallback_initial=300
fallback_poll=60
poll_floor=30

if ! command -v gh >/dev/null 2>&1; then
  echo "wait-for-ci: gh is missing — can't check CI status." >&2
  exit 1
fi

# SDG recognition (spec-driven-guardrails A88): the lower-cased `origin` URL in one of its three
# GitHub forms, each with or without `.git` (six strings). Anything else, including a fork or an
# `insteadOf` rewrite, takes today's path with no extra call and no output.
sdg=0
origin_raw="$(git config --get remote.origin.url 2>/dev/null)"
origin_url="$(printf '%s' "$origin_raw" | tr '[:upper:]' '[:lower:]')"
case "$origin_url" in
  git@github.com:tiesl/spec-driven-guardrails|git@github.com:tiesl/spec-driven-guardrails.git|\
  ssh://git@github.com/tiesl/spec-driven-guardrails|ssh://git@github.com/tiesl/spec-driven-guardrails.git|\
  https://github.com/tiesl/spec-driven-guardrails|https://github.com/tiesl/spec-driven-guardrails.git)
    sdg=1 ;;
esac
# The merge guard's rewrite rule (merge_repository_identity): a failing
# config read, or any `url.<base>.insteadOf` value that is a literal prefix
# of the raw (not lower-cased) URL, takes today's path.
if [ "$sdg" -eq 1 ]; then
  rewrites="$(git config --get-regexp '^url\..*\.insteadof$' 2>/dev/null)"
  case "$?" in
    0|1) ;;
    *) sdg=0 ;;
  esac
  while [ "$sdg" -eq 1 ] && IFS= read -r row; do
    [ -n "$row" ] || continue
    row="${row#"${row%%[![:space:]]*}"}"
    rewrite="${row#"${row%%[[:space:]]*}"}"
    rewrite="${rewrite#"${rewrite%%[![:space:]]*}"}"
    case "$origin_raw" in
      "$rewrite"*) sdg=0 ;;
    esac
  done <<EOF
$rewrites
EOF
fi
if [ "$sdg" -eq 1 ]; then
  verifier="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/local-macos-evidence.sh" # spec-driven-guardrails verifier
  if [ ! -f "$verifier" ] || [ ! -x "$verifier" ]; then
    echo "wait-for-ci: $verifier is missing or not executable — can't judge CI in this repository." >&2
    exit 1
  fi
fi

use_fallback() {
  derived_initial="$fallback_initial"
  derived_poll="$fallback_poll"
  echo "wait-for-ci: no usable CI history ($1); using the fallback: first check after ${fallback_initial}s, then every ${fallback_poll}s."
}

# Sets derived_initial / derived_poll from the median duration of recent
# successful runs of $workflow, or the fallback values (with a notice).
# The date arithmetic runs inside gh's built-in jq, so there is no
# BSD/GNU `date` split and no external jq dependency.
derive_timing() {
  local durations rc line bad n mid i v a b median sorted
  durations="$(gh run list --workflow "$workflow" --status success --limit "$history_window" --json createdAt,updatedAt --jq '.[] | ((.updatedAt|fromdateiso8601) - (.createdAt|fromdateiso8601))' 2>/dev/null)"
  rc=$?
  if [ "$rc" -ne 0 ]; then
    use_fallback "gh run list failed"
    return
  fi

  bad=0
  while IFS= read -r line; do
    case "$line" in
      '') ;;
      *[!0-9]*) bad=1 ;;
    esac
  done <<EOF
$durations
EOF
  if [ "$bad" -eq 1 ]; then
    use_fallback "unparseable history"
    return
  fi

  sorted="$(printf '%s\n' "$durations" | sort -n)"
  # shellcheck disable=SC2086
  set -- $sorted
  n=$#
  if [ "$n" -lt "$min_history" ]; then
    use_fallback "only $n successful runs (need $min_history)"
    return
  fi

  mid=$(( (n + 1) / 2 ))
  i=0
  a=0
  b=0
  for v in "$@"; do
    i=$((i + 1))
    [ "$i" -eq "$mid" ] && a="$v"
    [ "$i" -eq $((mid + 1)) ] && b="$v"
  done
  if [ $((n % 2)) -eq 1 ]; then
    median="$a"
  else
    median=$(( (a + b) / 2 ))
  fi

  derived_initial=$(( median * 85 / 100 ))
  derived_poll=$(( median * 5 / 100 ))
  [ "$derived_poll" -ge "$poll_floor" ] || derived_poll="$poll_floor"
  echo "wait-for-ci: median of the last $n successful $workflow runs is ${median}s; first check after ${derived_initial}s, then every ${derived_poll}s."
}

# Only look up history when at least one of the two values is not overridden.
derived_initial="$fallback_initial"
derived_poll="$fallback_poll"
if [ -z "${WAIT_FOR_CI_INITIAL_WAIT:-}" ] || [ -z "${WAIT_FOR_CI_POLL_INTERVAL:-}" ]; then
  derive_timing
fi
initial_wait="${WAIT_FOR_CI_INITIAL_WAIT:-$derived_initial}"
poll_interval="${WAIT_FOR_CI_POLL_INTERVAL:-$derived_poll}"

echo "wait-for-ci: waiting ${initial_wait}s before the first check on PR #$pr_number..."
sleep "$initial_wait"

# Non-terminal states: still running, nothing to report yet.
is_pending() {
  case "$1" in
    PENDING|QUEUED|IN_PROGRESS|REQUESTED|WAITING) return 0 ;;
    *) return 1 ;;
  esac
}

# Terminal states that count as passing. Anything else terminal (FAILURE,
# ERROR, CANCELLED, TIMED_OUT, ACTION_REQUIRED, STARTUP_FAILURE, STALE, ...)
# counts as a failure.
is_passing() {
  case "$1" in
    SUCCESS|SKIPPED|NEUTRAL) return 0 ;;
    *) return 1 ;;
  esac
}

# Prints each check's name and state (one `gh pr checks`), for the SDG path.
list_checks() {
  local listing name state
  if ! listing="$(gh pr checks "$pr_number" --json name,state --jq '.[] | "\(.name)\t\(.state)"' 2>&1)"; then
    echo "wait-for-ci: couldn't list PR #$pr_number's checks: $listing" >&2
    return
  fi
  while IFS="$(printf '\t')" read -r name state; do
    [ -n "$name" ] || continue
    echo "$name: $state"
  done <<EOF
$listing
EOF
}

# One verify call: sets verdict, code, waiter and reason, or returns 1 when
# the result is not exactly the four lines whose verdict matches the exit
# code (spec-driven-guardrails A88 Interface: such a result counts as blocked).
sdg_verify() {
  local out rc line n=0
  verdict="" code="" waiter="" reason=""
  out="$("$verifier" verify "$pr_number" </dev/null)"
  rc=$?
  while IFS= read -r line; do
    n=$((n + 1))
    case "$n:$line" in
      1:verdict=*) verdict="${line#verdict=}" ;;
      2:code=*) code="${line#code=}" ;;
      3:waiter=*) waiter="${line#waiter=}" ;;
      4:reason=*) reason="${line#reason=}" ;;
      *) return 1 ;;
    esac
  done <<EOF
$out
EOF
  [ "$n" -eq 4 ] || return 1
  case "$verdict:$rc" in
    hosted-green:0|local-valid:3|capacity-pending:4|blocked:5) ;;
    *) return 1 ;;
  esac
  case "$waiter" in
    continue|stop) ;;
    *) return 1 ;;
  esac
  grep -Eq '^[a-z]+(\.[a-z0-9-]+)+$' <<<"$code"
}

if [ "$sdg" -eq 1 ]; then
  while true; do
    if ! sdg_verify; then
      echo "wait-for-ci: spec-driven-guardrails local-macos-evidence.sh verify gave no usable verdict for PR #$pr_number; CI counts as not green." >&2
      list_checks
      exit 1
    fi
    echo "wait-for-ci: verify $verdict $code: $reason"
    case "$verdict" in
      hosted-green|local-valid)
        list_checks
        echo "wait-for-ci: the CI verdict is green ($verdict)."
        exit 0 ;;
    esac
    [ "$waiter" = continue ] || break
    sleep "$poll_interval"
  done
  list_checks
  echo "wait-for-ci: the CI verdict is $verdict ($code); waiting cannot change it." >&2
  exit 1
fi

# One query per poll, name+state together — not a separate --json state
# pass for the pending-loop and a second --json name,state pass afterward
# just to print names: two queries invite exactly the drift a single
# source of truth avoids, and cost an avoidable extra network round trip
# each time. Found during TiesL/spec-driven-guardrails#279's review.
while true; do
  detail="$(gh pr checks "$pr_number" --json name,state --jq '.[] | "\(.name)\t\(.state)"' 2>&1)"
  status=$?
  if [ "$status" -ne 0 ]; then
    echo "wait-for-ci: couldn't consult PR #$pr_number's checks: $detail" >&2
    exit 1
  fi

  still_pending=0
  while IFS="$(printf '\t')" read -r _name state; do
    [ -n "$state" ] || continue
    if is_pending "$state"; then
      still_pending=1
      break
    fi
  done <<EOF
$detail
EOF

  [ "$still_pending" -eq 1 ] || break
  sleep "$poll_interval"
done

# A PR with zero checks at all isn't "all checks passed" — there is
# nothing to have passed. Reported as inconclusive, not silent success:
# the whole point of this script is answering whether it's safe to ask
# for merge confirmation, and "no checks ran" doesn't answer that. Found
# during TiesL/spec-driven-guardrails#279's review (untested edge case in
# round 1).
if [ -z "$detail" ]; then
  echo "wait-for-ci: PR #$pr_number has no checks at all — nothing to wait for or confirm." >&2
  exit 1
fi

while IFS="$(printf '\t')" read -r name state; do
  [ -n "$name" ] || continue
  echo "$name: $state"
done <<EOF
$detail
EOF

all_pass=1
while IFS="$(printf '\t')" read -r _name state; do
  [ -n "$state" ] || continue
  is_passing "$state" || all_pass=0
done <<EOF
$detail
EOF

if [ "$all_pass" -eq 1 ]; then
  echo "wait-for-ci: all checks passed."
  exit 0
fi
echo "wait-for-ci: one or more checks did not pass." >&2
exit 1
