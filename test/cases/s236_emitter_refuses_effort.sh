#!/usr/bin/env bash
# S236 — model-record-emit.sh refuses `--effort` as an unknown argument, and no
# live text offers it.
# Covers: F39, F40
#
# Issue #424 (V3 of the #411 redesign; A33 as amended by A33a) let the flag be
# ignored for one release. #1023 (A132 D3) removes it: it falls into the
# existing unknown-argument refusal (exit 2, one stderr line with the usage
# line, nothing on stdout), and as another flag's value it is an ordinary value.
# Seam: the wrapper's stdout, stderr and exit status, run under LC_ALL=C and a
# UTF-8 locale; the text of the live files (not the historical records
# CHANGELOG, ARCHITECTURE, PRD and TEST-SCENARIOS); and the gate as the
# end-to-end reader of an emitted line next to a legacy-effort one.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

emit="$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh"
if [ ! -x "$emit" ]; then
  fail "S236 — skills/pre-merge-review/model-record-emit.sh is missing or not executable"
  test_done
fi
command -v jq >/dev/null 2>&1 || { fail "S236 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rf_gate_setup
rf_out=""
rf_status=0 # set by rf_gate
: "$rf_status"

avail="$(locale -a 2>/dev/null)"
utf8=""
for cand in en_US.UTF-8 nl_NL.UTF-8 C.UTF-8 en_US.utf8 C.utf8; do
  if grep -qix "$cand" <<<"$avail"; then utf8="$cand"; break; fi
done
locales="C"
[ -z "$utf8" ] || locales="C $utf8"

# run <locale> <emit path> args...: sets out, err, rc
run() {
  local loc="$1" path="$2"
  shift 2
  out="$(LC_ALL="$loc" LANG="$loc" "$path" "$@" 2>"$SANDBOX/err")"
  rc=$?
  err="$(cat "$SANDBOX/err")"
}

# The one refusal line (the existing unknown-argument text plus the usage line).
usage='usage: model-record-emit.sh --role <Role> [--stage <Stage>] --model <id> [--launch-effort <label>] [--floor-basis <sentence>]'
printf '%s\n' "model-record-emit: unknown argument '--effort'. $usage" >"$SANDBOX/refusal"

# refused <label> <locale> args...: exit 2, empty stdout, exactly the refusal line
refused() {
  local label="$1" loc="$2"
  shift 2
  run "$loc" "$emit" "$@"
  [ "$rc" -eq 2 ] || fail "S236 refuse/$label [$loc] — expected exit 2, got $rc (stdout: '$out')"
  [ -z "$out" ] || fail "S236 refuse/$label [$loc] — nothing on stdout, got: '$out'"
  cmp -s "$SANDBOX/refusal" "$SANDBOX/err" \
    || fail "S236 refuse/$label [$loc] — stderr must be exactly the unknown-argument line with the usage line, got: '$err'"
}

# accepted <label> <locale> <expected line> args...: exit 0, that line, silent stderr
accepted() {
  local label="$1" loc="$2" want="$3"
  shift 3
  run "$loc" "$emit" "$@"
  [ "$rc" -eq 0 ] && [ "$out" = "$want" ] && [ ! -s "$SANDBOX/err" ] \
    || fail "S236 accept/$label [$loc] — expected exit 0, '$want' and empty stderr; got rc=$rc out='$out' err='$err'"
}

fbline='<!-- model-record: stage=Review model="m" floor-basis="stronger model" -->'
for loc in $locales; do
  for ef in high low medium unknown Low max session-default 1 ''; do
    refused "value '$ef'" "$loc" --stage Implementation --model m --effort "$ef"
  done
  # the position does not matter: every slot among the other flags, six orders
  for order in "S M F" "S F M" "M S F" "M F S" "F S M" "F M S"; do
    for slot in 0 1 2 3; do
      set --
      n=0
      [ "$slot" -ne 0 ] || set -- --effort high
      for k in $order; do
        case "$k" in
          S) set -- "$@" --stage Review ;;
          M) set -- "$@" --model m ;;
          F) set -- "$@" --floor-basis 'stronger model' ;;
        esac
        n=$((n + 1))
        [ "$n" -ne "$slot" ] || set -- "$@" --effort high
      done
      refused "order '$order' slot $slot" "$loc" "$@"
    done
  done
  refused "trailing flag with no value" "$loc" --stage Planning --model m --effort
  refused "next to --launch-effort" "$loc" --stage Planning --model m --launch-effort low --effort max
  refused "with --role" "$loc" --role Developer --model m --effort high

  # without the flag nothing changes and stderr is empty
  accepted "no flag" "$loc" '<!-- model-record: stage=Planning model="m" -->' --stage Planning --model m
  accepted "no flag, Review" "$loc" "$fbline" --stage Review --model m --floor-basis 'stronger model'

  # --effort as another flag's value gets no special treatment (#1023 AC2): the
  # same outcome as any other value that starts with `--` and is not a flag
  accepted "model value" "$loc" '<!-- model-record: stage=Planning model="--effort" -->' --stage Planning --model --effort
  accepted "floor-basis value" "$loc" '<!-- model-record: stage=Review model="m" floor-basis="--effort" -->' \
    --stage Review --model m --floor-basis --effort
  accepted "control, another --value" "$loc" '<!-- model-record: stage=Planning model="--bogus" -->' --stage Planning --model --bogus
  run "$loc" "$emit" --stage --effort --model m
  [ "$rc" -eq 2 ] && [ -z "$out" ] || fail "S236 [$loc] — '--effort' as a stage value is an invalid stage, not accepted: rc=$rc out='$out'"
  grep -q 'unknown argument\|needs a value\|is one of this command' "$SANDBOX/err" \
    && fail "S236 [$loc] — '--effort' as a stage value must be judged as a stage, not as a flag: '$err'"
