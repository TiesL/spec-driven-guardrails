#!/usr/bin/env bash
# test/fixtures/bundle-pair-helpers.sh — world for the Review-pair arms of S400 and
# S407 (A97 addendum 5, #735). Source after test/lib.sh, pipeline-371-helpers.sh and
# model-score-helpers.sh, and after sandbox_create. Not a test case.
#
# A bundled gate copy is run directly on PR 246 of a REST fake: the Review pair never
# changes a guard exit code, so it is observed in the gate's output, not at the guard.
# Every id and score is visibly fake (model-score-helpers.sh: Fixture Lo, Fixture Hi).
#
# Bash 3.2-compatible: no declare -A, no mapfile.

# bundle_pair_world <implementation-model> <review-model>: PR 246 ('Fix #239') with an
# ok record for each of the five stages. Implementation has no launch-effort (an author
# counts at its model's highest row); Review has launch-effort="high". Exports
# FAKE_GH_DATA and PAIR_FAKEBIN for the fixture.
bundle_pair_world() {
  local data="$SANDBOX/pair-data"
  mkdir -p "$data"
  FAKE_GH_DATA="$data"
  jq -n '{title:"Fix #239",body:"",created_at:"2026-09-01T00:00:00Z",updated_at:"2026-12-01T00:00:00Z"}' >"$data/pr-246.json"
  json_comments "$data/comments-239.json" \
    '<!-- model-record: stage=Discovery model="'"$1"'" -->'
  json_comments "$data/comments-246.json" \
    '<!-- model-record: stage=Planning model="'"$1"'" -->' \
    '<!-- model-record: stage=Test model="'"$1"'" -->' \
    '<!-- model-record: stage=Implementation model="'"$1"'" -->'
  json_comments "$data/reviews-246.json" \
    '<!-- model-record: stage=Review model="'"$2"'" launch-effort="high" floor-basis="a fixture basis" -->'
  PAIR_FAKEBIN="$(fake_gh_rest "$data")"
  export FAKE_GH_DATA PAIR_FAKEBIN
}

# bundle_pair_fixture_policy: the visibly fake table and mapping as files that S400's
# fixture copies into its sandbox clone: PAIR_TABLE and PAIR_MAPPING.
bundle_pair_fixture_policy() {
  PAIR_TABLE="$SANDBOX/pair-table.md"
  PAIR_MAPPING="$SANDBOX/pair-ids.tsv"
  ms_legacy_table >"$PAIR_TABLE"
  ms_legacy_mapping >"$PAIR_MAPPING"
  export PAIR_TABLE PAIR_MAPPING
}
