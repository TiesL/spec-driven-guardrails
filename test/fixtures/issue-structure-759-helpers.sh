# Helpers for the #759 link-4 cases (S956-S959). Sourced after test/lib.sh.
#
# isg_fake_gh <data-dir>: a recording fake `gh` for issue-structure-gate.sh.
# It serves, from <data-dir>, exactly the REST shapes the gate uses:
#   pulls/N            -> pr-N.txt        (title SOH body, as the gate's --jq prints it)
#   issues/N           -> issue-N.json    (the REST issue object: labels, body and,
#                         for a pull request, pull_request); the --jq expression
#                         the gate passes is run with real jq, as gh does (#759 A90 addendum 3)
#   issues/N/comments  -> comments-N.json (array of {body}); the --jq expression
#                         the gate passes is run with real jq, as gh does
#   pulls/N/reviews    -> reviews-N.json  (same)
# Every call's argv is appended to <data-dir>/calls. A missing file, or
# ISG_COMMENTS_FAIL=1 on a comments call, is a failed call (exit 1, HTTP 403).
# Echoes the bin directory.
isg_fake_gh() {
  local bin="$SANDBOX/fakegh-isg"
  mkdir -p "$bin" "$1"
  cat > "$bin/gh" <<'GHEOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$ISG_DATA/calls"
[ "${1:-}" = "api" ] || exit 1
ep="$2"
shift 2
expr=""
while [ $# -gt 0 ]; do
  case "$1" in
    --jq|-q) expr="$2"; shift 2 ;;
    *) shift ;;
  esac
done
ep="${ep#repos/\{owner\}/\{repo\}/}"
case "$ep" in
  pulls/*/reviews)   f="$ISG_DATA/reviews-$(echo "$ep" | sed 's#pulls/\([0-9]*\)/reviews#\1#').json" ;;
  pulls/*)           f="$ISG_DATA/pr-${ep#pulls/}.txt" ;;
  issues/*/comments) f="$ISG_DATA/comments-$(echo "$ep" | sed 's#issues/\([0-9]*\)/comments#\1#').json" ;;
  issues/*)          f="$ISG_DATA/issue-${ep#issues/}.json" ;;
  *)                 f="" ;;
esac
case "$ep" in
  issues/*/comments|pulls/*/reviews)
    if [ "${ISG_COMMENTS_FAIL:-}" = 1 ]; then echo "HTTP 403: comments forbidden" >&2; exit 1; fi ;;
esac
if [ -z "$f" ] || [ ! -f "$f" ]; then echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi
case "$f" in
  *.json) if [ -n "$expr" ]; then jq -r "$expr" "$f"; else cat "$f"; fi ;;
  *) cat "$f" ;;
esac
GHEOF
  chmod +x "$bin/gh"
  echo "$bin"
}

# isg_pr <n> <title-and-body-text>: PR n, closing keyword text in the title slot.
isg_pr() { printf '%s\001%s' "$2" "${3:-}" > "$ISG_DATA/pr-$1.txt"; }
# isg_issue <n> <labels> <body> [kind]: the REST issue object. <labels> is a comma list.
# kind: issue (default, no pull_request key), pr (pull_request is an object, as GitHub
# serves a pull request on issues/<n>), null-pr (pull_request key present, value null).
isg_issue() {
  local kind="${4:-issue}" pr='{}'
  case "$kind" in
    issue) jq -n --arg l "$2" --arg b "$3" \
      '{labels: ($l | split(",") | map(select(. != "") | {name: .})), body: $b}' > "$ISG_DATA/issue-$1.json" ;;
    pr|null-pr)
      [ "$kind" = pr ] || pr='null'
      jq -n --arg l "$2" --arg b "$3" --argjson p "$pr" \
        '{labels: ($l | split(",") | map(select(. != "") | {name: .})), body: $b, pull_request: $p}' > "$ISG_DATA/issue-$1.json" ;;
    *) echo "isg_issue: unknown kind $kind" >&2; return 1 ;;
  esac
}
# isg_comments <n> <body>...: the comments of issue or PR n; isg_reviews does the same for PR reviews.
isg_comments() {
  local n="$1"; shift
  jq -n '$ARGS.positional | map({body:.})' --args "$@" > "$ISG_DATA/comments-$n.json"
}
isg_reviews() {
  local n="$1"; shift
  jq -n '$ARGS.positional | map({body:.})' --args "$@" > "$ISG_DATA/reviews-$n.json"
}
# isg_record <scope> [decided-by] [reason]: the record line, as the writer prints it.
isg_record() {
  printf '<!-- pipeline-override: decided-by="%s" scope="%s" reason="%s" -->' \
    "${2:-human}" "$1" "${3:-adoption setup, not a work item}"
}
# A comment body the writer would post: record, blank line, plain text.
isg_posted() { printf '%s\n\nPipeline override recorded: not a work item.' "$(isg_record "$@")"; }
# isg_run <script> <pr>: stdout in $isg_out, stderr in $isg_err, exit in $isg_rc; calls reset.
isg_run() {
  : > "$ISG_DATA/calls"
  isg_out="$(PATH="$ISG_BIN:$PATH" "$1" "$2" 2> "$SANDBOX/isg.err")"
  isg_rc=$?
  isg_err="$(cat "$SANDBOX/isg.err")"
}
isg_skip_line() { printf 'issue-structure: #%s is marked not-a-work-item by a pipeline-override record; link 4 skipped' "$1"; }
isg_no_ac() { printf 'issue-structure: #%s is a work item with no AC<n> heading (link 4)' "$1"; }
isg_no_covers() { printf 'issue-structure: #%s is a work item with no Covers: field (link 4)' "$1"; }
