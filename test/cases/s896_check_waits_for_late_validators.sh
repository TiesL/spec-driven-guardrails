#!/usr/bin/env bash
# S896 — check collects a delayed, failing traceability and scenario-sync validator before its verdict, strict and at commit time, as the pre-#854 check does.
# Covers: F13, F32, F38
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/check-differential-854.sh"
sandbox_create; trap sandbox_destroy EXIT
diff_setup || test_done

# Delayed adapters in both trees. Each records start and finish in
# $CHECK_DIFF_STATE; the traceability one fails strict and passes with a
# warning under --allow-pending, the sync one always fails late.
add_slow_validators() {
  local t="$1"
  cat > "$t/check-traceability.sh" <<'SH'
#!/usr/bin/env bash
: > "$CHECK_DIFF_STATE/traceability.started"
sleep 3
if [ "${1:-}" = "--allow-pending" ]; then
  echo "traceability: warning S896 late traceability warning, args: $*"
  status=0
else
  echo "S896 late traceability failure, args: $*"
  status=4
fi
: > "$CHECK_DIFF_STATE/traceability.finished"
exit "$status"
SH
  cp "$t/check-traceability.sh" "$t/templates/check-traceability.sh"
  cat > "$t/check-scenario-file-sync.sh" <<'SH'
#!/usr/bin/env bash
: > "$CHECK_DIFF_STATE/sync.started"
sleep 5
echo "S896 late scenario-sync failure, args: $*"
echo "S896 late scenario-sync stderr" >&2
: > "$CHECK_DIFF_STATE/sync.finished"
exit 3
SH
  chmod 755 "$t/check-traceability.sh" "$t/templates/check-traceability.sh" "$t/check-scenario-file-sync.sh"
}
diff_edit add_slow_validators

state='sync.finished sync.started traceability.finished traceability.started '
diff_run 'S896 strict' strict 1 \
  'S896 late traceability failure, args: <tree>' \
  'S896 late scenario-sync failure, args: <tree>' \
  'S896 late scenario-sync stderr' \
  'check: 2 error(s) found.'
[ "$(tr '\n' ' ' < "$SANDBOX/run-cand.state")" = "$state" ] \
  || fail "S896 strict — candidate exited before its validators finished: [$(tr '\n' ' ' < "$SANDBOX/run-cand.state")]"
diff_run 'S896 check-commit' commit 1 \
  'traceability: warning S896 late traceability warning, args: --allow-pending <tree>' \
  'S896 late scenario-sync failure, args: <tree>' \
  'check: 1 error(s) found.'
[ "$(tr '\n' ' ' < "$SANDBOX/run-cand.state")" = "$state" ] \
  || fail "S896 check-commit — candidate exited before its validators finished: [$(tr '\n' ' ' < "$SANDBOX/run-cand.state")]"
test_done
