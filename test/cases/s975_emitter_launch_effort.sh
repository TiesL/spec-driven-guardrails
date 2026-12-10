#!/usr/bin/env bash
# S975 — `model-record-emit.sh --launch-effort <label>` records the launch effort as an optional `launch-effort` attribute, refuses anything but a table label, and leaves `--effort` ignored.
# Covers: F87
#
# Issue #735 AC2 (A95, Effort: Carrier; A33). Seam: the wrapper's stdout, stderr and exit status, read back through the one reader (lib/model-record.sh
# rec_scan and rec_field). The attribute's position in the line is NOT pinned (only the reader's view of it): the record grammar is unchanged and
# `_REC_ATTR` admits it. S236 keeps owning `--effort` (read and ignored, one stderr line) and S204 the refusal matrix of the other flags; this file only adds what
# the new flag does. The labels are the table's Effort labels (A95): max, xhigh, high, medium, low, non-reasoning.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT
emit="$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh"
lib="$TEST_REPO_ROOT/lib/model-record.sh"
[ -x "$emit" ] || { fail "S975 — model-record-emit.sh is missing or not executable"; test_done; }
# shellcheck source=../../lib/model-record.sh disable=SC1091
. "$lib"

out="" err="" rc=0
run() {
  out="$(LC_ALL=C "$emit" "$@" 2>"$SANDBOX/err")"
  rc=$?
  err="$(cat "$SANDBOX/err")"
}
field() { rec_field "$out" "$1"; }

# --- every table label is accepted and read back by the reader ---------------------
for label in max xhigh high medium low non-reasoning; do
  for stage_args in "--role Developer" "--role QA" "--role Reviewer --floor-basis 'stronger'"; do
    # shellcheck disable=SC2086,SC2294
    eval run $stage_args --model claude-opus-5-5 --launch-effort "$label"
    [ "$rc" -eq 0 ] || { fail "S975 label '$label' ($stage_args) — expected exit 0, got $rc: $err"; continue; }
    [ ! -s "$SANDBOX/err" ] || fail "S975 label '$label' ($stage_args) — stderr must be empty, got: '$err'"
    [ "$(printf '%s\n' "$out" | grep -c .)" -eq 1 ] || fail "S975 label '$label' — exactly one line, got: '$out'"
    rows="$(rec_scan model-record "$out")"
    case "$rows" in
      "1"$'\t'ok$'\t'*) : ;;
      *) fail "S975 label '$label' ($stage_args) — the reader must read one ok row, got: '$rows' for '$out'" ;;
    esac
    [ "$(field launch-effort)" = "$label" ] || fail "S975 label '$label' ($stage_args) — rec_field launch-effort must be '$label', got '$(field launch-effort)' in: $out"
    [ "$(field model)" = claude-opus-5-5 ] || fail "S975 label '$label' — the model is unchanged, got '$(field model)'"
    [ -z "$(field effort)" ] || fail "S975 label '$label' — no legacy effort attribute is written, got '$(field effort)'"
  done
done
run --role Reviewer --model m --floor-basis 'one sentence, kept' --launch-effort xhigh
[ "$(field floor-basis)" = 'one sentence, kept' ] || fail "S975 — a Review line keeps its floor-basis next to launch-effort, got: $out"

# --- without the flag nothing is written ---------------------------------------------
run --role Developer --model m
[ "$rc" -eq 0 ] && [ ! -s "$SANDBOX/err" ] && [ -z "$(field launch-effort)" ] && [ "$out" = '<!-- model-record: stage=Implementation model="m" -->' ] \
  || fail "S975 — without --launch-effort the line has no launch-effort attribute and is unchanged, got rc=$rc: $out"

