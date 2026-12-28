#!/usr/bin/env bash
# A stub `gh` for docs/measure-ci-timing.sh (#842, A154 seam 1). It answers exactly the three call shapes the helper
# makes and nothing else; any other argv is written to stderr and ends with status 99. Each argv is appended to the file
# STUB_CALLS names, one line per call.
#
#   gh run list -R <repo> --workflow <name> --status success --limit <n> --json <fields>   -> $STUB_FIX/$STUB_RUNLIST
#   gh run view -R <repo> <id> --json jobs                                                   -> $STUB_FIX/jobs-<id>.json
#   gh run view -R <repo> <id> [--attempt <n>] --log                                         -> $STUB_FIX/log-<id>.txt
#
# Environment: REPO (the repository the helper passes), STUB_FIX, STUB_CALLS, STUB_RUNLIST.

printf '%s\n' "$*" >> "${STUB_CALLS:?}"
fix="${STUB_FIX:?}"
repo="${REPO:?}"

case "$*" in
  "run list -R $repo --workflow "*" --status success --limit "*" --json databaseId,createdAt,updatedAt,event,headBranch,headSha")
    if [ -f "$fix/${STUB_RUNLIST:-none}" ]; then
      cat "$fix/$STUB_RUNLIST"
      exit 0
    fi
    ;;
esac

if [ "${1:-}" = run ] && [ "${2:-}" = view ] && [ "${3:-}" = -R ] && [ "${4:-}" = "$repo" ]; then
  id="${5:-}"
  rest="${*:6}"
  file=""
  case "$id" in
    '' | *[!0-9]*) ;;
    *)
      case "$rest" in
        "--json jobs") file="jobs-$id.json" ;;
        "--log") file="log-$id.txt" ;;
        "--attempt "[0-9]*" --log") file="log-$id.txt" ;;
      esac
      ;;
  esac
  if [ -n "$file" ] && [ -f "$fix/$file" ]; then
    cat "$fix/$file"
    exit 0
  fi
fi

printf 'gh stub: unexpected argv: %s\n' "$*" >&2
exit 99