done

# no live text offers the flag (#1023 AC5): the emitter's text holds no `--effort`
# (`--launch-effort` does not contain it), and no line that names the emitter also
# names `--effort`, outside the historical records
offers() { # <root>: one line per offending place
  local root="$1" f wrapper="skills/pre-merge-review/model-record-emit.sh"
  grep -nF -e '--effort' "$root/$wrapper" | sed 's/^/emitter:/'
  while IFS= read -r f; do
    awk -v f="${f#"$root"/}" 'index($0, "--effort") && (tolower($0) ~ /emitter|model-record-emit/) { print f ":" NR ": " $0 }' "$f"
  done < <(find -L "$root/README.md" "$root/WORKFLOW.md" "$root/AGENTS.md" "$root/docs" "$root/skills" \
    "$root/templates" "$root/adapters" "$root/policy" -type f -name '*.md' 2>/dev/null)
}
found="$(offers "$TEST_REPO_ROOT")"
[ -z "$found" ] || fail "S236 AC5 — live text still offers or describes --effort for the emitter: $(printf '%s' "$found" | tr '\n' ';' | cut -c1-600)"
# control: a planted offer in a scratch tree is reported
plant="$SANDBOX/plant"
mkdir -p "$plant/skills/pre-merge-review" "$plant/docs"
printf '%s\n' '#!/bin/sh' >"$plant/skills/pre-merge-review/model-record-emit.sh"
printf '%s\n' 'Run model-record-emit.sh --model m; it ignores --effort.' >"$plant/docs/a.md"
[ -n "$(offers "$plant")" ] || fail "S236 AC5/control — a planted offer is not reported"

# the gate reads an emitter line next to a legacy one: no finding either way
rm -f "${FAKE_GH_DATA:?}"/*.json
json_pr "$FAKE_GH_DATA/pr-246.json" "Fix #239: x" "Closes #239"
json_comments "$FAKE_GH_DATA/reviews-246.json"
json_comments "$FAKE_GH_DATA/comments-239.json" "$("$emit" --stage Discovery --model m 2>/dev/null)"
json_comments "$FAKE_GH_DATA/comments-246.json" "$("$emit" --stage Planning --model m 2>/dev/null)" "$("$emit" --stage Test --model m 2>/dev/null)" \
  '<!-- model-record: stage=Implementation model="m" effort="high" -->' \
  "$("$emit" --stage Review --model m --floor-basis 'same model, nothing else' 2>/dev/null)"
rf_out="$(cd "$RF_PLAIN" && PATH="$RF_BIN:$PATH" "$TEST_REPO_ROOT/skills/pre-merge-review/model-record-gate.sh" 246 2>/dev/null)"
# #735: the Review/Implementation pair check is S976's; this arm asks whether the gate READS the lines (no near-miss, no absence, no missing floor-basis)
rf_out="$(printf '%s\n' "$rf_out" | grep -v '^model-record: stage=Review floor not ' || true)"
[ -z "$(printf '%s' "$rf_out" | tr -d '[:space:]')" ] || fail "S236 gate — emitter lines beside a legacy-effort line must give no reader finding, got: '$rf_out'"

test_done
