#!/usr/bin/env bash
# S1346 — The check reads exactly the lines the change adds, since the merge
# base, at their line numbers in the new file (#748 AC2, AC6, AC12; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT
pd_require_script S1346

# --- Old lines, removed lines and the base's own new lines are not reported ------
pd_new_repo range
pd_write "kept.txt" "$PD_MAIL" one two three four five six seven eight nine ten
pd_write "gone.txt" "$PD_LINUX"
pd_write "moved.txt" "$PD_MAC" alpha beta gamma delta
pd_commit
fork="$PD_SHA"
git -C "$PD_REPO" checkout -q -b topic
pd_write "kept.txt" "$PD_MAIL" one "$PD_LINUX" two three four five six seven eight nine ten "$PD_MAC"
rm "$PD_REPO/gone.txt"
git -C "$PD_REPO" mv moved.txt renamed.txt
printf '%s\n' "$PD_MAIL" >> "$PD_REPO/renamed.txt"
pd_commit
head="$PD_SHA"
git -C "$PD_REPO" checkout -q main
pd_write "base-only.txt" "$PD_MAIL" "$PD_LINUX"
pd_commit
moved_base="$PD_SHA"

pd_run "$moved_base" "$head"
pd_expect "S1346 base moved on" "$(pd_done 2 0 1 0)" \
  "$(pd_finding kept.txt 3 home-path)" \
  "$(pd_finding kept.txt 13 home-path)" \
  "$(pd_finding renamed.txt 6 email)"
pd_run "$fork" "$head"
pd_expect "S1346 base at the fork" "$(pd_done 2 0 1 0)" \
  "$(pd_finding kept.txt 3 home-path)" \
  "$(pd_finding kept.txt 13 home-path)" \
  "$(pd_finding renamed.txt 6 email)"

# --- Existing lines stay silent when their file gets another line (AC12) -----------
# Scratch files under the names of the two accepted locations; neither the real
# files nor their line numbers are read.
pd_new_repo accepted
pd_write "ARCHITECTURE.md" one two "$PD_MAC" three four five six seven eight nine
pd_write "docs/completion-live-evidence.json" "{" "$PD_MAC" "$PD_ENCODED" "}"
pd_commit
base="$PD_SHA"
pd_write "ARCHITECTURE.md" added one two "$PD_MAC" three four five six seven eight nine "$PD_LINUX"
pd_write "docs/completion-live-evidence.json" "{" "$PD_MAC" "$PD_ENCODED" "$PD_MAIL" "}"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1346 existing lines in a changed file" "$(pd_done 1 0 1 0)" \
  "$(pd_finding ARCHITECTURE.md 12 home-path)" \
  "$(pd_finding docs/completion-live-evidence.json 4 email)"

# --- Added lines that look like diff headers are content ---------------------------
pd_new_repo headers
base="$PD_SHA"
pd_write "shaped.txt" \
  "++ b/$PD_MAIL" \
  "-- a/x" \
  "@@ -1 +1 @@ $PD_LINUX" \
  "diff --git a/x b/x" \
  "$PD_MAC"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1346 header-shaped lines" "$(pd_done 2 0 1 0)" \
  "$(pd_finding shaped.txt 1 email)" \
  "$(pd_finding shaped.txt 3 home-path)" \
  "$(pd_finding shaped.txt 5 home-path)"

# --- No path is left out; other bytes are not fatal; binary files are counted ------
pd_new_repo paths
base="$PD_SHA"
pd_write "test/fixtures/sample.sh" "$PD_LINUX"
pd_write ".hidden/x" "$PD_MAIL"
printf 'caf\351 %s\n' "$PD_MAIL" > "$PD_REPO/latin1.txt"
printf '\000\001\002 %s\n' "$PD_MAIL" > "$PD_REPO/blob.bin"
printf 'no newline at the end %s' "$PD_LINUX" > "$PD_REPO/last.txt"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1346 paths and bytes" "$(pd_done 2 0 2 1)" \
  "$(pd_finding test/fixtures/sample.sh 1 home-path)" \
  "$(pd_finding .hidden/x 1 email)" \
  "$(pd_finding latin1.txt 1 email)" \
  "$(pd_finding last.txt 1 home-path)"

# --- No external diff and no text conversion can hide a line -------------------------
pd_new_repo external
base="$PD_SHA"
pd_write ".gitattributes" "*.txt diff=hide"
pd_write "x.txt" "$PD_MAIL"
git -C "$PD_REPO" config diff.hide.textconv true
git -C "$PD_REPO" config diff.external true
pd_commit
GIT_EXTERNAL_DIFF=true pd_run "$base" "$PD_SHA"
pd_expect "S1346 external diff and textconv" "$(pd_done 0 0 1 0)" "$(pd_finding x.txt 1 email)"

test_done
