#!/usr/bin/env bash
# S1347 — A run ends with counts by kind, or says it did not run and shows no
# count; on GitHub the last line is also an annotation (#748 AC4, AC5; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT
pd_require_script S1347

pd_new_repo counts
repo="$PD_REPO"
base="$PD_SHA"
pd_write "clean.txt" "nothing here"
pd_commit
clean="$PD_SHA"
pd_write "mixed.txt" "$PD_MAC and $PD_LINUX" "$PD_ENCODED" "$PD_MAIL, $PD_MAIL" "$PD_MAIL"
pd_commit
mixed="$PD_SHA"

# --- A complete run: counts, zero included; findings do not change the exit ----
pd_run "$base" "$clean"
pd_expect "S1347 clean change" "$(pd_done 0 0 0 0)"
[ "$PD_OUT" = "$(pd_done 0 0 0 0)" ] || fail "S1347 clean change — expected the done line alone, got: $PD_OUT"
pd_run "$base" "$base"
pd_expect "S1347 empty range" "$(pd_done 0 0 0 0)"

pd_run "$clean" "$mixed"
pd_expect "S1347 one finding per match" "$(pd_done 2 1 3 0)" \
  "$(pd_finding mixed.txt 1 home-path)" "$(pd_finding mixed.txt 1 home-path)" \
  "$(pd_finding mixed.txt 2 home-path-encoded)" \
  "$(pd_finding mixed.txt 3 email)" "$(pd_finding mixed.txt 3 email)" \
  "$(pd_finding mixed.txt 4 email)"

# --- Annotations -------------------------------------------------------------
GITHUB_ACTIONS=true pd_run "$base" "$clean"
[ "$PD_OUT" = "$(pd_done 0 0 0 0)"$'\n'"::notice::$(pd_done 0 0 0 0)" ] \
  || fail "S1347 — on GitHub a complete run must end with the done line and its ::notice::, got: $PD_OUT"
GITHUB_ACTIONS=true pd_run "$base"
[ "$PD_STATUS" -eq 2 ] || fail "S1347 — did not run on GitHub: exit $PD_STATUS, expected 2"
first="$(head -n 1 <<< "$PD_OUT")"
case "$first" in
  "personal-data: did not run: "?*) ;;
  *) fail "S1347 — on GitHub the first line is not a did-not-run line: $PD_OUT" ;;
esac
[ "$PD_OUT" = "$first"$'\n'"::warning::$first" ] \
  || fail "S1347 — on GitHub did-not-run must end with its ::warning::, got: $PD_OUT"

# --- Every cause of "did not run" ----------------------------------------------
# dnr <label> <arguments...>: exit 2, one fixed line, no count, nothing else.
dnr() {
  local label="$1"
  shift
  pd_run "$@"
  [ "$PD_STATUS" -eq 2 ] || fail "S1347 $label — exit $PD_STATUS, expected 2"
  case "$PD_OUT" in
    *$'\n'*) fail "S1347 $label — more than one line: $PD_OUT" ;;
    "personal-data: did not run: "?*) ;;
    *) fail "S1347 $label — no did-not-run line: $PD_OUT" ;;
  esac
  case "$PD_OUT$PD_ERR" in
    *"personal-data: done"*|*"home-path="*|*"email="*) fail "S1347 $label — a count appears after an incomplete run: $PD_OUT" ;;
  esac
  case "$PD_ERR$PD_OUT" in
    *Traceback*|*"fatal:"*) fail "S1347 $label — a traceback or git's error text is shown" ;;
  esac
  pd_expect_no_data "S1347 $label"
}

zero="0000000000000000000000000000000000000000"
dnr "no arguments"
dnr "one argument" "$base"
dnr "three arguments" "$base" "$mixed" "$mixed"
dnr "unknown base" "1111111111111111111111111111111111111111" "$mixed"
reason="$PD_OUT"
dnr "other unknown base" "2222222222222222222222222222222222222222" "$mixed"
[ "$PD_OUT" = "$reason" ] || fail "S1347 — the reason is not a fixed text: '$reason' and '$PD_OUT'"
dnr "unknown head" "$base" "1111111111111111111111111111111111111111"
dnr "all-zero base" "$zero" "$mixed"
dnr "all-zero head" "$base" "$zero"
dnr "data as an argument" "$PD_MAIL" "$PD_LINUX"

orphan="$(git -C "$repo" commit-tree -m orphan "$mixed^{tree}")"
dnr "no merge base" "$orphan" "$mixed"

mkdir "$SANDBOX/notarepo"
PD_REPO="$SANDBOX/notarepo"
dnr "not a repository" "$base" "$mixed"
PD_REPO="$repo"

mkdir "$SANDBOX/badgit"
printf '#!/bin/sh\necho "fatal: %s" >&2\necho "%s"\nexit 1\n' "$PD_MAIL" "$PD_LINUX" > "$SANDBOX/badgit/git"
chmod +x "$SANDBOX/badgit/git"
PATH="$SANDBOX/badgit:$PATH" dnr "git failing" "$base" "$mixed"

# list <label> <new content of allow.tsv>
list() {
  pd_copy_module "list-$1"
  printf '%b' "$2" > "$PD_COPY/allow.tsv"
  PD_SCRIPT="$PD_COPY/report.py" dnr "malformed list: $1" "$base" "$mixed"
}
list two-fields 'home-name\tlab\n'
list four-fields 'home-name\tlab\treason\tmore\n'
list empty-reason 'home-name\tlab\t\n'
list unknown-form 'home-nam\tlab\treason\n'

pd_copy_module list-missing
rm "$PD_COPY/allow.tsv"
PD_SCRIPT="$PD_COPY/report.py" dnr "missing list" "$base" "$mixed"
mkdir "$PD_COPY/allow.tsv"
PD_SCRIPT="$PD_COPY/report.py" dnr "unreadable list" "$base" "$mixed"

test_done
