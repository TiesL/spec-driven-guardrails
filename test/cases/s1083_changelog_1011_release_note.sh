#!/usr/bin/env bash
# S1083 — v0.13.0 includes #1011's release note and tells Codex adopters with the optional hook bundle how to refresh it (#1014, Decision 37)
# Covers: F47

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

changelog="$TEST_REPO_ROOT/CHANGELOG.md"

# Return matching bullets and their indented continuations before the prose.
release_note() {
  changelog_section "$changelog" "$1" | awk '
    /^- / {
      label = substr($0, 1, index($0, ":") - 1)
      entry = label ~ /#(1011|986|985)([^0-9]|$)/
      if (entry) print
      next
    }
    /^[^[:space:]]/ { exit }
    entry && /^[[:blank:]]+[^[:space:]]/ { print }
  '
}

released="$(release_note '## v0.13.0')"
unreleased="$(release_note '## Unreleased')"
if [ -z "$released" ]; then
  fail "S1083 — v0.13.0 has no #1011/#986/#985 bullet before the adopter paragraph"
else
  [ "$(grep -c '^- ' <<<"$released")" -eq 1 ] \
    || fail "S1083 — v0.13.0 must have exactly one #1011/#986/#985 bullet"

  label="${released%%:*}"
  for issue in '#1011' '#986' '#985'; do
    grep -Eq "$issue([^0-9]|$)" <<<"$label" \
      || fail "S1083 — the v0.13.0 bullet does not identify $issue"
  done

  # Join wrapped lines. Keep the command, audience and both paths together.
  if ! awk '{$1=$1; printf "%s ", $0} END {print ""}' <<<"$released" \
    | awk '{gsub(/\. +/, ".\n"); print}' \
    | grep -i 'Codex' \
    | grep -Ei 'optional (codex )?(hook|guard) bundle' \
    | grep -Ei 're-?run|run .*again' \
    | grep -F 'adopt.sh --runtime codex --hooks' \
    | grep -F 'hooks/git-guardrails' \
    | grep -F 'hooks/read-command.py' >/dev/null; then
    fail "S1083 — the v0.13.0 bullet lacks the optional Codex --hooks refresh sentence for both bundle files"
  fi
fi

[ -z "$unreleased" ] || fail "S1083 — the #1011/#986/#985 bullet is still in Unreleased"
test_done
