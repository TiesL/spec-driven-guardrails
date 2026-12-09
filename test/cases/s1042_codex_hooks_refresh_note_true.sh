#!/usr/bin/env bash
# S1042 — the v0.13.0 note on the Codex --hooks refresh is true for the stale and for the refreshed guard bundle: on a not-a-work-item adoption PR the two gates differ, and the guard blocks on the stale one (#977 AC7)
# Covers: F13
#
# Seam: two copies of the Codex guard bundle (the files of adapters/codex/guard-bundle.list
# in the layout of .codex/sdg-guard/), one refreshed (the files of this tree) and one stale
# (the three files #759 changed, lib/model-record.sh, lib/model-record-epic.py and
# skills/pre-merge-review/model-record-gate.sh, as main 7c0abdf has them), each run on the
# world of S962 arm 1 with the fake gh of the fixtures: a project that answers
# process-multi-agent-roles yes, a PR whose Closes #<n> issue holds one valid
# not-a-work-item record and no stage marker. The bundle's own model-record-gate.sh runs
# on it, and so does the bundle's own hooks/git-guardrails on a `gh pr merge` call (the
# S186 pattern), which is the guard's rule: it blocks on a line that starts "role-played: ".
# Neither run is an observed Codex session, and the notes may not say that one was.
# The oracle for the notes is those two runs. The CHANGELOG text is read through
# test/fixtures/changelog-977-facts.py as facts (the condition, what the stale gate
# prints and the guard does with it, what the refreshed gate does, no unqualified "no
# merge verdict" claim, no observed session, "should" and the unchanged hook stay, no new
# ./ command), never as one wording. Falsifiers: the unqualified sentence "Neither Codex
# refresh changes a merge verdict" stays; the note says a stale bundle allows the PR; the
# two runs stop differing; the classifier reads a wording wrongly (its controls).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"

facts="$TEST_REPO_ROOT/test/fixtures/changelog-977-facts.py"
changelog="$TEST_REPO_ROOT/CHANGELOG.md"
list="adapters/codex/guard-bundle.list"
base=7c0abdf
changed="lib/model-record.sh lib/model-record-epic.py skills/pre-merge-review/model-record-gate.sh"
waiver='model-record: a pipeline-override (scope=not-a-work-item) waived the role-play findings'

command -v jq >/dev/null 2>&1 || { fail "S1042 — jq is needed by the fake gh"; test_done; }
git -C "$TEST_REPO_ROOT" cat-file -e "$base^{commit}" 2>/dev/null \
  || { fail "S1042 — main $base is not in this clone (a shallow clone cannot supply the stale bundle files)"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# A bundle as `adopt.sh --runtime codex --hooks` copies it: the listed files, same layout.
# The stale one holds the three changed files as $base has them.
make_bundle() { # <dest> <fresh|stale>
  local dest="$1" kind="$2" name
  while IFS= read -r name; do
    mkdir -p "$dest/$(dirname "$name")"
    cp -p "$TEST_REPO_ROOT/$name" "$dest/$name"
    if [ "$kind" = stale ]; then
      case " $changed " in
        *" $name "*) git -C "$TEST_REPO_ROOT" show "$base:$name" > "$dest/$name" 2>/dev/null \
          || fail "S1042 — $name is not readable at $base" ;;
      esac
    fi
  done < <(grep -v '^[[:space:]]*#' "$TEST_REPO_ROOT/$list" | grep -v '^[[:space:]]*$')
}

# Given: the refresh copies the three files, and a stale bundle differs in them.
for name in $changed; do
  grep -qx "$name" "$TEST_REPO_ROOT/$list" || fail "S1042 — $name is not in $list, so the --hooks refresh does not copy it"
done
make_bundle "$SANDBOX/fresh" fresh
make_bundle "$SANDBOX/stale" stale
for name in $changed; do
  cmp -s "$SANDBOX/fresh/$name" "$SANDBOX/stale/$name" && fail "S1042 — $name is the same at $base and here, so a stale bundle does not differ in it"
done

