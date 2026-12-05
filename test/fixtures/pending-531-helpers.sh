#!/usr/bin/env bash
# test/fixtures/pending-531-helpers.sh — shared setup for the #531 cases
# (S952-S954): a small, frozen workflow directory around a copy of the real
# pending-changes.sh, so the output the cases compare does not move when the
# real CHANGES.md or nfr/ register changes. Sourced after test/lib.sh.

# pc531_workflow: creates $SANDBOX/wf with pending-changes.sh, its lib/ and a
# CHANGES.md of two entries that apply to every project, and echoes the path.
# No nfr/ and no skills/ directory, no git repository: nothing else prints.
pc531_workflow() {
  local wf="$SANDBOX/wf"
  mkdir -p "$wf"
  cp "$TEST_REPO_ROOT/pending-changes.sh" "$wf/pending-changes.sh"
  cp -R "$TEST_REPO_ROOT/lib" "$wf/lib"
  cat > "$wf/CHANGES.md" <<'CHG'
# Adoptable changes

## fixture-answered

- **Question:** Does this project answer the fixture row?
- **Default:** yes
- **Applies if:** always
- **Yes means:** nothing; fixture.
- **Reaches session:** none

## fixture-pending

- **Question:** Does this project answer the second fixture row?
- **Default:** yes
- **Applies if:** always
- **Yes means:** nothing; fixture.
- **Reaches session:** none
CHG
  echo "$wf"
}

# pc531_project <name>: a git project with no remote and one commit on a
# branch other than main, so the on-main notice is not part of the output.
pc531_project() {
  local project
  project="$(fresh_project "$1")"
  git -C "$project" commit -q --allow-empty -m start
  git -C "$project" checkout -q -b wip/1-fixture
  echo "$project"
}
