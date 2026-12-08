#!/usr/bin/env bash
# S984 — a row change in the real policy/ does not change the result of the gate-v2 cases (#735 AC1, AC2; A97 addendum 5; panel P907-1)
# Covers: F87
#
# Seam: the gate-v2 helper's fixture clone, and S130, S258, S264 and S266 run one
# at a time from a tracked copy of this checkout whose real policy/ rows are gone.
# Observed: the cases' exit status; the control copy's S130 output; byte equality
# of the clone's gate, Module and hook with the real ones.
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/gate-v2-helpers.sh"

# --- The clone holds the real scripts and visibly fake data (conditions A and B).
for f in skills/pre-merge-review/model-record-gate.sh lib/model-scores.sh lib/model-record.sh hooks/git-guardrails; do
  cmp -s "$TEST_REPO_ROOT/$f" "$v2_clone/$f" || fail "S984 — the clone's $f differs from the real one"
done
[ "$v2_gate" = "$v2_clone/skills/pre-merge-review/model-record-gate.sh" ] || fail "S984 — v2_gate is not the clone's gate: $v2_gate"
[ "$v2_hook" = "$v2_clone/hooks/git-guardrails" ] || fail "S984 — v2_hook is not the clone's hook: $v2_hook"
grep -qF 'Fixture Lo' "$v2_clone/policy/MODEL-SCORES.md" || fail "S984 — the clone's table is not visibly fake"
grep -qF 'Fixture Hi' "$v2_clone/policy/MODEL-SCORES.md" || fail "S984 — the clone's table is not visibly fake"
# No row of the real table is in the clone's table (the header and separator are shared layout).
real_rows="$SANDBOX/real-rows"
grep -E '^\| ' "$TEST_REPO_ROOT/policy/MODEL-SCORES.md" | grep -vE '^\| (Provider|---)' >"$real_rows"
[ -s "$real_rows" ] || fail "S984 — found no data row in the real table to compare with"
if grep -qFx -f "$real_rows" "$v2_clone/policy/MODEL-SCORES.md"; then
  fail "S984 — a row of the real table is copied into the clone's table"
fi

# --- Run the four cases from a copy whose real policy rows are gone.
copy="$(sandbox_copy_tracked rowcopy)" || { fail "S984 — tracked copy failed"; test_done; exit 1; }
printf '# Emptied for S984\n\n| Provider | Model | Effort | Score | Read | Index |\n|---|---|---|---|---|---|\n' >"$copy/policy/MODEL-SCORES.md"
printf 'runtime-id\ttable-model\n' >"$copy/policy/model-ids.tsv"
for c in s130_model_record_gate s258_gate_quoted_evidence s264_gate_latest_review_basis s266_gate_bounded_framing; do
  [ -f "$copy/test/cases/$c.sh" ] || { fail "S984 — $c is missing from the copy"; continue; }
  bash "$copy/test/cases/$c.sh" >"$SANDBOX/row-$c.log" 2>&1; st=$?
  [ "$st" = 0 ] || fail "S984 — $c changes with the real policy rows gone (exit $st): $(grep -m2 -E 'FAIL|Error' "$SANDBOX/row-$c.log" | cut -c1-200)"
done

# --- Control: a helper that runs the gate from the copy's own root sees the rows
# are gone, so the change above is one the cases would have felt.
ctl="$(sandbox_copy_tracked rowctl)" || { fail "S984 — control copy failed"; test_done; exit 1; }
cp "$copy/policy/MODEL-SCORES.md" "$ctl/policy/MODEL-SCORES.md"
cp "$copy/policy/model-ids.tsv" "$ctl/policy/model-ids.tsv"
sed -e 's|^v2_gate="\$v2_clone/|v2_gate="$TEST_REPO_ROOT/|' -e 's|^v2_hook="\$v2_clone/|v2_hook="$TEST_REPO_ROOT/|' \
  "$ctl/test/fixtures/gate-v2-helpers.sh" >"$SANDBOX/helper.ctl"
cmp -s "$SANDBOX/helper.ctl" "$ctl/test/fixtures/gate-v2-helpers.sh" && fail "S984 — the control edit changed nothing in the helper"
cp "$SANDBOX/helper.ctl" "$ctl/test/fixtures/gate-v2-helpers.sh"
bash "$ctl/test/cases/s130_model_record_gate.sh" >"$SANDBOX/row-ctl.log" 2>&1; st=$?
[ "$st" != 0 ] || fail "S984 — the control (real gate on emptied real policy/) passed S130: the replaced rows are not seen"
grep -qF 'floor not' "$SANDBOX/row-ctl.log" || fail "S984 — the control failed, but not on a 'floor not' line: $(head -c 300 "$SANDBOX/row-ctl.log")"

test_done