# --- the flag may stand anywhere among the others --------------------------------------
want="$(LC_ALL=C "$emit" --role Reviewer --model m --floor-basis fb --launch-effort high 2>/dev/null)"
for order in "A B C" "A C B" "B A C" "B C A" "C A B" "C B A"; do
  set --
  for slot in $order; do
    case "$slot" in
      A) set -- "$@" --role Reviewer --model m ;;
      B) set -- "$@" --floor-basis fb ;;
      C) set -- "$@" --launch-effort high ;;
    esac
  done
  run "$@"
  [ "$rc" -eq 0 ] && [ "$(rec_field "$out" launch-effort)" = high ] && [ "$(rec_field "$out" floor-basis)" = fb ] && [ "$(rec_field "$out" model)" = m ] \
    || fail "S975 order '$order' — rc=$rc out='$out' err='$err'"
  [ "$out" = "$want" ] || fail "S975 order '$order' — the line must not depend on the flag order: '$want' against '$out'"
done

# --- refused: anything that is not a table label, with no marker -------------------------
for bad in unknown session-default HIGH High Max xxhigh "very high" "high " " high" 1 "non reasoning" "high\"" "<high>" auto default ""; do
  run --role Developer --model m --launch-effort "$bad"
  [ "$rc" -eq 2 ] || fail "S975 refuse '$bad' — expected exit 2, got $rc (out='$out')"
  [ -z "$out" ] || fail "S975 refuse '$bad' — nothing on stdout, got: '$out'"
  [ -n "$err" ] || fail "S975 refuse '$bad' — a reason on stderr"
done
run --role Developer --model m --launch-effort
[ "$rc" -eq 2 ] && [ -z "$out" ] || fail "S975 — --launch-effort without a value is refused, rc=$rc out='$out'"
run --role Developer --model m --launch-effort --floor-basis
[ "$rc" -eq 2 ] && [ -z "$out" ] || fail "S975 — a value that is another flag name is refused, rc=$rc out='$out'"
run --role Developer --model m --launch-effort high --floor-basis 'x'
[ "$rc" -eq 2 ] && [ -z "$out" ] || fail "S975 — a floor-basis on a non-Review stage is still refused with --launch-effort, rc=$rc out='$out'"
run --role Reviewer --model m --launch-effort high
[ "$rc" -eq 2 ] && [ -z "$out" ] || fail "S975 — a Review without a floor-basis is still refused with --launch-effort, rc=$rc out='$out'"

# --- the legacy flag stays ignored: it never becomes a launch effort ----------------------
run --role Developer --model m --effort max
[ "$rc" -eq 0 ] && [ "$out" = '<!-- model-record: stage=Implementation model="m" -->' ] \
  || fail "S975 — --effort alone must not write any effort, rc=$rc out='$out'"
printf '%s\n' 'model-record-emit: --effort is ignored. Use --launch-effort for dispatcher-supplied effort.' >"$SANDBOX/warn"
cmp -s "$SANDBOX/warn" "$SANDBOX/err" || fail "S975/#953 — --effort alone must warn exactly once and point to --launch-effort, got: '$err'"
run --role Developer --model m --effort max --launch-effort low
[ "$rc" -eq 0 ] && [ "$(field launch-effort)" = low ] && [[ "$out" != *' effort='* ]] \
  || fail "S975 — --effort max with --launch-effort low writes low only, rc=$rc out='$out'"
cmp -s "$SANDBOX/warn" "$SANDBOX/err" || fail "S975/#953 — both flags must give the same one warning, got: '$err'"

legacy_header="$(awk '/^[^#[:space:]]/{exit} /^# .*--effort/{legacy=1} legacy && /^#[[:space:]]*$/{exit} legacy{print}' "$emit")"
if ! grep -qi 'ignor' <<<"$legacy_header" ||
   ! grep -qF -- '--launch-effort' <<<"$legacy_header" ||
   ! grep -qiE 'dispatch(er)?[- ](suppl|set)' <<<"$legacy_header"; then
  fail "S975/#953 — the legacy flag header must say --effort is ignored and point to --launch-effort for dispatcher-supplied effort"
fi

# --- the usage text names the new flag ----------------------------------------------------
run
[ "$rc" -eq 2 ] && grep -qF -- '--launch-effort' <<<"$err" || fail "S975 — the usage text must name --launch-effort, got rc=$rc: '$err'"

test_done
