#!/usr/bin/env bash
# S985 — the strict-and-different Review arms catch both ways back to the old predicate: `>=` restored, or the identity check dropped, each turns them red.
# Covers: F88
#
# Issue #699 AC1, AC7 (A97 addendum 6, sections 1 and 11: "Mutation controls: the `-ge` predicate restored (an equal-score pair passes) and the identity
# check removed (a same-model higher-score pair passes) must each turn the new arms red"). Seam: S974's arms (`sd_predicate_arms`, test/fixtures/model-score-helpers.sh)
# run through `ms_compare` of a Module FILE (MS_MODULE_FILE), and the model-record gate run from a sandbox clone whose lib/model-scores.sh is that file.
# The mutants are written here, not edited from the candidate's text: each is the real Module with `ms_compare` redefined after it (same interface,
# same lookups, same gap handling), so the mutation does not depend on how the Developer words the predicate.
#   M-ge:    the identity check first, then pass on `>=` (equal scores on two models pass).
#   M-noid:  no identity check, pass on `>` (the same table model at a higher score passes).
#   M-735:   the Module of the base commit 416d35d (the #735 predicate: `>=`, no identity check), read from the tracked snapshot
#            test/fixtures/model-scores-735-base.sh (the release squash makes 416d35d unreachable; S412's snapshot precedent, 6a37dc1).
# The control is the real Module: it breaks no arm, and the gate prints the #699 findings. Each mutant must break the arm that names its condition.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

command -v jq >/dev/null 2>&1 || { fail "S985 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
ms_write_fixtures "$SANDBOX/fx"
mod="$TEST_REPO_ROOT/$MS_MODULE_REL"
[ -r "$mod" ] || { fail "S985 — $MS_MODULE_REL does not exist"; test_done; }

# mutant <file> <identity: yes|no> <test operator: -ge|-gt>: the real Module, then ms_compare redefined.
mutant() {
  {
    cat "$mod"
    sed -e "s/@IDENTITY@/$2/" -e "s/@OP@/$3/" <<'EOF'

# S985 mutant: ms_compare redefined after the real Module (test only).
ms_compare() {
  local a r as rs am rm
  a="$(ms_lookup "$1" "$2" "$3" "$4" author)"
  r="$(ms_lookup "$1" "$2" "$5" "$6" candidate)"
  case "$a" in ok$'\t'*) : ;; *) printf 'gap\nImplementation %s: mutant gap\n' "$3"; return 0 ;; esac
  case "$r" in ok$'\t'*) : ;; *) printf 'gap\nReview %s: mutant gap\n' "$5"; return 0 ;; esac
  as="${a##*$'\t'}"; rs="${r##*$'\t'}"
  am="${a#ok$'\t'}"; am="${am%%$'\t'*}"; rm="${r#ok$'\t'}"; rm="${rm%%$'\t'*}"
  if [ @IDENTITY@ = yes ] && [ "$am" = "$rm" ]; then
    printf 'fail\nReview %s against Implementation %s: same model\n' "$5" "$3"
  elif [ "$rs" @OP@ "$as" ]; then
    printf 'pass\nReview %s against Implementation %s: score higher, different model\n' "$5" "$3"
  else
    printf 'fail\nReview %s against Implementation %s: score not higher\n' "$5" "$3"
  fi
  return 0
}
EOF
  } >"$1"
}
mutant "$SANDBOX/m-ge.sh" yes -ge
mutant "$SANDBOX/m-noid.sh" no -gt
mutant "$SANDBOX/m-ident.sh" yes -gt   # the mutant scaffolding itself, with the #699 rule: must break nothing
# M-735: the snapshot's blob (everything after its 5-line header) is the #735 Module; its SHA-256 is checked, so no commit has to be reachable.
snap="$TEST_REPO_ROOT/test/fixtures/model-scores-735-base.sh"
snap_sha256=ac9f47b429536b015a5bd98327002de74e27d6669e1c73378684e574738a18dc # sha256 of 416d35d:lib/model-scores.sh
sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d' ' -f1; }
if [ -r "$snap" ] && [ "$(tail -n +6 "$snap" | sha256_of)" = "$snap_sha256" ]; then
  tail -n +6 "$snap" >"$SANDBOX/m-735.sh"