# Given: the world of S962 arm 1, in an opted-in project on a feature branch.
fakebin="$(fake_gh_merge_rest "$SANDBOX/ghdata")"
export FAKE_GH_DATA="$SANDBOX/ghdata"
mkdir -p "$FAKE_GH_DATA"
project="$(fresh_project optin)"
git -C "$project" commit -q --allow-empty -m start
git -C "$project" checkout -q -b feature/work
write_adoption "$project/WORKFLOW-ADOPTION.md" process-multi-agent-roles yes
record='<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason="adoption setup, not a work item" -->'
rm -f "${FAKE_GH_DATA:?}"/*.json
json_pr "$FAKE_GH_DATA/pr-246.json" "Adopt the workflow" "Closes #239"
json_comments "$FAKE_GH_DATA/comments-246.json"
json_comments "$FAKE_GH_DATA/reviews-246.json"
json_comments "$FAKE_GH_DATA/comments-239.json" "$record"

run_gate() { # <bundle> -> $gate_out, $gate_status
  gate_out="$(cd "$project" && PATH="$fakebin:$PATH" "$1/skills/pre-merge-review/model-record-gate.sh" 246 2>/dev/null)"
  gate_status=$?
}
run_guard() { # <bundle> -> $guard_out, $guard_status
  local input='{"tool_name":"Bash","cwd":"'"$project"'","tool_input":{"command":"gh pr merge 246"}}'
  guard_out="$(printf '%s' "$input" | PATH="$fakebin:$PATH" "$1/hooks/git-guardrails" 2>&1)"
  guard_status=$?
}

# When the gate and the guard of each bundle run on that world:
run_gate "$SANDBOX/stale"; stale_gate="$gate_out"; stale_gate_status=$gate_status
run_guard "$SANDBOX/stale"; stale_guard="$guard_out"; stale_guard_status=$guard_status
run_gate "$SANDBOX/fresh"; fresh_gate="$gate_out"; fresh_gate_status=$gate_status
run_guard "$SANDBOX/fresh"; fresh_guard="$guard_out"; fresh_guard_status=$guard_status

# Then the stale bundle keeps the finding and the guard blocks on it ...
[ "$stale_gate_status" -eq 0 ] || fail "S1042 — the stale gate exited $stale_gate_status: $stale_gate"
grep -q '^role-played: stages missing: ' <<<"$stale_gate" \
  || fail "S1042 — the stale gate prints no 'role-played: stages missing:' line for a not-a-work-item record: $stale_gate"
case "$stale_gate" in *"$waiver"*) fail "S1042 — the stale gate waives the findings, so the two bundles do not differ: $stale_gate" ;; esac
[ "$stale_guard_status" -eq 2 ] || fail "S1042 — the guard of the stale bundle exited $stale_guard_status, expected the block (2): $stale_guard"
assert_contains "S1042 — the guard of the stale bundle names the finding" "role-played: stages missing:" "$stale_guard"
# ... and the refreshed bundle waives it and the guard lets the merge go on.
[ "$fresh_gate_status" -eq 0 ] || fail "S1042 — the refreshed gate exited $fresh_gate_status: $fresh_gate"
grep -q '^role-played: ' <<<"$fresh_gate" && fail "S1042 — the refreshed gate still prints a role-played line: $fresh_gate"
assert_contains "S1042 — the refreshed gate" "$waiver" "$fresh_gate"
[ "$fresh_guard_status" -eq 0 ] || fail "S1042 — the guard of the refreshed bundle exited $fresh_guard_status, expected 0: $fresh_guard"

# The notes are true for both runs: the stale gate prints role-played and the guard blocks on it,
# the refreshed gate waives it. The facts come from the classifier, never from one wording.
missing="$(python3 -I "$facts" "$changelog" codex 2>&1)" \
  || { fail "S1042 — the Codex part of the v0.13.0 adopter paragraph cannot be read: $missing"; missing=""; }
if [ -n "$missing" ]; then
  fail "S1042 — the v0.13.0 note on the Codex --hooks refresh does not state: $(printf '%s' "$missing" | tr '\n' ' ')(the runs above: the stale gate prints 'role-played: stages missing:' and the guard blocks on it, the refreshed gate waives it)"
fi

# The classifier itself: wordings that must pass and wordings that must not.
controls="$(python3 -I "$facts" controls codex 2>&1)" || fail "S1042 — the classifier controls went the wrong way: $controls"

test_done
