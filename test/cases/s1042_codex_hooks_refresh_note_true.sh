#!/usr/bin/env bash
# S1042 — the v0.13.0 Codex --hooks note matches where the guard bundle refresh changes the merge verdict (#977 AC7)
# Covers: F13
#
# Seam: two copies of the Codex guard bundle (the files of adapters/codex/guard-bundle.list
# in the layout of .codex/sdg-guard/), one refreshed (the files of this tree) and one stale
# (the three files #759 changed, lib/model-record.sh, lib/model-record-epic.py and
# skills/pre-merge-review/model-record-gate.sh, as main 7c0abdf has them), each run on the
# A1–A5 and C1–C3 fixture worlds: a project that answers process-multi-agent-roles
# yes, with a record and stage markers varied across the PR and closing issue.
# The bundle's model-record-gate.sh runs on each world, as does its
# hooks/git-guardrails on a `gh pr merge` call (the
# S186 pattern), which is the guard's rule: it blocks on a line that starts "role-played: ".
# Neither run is an observed Codex session, and the notes may not say that one was.
# The oracles include both verdict changes and unchanged controls. The CHANGELOG text is read through
# test/fixtures/changelog-977-facts.py as facts (the condition, what the stale gate
# prints and the guard does with it, what the refreshed gate does, no unqualified "no
# merge verdict" claim, no observed session, "should" and the unchanged hook stay, no new
# ./ command), never as one wording. Falsifiers: the unqualified sentence "Neither Codex
# refresh changes a merge verdict" stays; the note says a stale bundle allows the PR; the
# condition at d987b8f excludes changed worlds; the classifier reads a wording wrongly.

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

# Given: an opted-in project on a feature branch. Each world rewrites all four fixtures.
fakebin="$(fake_gh_merge_rest "$SANDBOX/ghdata")"
export FAKE_GH_DATA="$SANDBOX/ghdata"
mkdir -p "$FAKE_GH_DATA"
project="$(fresh_project optin)"
git -C "$project" commit -q --allow-empty -m start
git -C "$project" checkout -q -b feature/work
write_adoption "$project/WORKFLOW-ADOPTION.md" process-multi-agent-roles yes
record='<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason="adoption setup, not a work item" -->'
guard_input='{"tool_name":"Bash","cwd":"'"$project"'","tool_input":{"command":"gh pr merge 246"}}'

check_bundle() { # <world> <stale|fresh> <finding or empty> <waived yes|no> <guard exit>
  local label="S1042 — $1 $2" bundle="$SANDBOX/$2" finding="$3" waived="$4" expected_exit="$5"
  local gate guard role_lines status=0
  gate="$(cd "$project" && PATH="$fakebin:$PATH" "$bundle/skills/pre-merge-review/model-record-gate.sh" 246 2>/dev/null)" \
    || fail "$label gate exited $?: $gate"
  role_lines="$(grep '^role-played:' <<<"$gate")"
  [ "$role_lines" = "$finding" ] || fail "$label gate finding: expected [$finding], got [$role_lines]"
  if [ "$waived" = yes ]; then
    grep -Fxq "$waiver" <<<"$gate" || fail "$label gate did not print the waiver: $gate"
  else
    if grep -Fq "$waiver" <<<"$gate"; then
      fail "$label gate unexpectedly printed the waiver: $gate"
    fi
  fi
  guard="$(printf '%s' "$guard_input" | PATH="$fakebin:$PATH" "$bundle/hooks/git-guardrails" 2>&1)" || status=$?
  [ "$status" -eq "$expected_exit" ] || fail "$label guard exited $status, expected $expected_exit: $guard"
  if [ "$expected_exit" -eq 2 ]; then
    assert_contains "$label guard names the finding" "$finding" "$guard"
  fi
}

check_world() { # <world> <stale finding or empty> <fresh waives yes|no>
  local world="$1" finding="$2" waived="$3" stale_exit=0
  json_pr "$FAKE_GH_DATA/pr-246.json" "Adopt the workflow" "$pr_body" || fail "S1042 — $world PR fixture"
  json_comments "$FAKE_GH_DATA/comments-246.json" ${pr_comments[@]+"${pr_comments[@]}"} || fail "S1042 — $world PR comments fixture"
  json_comments "$FAKE_GH_DATA/reviews-246.json" ${pr_reviews[@]+"${pr_reviews[@]}"} || fail "S1042 — $world PR reviews fixture"
  json_comments "$FAKE_GH_DATA/comments-239.json" ${issue_comments[@]+"${issue_comments[@]}"} || fail "S1042 — $world issue comments fixture"
  [ -z "$finding" ] || stale_exit=2
  check_bundle "$world" stale "$finding" no "$stale_exit"
  if [ "$waived" = yes ]; then
    check_bundle "$world" fresh "" yes 0
  else
    check_bundle "$world" fresh "$finding" no "$stale_exit"
  fi
}

discovery="$(mr Discovery)"
planning="$(mr Planning)"
test_stage="$(mr Test)"
implementation="$(mr Implementation)"
review="$(mr Review)"
five_missing='role-played: stages missing: Discovery, Planning, Test, Implementation, Review'
pr_body='Closes #239'
pr_comments=()
pr_reviews=()
issue_comments=("$record")
check_world A1 "$five_missing" yes
issue_comments=("$record" "$discovery" "$planning")
check_world A2 'role-played: stages missing: Test, Implementation, Review' yes
issue_comments=("$record")
pr_comments=("$review")
check_world A3 'role-played: stages missing: Discovery, Planning, Test, Implementation' yes
issue_comments=()
pr_comments=("$record")
check_world 'A4 (PR comment)' "$five_missing" yes
pr_comments=()
pr_body=$'Closes #239\n'"$record"
check_world 'A4 (PR description)' "$five_missing" yes
pr_body='Closes #239'
pr_reviews=("$record")
check_world 'A4 (PR review)' "$five_missing" yes
pr_reviews=()
issue_comments=("$record")
pr_comments=("$(printf '%s\n' "$discovery" "$planning" "$test_stage" "$implementation" "$review")")
check_world A5 'role-played: stages in one text: Discovery, Planning, Test, Implementation, Review (PR comment)' yes

pr_comments=()
issue_comments=()
check_world C1 "$five_missing" no
issue_comments=('<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason=" " -->')
check_world 'C2 (blank reason)' "$five_missing" no
issue_comments=("> $record")
check_world 'C2 (quoted)' "$five_missing" no
issue_comments=("$record")
pr_comments=("$discovery" "$planning" "$test_stage" "$implementation" "$review")
check_world C3 "" no

if [ "$_test_failures" -eq 0 ]; then
  echo "S1042 — A1–A5 and C1–C3 passed in both bundles, including the A4 and C2 variants."
fi

missing="$(python3 -I "$facts" "$changelog" codex 2>&1)" \
  || { fail "S1042 — the Codex part of the v0.13.0 adopter paragraph cannot be read: $missing"; missing=""; }
if [ -n "$missing" ]; then
  fail "S1042 — the v0.13.0 note on the Codex --hooks refresh fails these facts: $(printf '%s' "$missing" | tr '\n' ' ')"
fi

# The classifier itself: wordings that must pass and wordings that must not.
controls="$(python3 -I "$facts" controls codex 2>&1)" || fail "S1042 — the classifier controls went the wrong way: $controls"

test_done
