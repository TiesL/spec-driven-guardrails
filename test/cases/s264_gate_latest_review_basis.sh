#!/usr/bin/env bash
# S264 — gate_latest_review_basis; #427, independent CLI assertions (A31a/A34a/A37).
# Covers: F27, F38, F39, F40, F88
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/gate-v2-helpers.sh"

for basis in '' ' floor-basis=""' ' floor-basis="   "' ' same-model-exception="legacy"'; do
 for impl in present absent; do
  v2_base
  [ "$impl" = present ] || v2_comments comments-246.json "$(mr Planning)" "$(mr Test)"
  v2_times reviews-246.json "$late" "<!-- model-record: stage=Review model=\"m\"$basis -->" "$early" "$(mr Review)"; v2_run
  count 'has no floor-basis' 1
 done
done
# Regression: literal shell-looking data is harmless. #735 (D2-ii): the Review marker
# carries launch-effort="high", as every passing-pair arm does; a legacy effort next to
# it still changes nothing. #699 (F88): Implementation is `sonnet` (Fixture Lo), so a
# Review on `opus` (Fixture Hi) is clean, and a Review on `sonnet` is exactly one
# `floor not met: ... same model` finding, whatever the legacy effort says.
for effort in 'effort="low"' '' 'effort=""' 'effort="odd"'; do
 for model in sonnet opus; do
  v2_base; v2_comments reviews-246.json "<!-- model-record: stage=Review model=\"$model\" launch-effort=\"high\" $effort floor-basis=\"same model -- \`code\` \$(touch /never-run) model=\" -->"; v2_run
  if [ "$model" = opus ]; then
   clean
  else
   count 'floor not met' 1
   [ "$(printf '%s\n' "$v2_out" | grep -c .)" = 1 ] || fail "S264 — a same-model Review gives exactly one line: $v2_out"
   case "$v2_out" in *": same model") : ;; *) fail "S264 — a Review on Implementation's model is 'same model' (#699): $v2_out" ;; esac
  fi
  [ ! -e /never-run ] || fail "S264 — shell-looking floor-basis data ran"
 done
done

test_done
