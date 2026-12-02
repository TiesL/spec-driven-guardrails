#!/usr/bin/env bash
# S851 — a pending marker passes only the commit-time mode (the --allow-pending argument, never an environment value). Covers: F13, F32, F38
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
script="$TEST_REPO_ROOT/check-traceability.sh"
project="$SANDBOX/project"
mkdir -p "$project"
printf '### F1 — pending\n**Covered by:** pending (#695)\n' > "$project/PRD.md"
printf '### S1 — other\n**Covers:** F2\n' > "$project/TEST-SCENARIOS.md"
# F2 is intentionally absent only after the covered variant below; the first
# fixture uses a real F2 so the pending marker is the sole relaxed condition.
sed -i.bak '1i\
### F2 — covered\
' "$project/PRD.md"
rm "$project/PRD.md.bak"
probe() { local label="$1" want="$2"; shift 2; PROBE_OUT="$("$@" 2>&1)"; local rc=$?; if [ "$want" = pass ]; then [ "$rc" -eq 0 ] || fail "$label: expected pass, got $rc: $PROBE_OUT"; else [ "$rc" -ne 0 ] || fail "$label: expected failure"; fi; }
probe uncovered-commit pass env -u CI "$script" --allow-pending "$project"; out="$PROBE_OUT"
assert_contains 'S851/uncovered warning ID' F1 "$out"
assert_contains 'S851/uncovered warning issue' '#695' "$out"
assert_contains 'S851/uncovered warning label' warning "$out"
for mode in strict ci; do
  if [ "$mode" = ci ]; then probe uncovered-ci-c fail env CI=true "$script" --allow-pending "$project"; else probe uncovered-strict-d fail env -u CI TRACEABILITY_ALLOW_PENDING=1 "$script" "$project"; fi; out="$PROBE_OUT"
  assert_contains "S851/(c-script,d) $mode marker" '#695' "$out"
  assert_contains "S851/$mode uncovered" 'F1 has no scenario' "$out"
done
printf '### S1 — covers F1\n**Covers:** F1, F2\n' > "$project/TEST-SCENARIOS.md"
probe covered-commit pass env -u CI "$script" --allow-pending "$project"; out="$PROBE_OUT"
assert_contains 'S851/covered warning' 'delete the marker' "$out"
for mode in strict ci; do
  if [ "$mode" = ci ]; then probe covered-ci-c fail env CI=true "$script" --allow-pending "$project"; else probe covered-strict-d fail env -u CI TRACEABILITY_ALLOW_PENDING=1 "$script" "$project"; fi; out="$PROBE_OUT"
  assert_contains "S851/(c-script,d) $mode covered marker" '#695' "$out"
done
# Seam (e): argument hygiene. A mistyped or misplaced option is a usage error (exit 2) that names it.
for args in "--allow-pendng|$project|--allow-pendng" "$project|--x|--x"; do
  IFS='|' read -r a1 a2 opt <<<"$args"
  out="$(env -u CI "$script" "$a1" "$a2" 2>&1)"; rc=$?
  [ "$rc" -eq 2 ] || fail "S851/(e) '$a1 $a2': expected exit 2, got $rc: $out"
  assert_contains "S851/(e) '$a1 $a2' names the option" "$opt" "$out"
done
test_done