else
  fail "S985 — the tracked snapshot of the #735 Module (test/fixtures/model-scores-735-base.sh) is missing or differs from the recorded SHA-256"
fi

# broken <module file>: runs S974's arms against it and prints each broken arm, one per line.
broken() {
  BROKEN=""
  sd_bad() { BROKEN="$BROKEN$1"$'\n'; }
  MS_MODULE_FILE="$1" sd_predicate_arms
  unset -f sd_bad
  printf '%s' "$BROKEN"
}
must_break() { # <label> <module file> <arm label prefix>
  local out
  out="$(broken "$2")"
  grep -qF -- "$3" <<<"$out" || fail "S985 $1 — the mutant must break the arm '$3'; it broke: ${out:-nothing}"
}

# --- the control: the real Module and the scaffolding break no arm -------------
out="$(broken "$mod")"
[ -z "$out" ] || fail "S985 control — the real Module must pass every strict-and-different arm (S974), broken: $out"
out="$(broken "$SANDBOX/m-ident.sh")"
[ -z "$out" ] || fail "S985 control — the mutant scaffolding with the #699 rule must break no arm (else a mutant's red proves nothing), broken: $out"

# --- `>=` restored: equal scores on two models pass ----------------------------
must_break "M-ge (>= restored)" "$SANDBOX/m-ge.sh" "equal scores on two models"
# --- the identity check dropped: the same model at a higher score passes -------
must_break "M-noid (identity dropped)" "$SANDBOX/m-noid.sh" "same model at a higher effort and a higher score"
must_break "M-noid (identity dropped)" "$SANDBOX/m-noid.sh" "two runtime ids mapped to one table model, higher score"
# --- the #735 Module: both ----------------------------------------------------
must_break "M-735 (the base predicate)" "$SANDBOX/m-735.sh" "equal scores on two models"
must_break "M-735 (the base predicate)" "$SANDBOX/m-735.sh" "same model at a higher effort and a higher score"

# --- the same mutants through the gate (S976's arms) -----------------------------
rf_gate_setup
rf_out=""
rf_status=0 # set by rf_gate
FB='floor-basis="stronger model, the diff is a mechanical rename"'
lm() { printf '<!-- model-record: stage=%s model="%s" launch-effort="%s"%s -->' "$1" "$2" "$3" "${4:+ $4}"; }
gate_pair() { # <clone> <impl-id> <impl-effort> <review-id> <review-effort>
  rf_data "$(lm Implementation "$2" "$3")" "$(lm Review "$4" "$5" "$FB")"
  rf_gate "$RF_PLAIN" "$1/skills/pre-merge-review/model-record-gate.sh"
}
real="$(ms_clone s985-real)"
gate_pair "$real" alpha-1 high gamma-1 high
grep -qE 'floor not met: .*: score not higher$' <<<"$rf_out" || fail "S985 gate control — equal scores on two models: 'score not higher', got: '$rf_out'"
gate_pair "$real" alpha-1 low alpha-1 max
grep -qE 'floor not met: .*: same model$' <<<"$rf_out" || fail "S985 gate control — the same model at a higher score: 'same model', got: '$rf_out'"
for m in ge noid 735; do
  c="$(ms_clone "s985-$m")"
  cp "$SANDBOX/m-$m.sh" "$c/$MS_MODULE_REL"
  gate_pair "$c" alpha-1 high gamma-1 high; eq="$rf_out"
  gate_pair "$c" alpha-1 low alpha-1 max; same="$rf_out"
  case "$m" in
    ge) [ -z "$eq" ] || fail "S985 gate M-ge — with >= restored the equal-score pair must pass silently (so S976's arm turns red), got: '$eq'" ;;
    noid) [ -z "$same" ] || fail "S985 gate M-noid — without the identity check the same-model pair must pass silently (so S976's arm turns red), got: '$same'" ;;
    735) [ -z "$eq" ] && [ -z "$same" ] || fail "S985 gate M-735 — the #735 predicate passes both pairs silently, got: '$eq' / '$same'" ;;
  esac
done

test_done
