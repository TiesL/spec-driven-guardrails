#!/usr/bin/env bash
# S961 — pipeline-override.sh writes the not-a-work-item record, and refuses it combined with any other scope in either order (#759 AC5)
# Covers: F38
#
# Seam: the script, run with an injected `gh` (PIPELINE_OVERRIDE_GH, the S376
# pattern): the comment it would post is captured from stdin and read back with
# the gate's own reader. No network. The wording the Architect left open (when
# the scope may be posted) is not pinned here.
# Falsifiers: a different record line, a second record line, a default
# decided-by or reason, a combination that posts, a refusal that posts first,
# a refusal with the wrong exit code, on stdout, or with more than one line.

set -uo pipefail
# shellcheck disable=SC2016
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../../lib/model-record.sh disable=SC1091
. "$TEST_REPO_ROOT/lib/model-record.sh"

SCRIPT="$TEST_REPO_ROOT/pipeline-override.sh"
[ -x "$SCRIPT" ] || { fail "S961 — pipeline-override.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
export STUB_DIR="$SANDBOX/stub"
mkdir -p "$STUB_DIR"
cat > "$STUB_DIR/gh" <<'STUBEOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$STUB_DIR/calls"
cat >> "$STUB_DIR/stdin"
echo "https://github.example.invalid/o/r/issues/42#issuecomment-1"
STUBEOF
chmod +x "$STUB_DIR/gh"

run_po() {
  rm -f "$STUB_DIR/calls" "$STUB_DIR/stdin"
  mkdir -p "$SANDBOX/run"
  PIPELINE_OVERRIDE_GH="$STUB_DIR/gh" "$SCRIPT" "$@" > "$SANDBOX/run/out" 2> "$SANDBOX/run/err"
  po_rc=$?
}
calls() { if [ -f "$STUB_DIR/calls" ]; then wc -l < "$STUB_DIR/calls" | tr -d ' '; else echo 0; fi; }

# 1. AC5: the record, exactly as the maintainer writes it for an adoption PR.
want='<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason="adoption setup, not a work item" -->'
run_po 42 --scope not-a-work-item --decided-by human --reason 'adoption setup, not a work item'
[ "$po_rc" -eq 0 ] || fail "S961/1 — exit $po_rc, expected 0 (stderr: $(head -c 300 "$SANDBOX/run/err"))"
[ "$(cat "$STUB_DIR/calls" 2>/dev/null)" = "issue comment 42 --body-file -" ] \
  || fail "S961/1 — wrong gh call: '$(cat "$STUB_DIR/calls" 2>/dev/null)'"
[ "$(sed -n 1p "$STUB_DIR/stdin" 2>/dev/null)" = "$want" ] \
  || fail "S961/1 — line 1 of the comment is not the record; got: $(sed -n 1p "$STUB_DIR/stdin" 2>/dev/null)"
scan="$(rec_scan pipeline-override "$(cat "$STUB_DIR/stdin")")"
[ "$(printf '%s' "$scan" | awk 'END { print NR }')" = 1 ] && [ "$(printf '%s\n' "$scan" | awk -F'\t' '$2 == "ok"' | awk 'END { print NR }')" = 1 ] \
  || fail "S961/1 — the comment must hold exactly one record, and it must read as ok: $scan"
[ "$(sed -n 2p "$STUB_DIR/stdin")" = "" ] || fail "S961/1 — line 2 must be blank"
case "$(sed -n 3p "$STUB_DIR/stdin")" in '' | '<'*) fail "S961/1 — line 3 must be plain text" ;; esac

# 2. --dry-run prints the same record and posts nothing.
run_po 42 --scope not-a-work-item --decided-by human --reason 'adoption setup, not a work item' --dry-run
[ "$po_rc" -eq 0 ] && [ "$(calls)" = 0 ] || fail "S961/2 — dry-run: exit $po_rc, gh calls $(calls)"
[ "$(sed -n 1p "$SANDBOX/run/out")" = "$want" ] || fail "S961/2 — dry-run body line 1 is not the record: $(sed -n 1p "$SANDBOX/run/out")"

# 3. The scope still needs its decided-by and reason (no default for the new scope).
run_po 42 --scope not-a-work-item --reason 'r'
[ "$po_rc" -eq 2 ] && [ "$(calls)" = 0 ] || fail "S961/3 — no --decided-by: exit $po_rc, calls $(calls), want 2 and 0"
run_po 42 --scope not-a-work-item --decided-by human
[ "$po_rc" -eq 2 ] && [ "$(calls)" = 0 ] || fail "S961/3 — no --reason: exit $po_rc, calls $(calls), want 2 and 0"

# 4. The scope stands alone: refused with every other scope, in both orders.
refuse_combo() { # <label> <scope-a> <scope-b> <the one that must be named>
  run_po 42 --scope "$2" --scope "$3" --decided-by human --reason 'r'
  [ "$po_rc" -eq 2 ] || fail "S961/4-$1 — expected exit 2, got $po_rc"
  [ ! -s "$SANDBOX/run/out" ] || fail "S961/4-$1 — a refusal printed on stdout"
  [ "$(awk 'END { print NR }' "$SANDBOX/run/err")" = 1 ] || fail "S961/4-$1 — expected one stderr line: $(head -c 300 "$SANDBOX/run/err")"
  grep -qF -- '--scope' "$SANDBOX/run/err" || fail "S961/4-$1 — stderr does not name --scope: $(head -c 300 "$SANDBOX/run/err")"
  grep -qF -- "$4" "$SANDBOX/run/err" || fail "S961/4-$1 — stderr does not name $4: $(head -c 300 "$SANDBOX/run/err")"
  [ "$(calls)" = 0 ] || fail "S961/4-$1 — gh was called for a refused combination"
}
for other in single-session skip=Discovery skip=Planning skip=Test skip=Implementation skip=Review; do
  refuse_combo "nawi-$other" not-a-work-item "$other" not-a-work-item
  refuse_combo "$other-nawi" "$other" not-a-work-item not-a-work-item
done
want_line='pipeline-override: --scope not-a-work-item stands alone; do not combine it with another --scope.'
run_po 42 --scope not-a-work-item --scope skip=Test --decided-by human --reason 'r'
[ "$(cat "$SANDBOX/run/err")" = "$want_line" ] || fail "S961/4 — refusal line differs; got: $(cat "$SANDBOX/run/err")"
run_po 42 --scope single-session --scope skip=Test --decided-by human --reason 'r'
[ "$(cat "$SANDBOX/run/err")" = 'pipeline-override: --scope single-session stands alone; do not combine it with another --scope.' ] \
  || fail "S961/4 — the single-session refusal is not the same form; got: $(cat "$SANDBOX/run/err")"
# a repeated scope is still refused (as a repeat), and three scopes never post
run_po 42 --scope not-a-work-item --scope not-a-work-item --decided-by human --reason 'r'
[ "$po_rc" -eq 2 ] && [ "$(calls)" = 0 ] || fail "S961/4 — a repeated not-a-work-item: exit $po_rc, calls $(calls)"
run_po 42 --scope skip=Test --scope not-a-work-item --scope skip=Review --decided-by human --reason 'r'
[ "$po_rc" -eq 2 ] && [ "$(calls)" = 0 ] || fail "S961/4 — three scopes with not-a-work-item: exit $po_rc, calls $(calls)"

# 5. The unknown-scope refusal and --help name the new scope (the list is read, not copied).
run_po 42 --scope bogus --decided-by human --reason 'r'
[ "$po_rc" -eq 2 ] && grep -qF 'not-a-work-item' "$SANDBOX/run/err" || fail "S961/5 — the unknown-scope refusal does not name not-a-work-item: $(cat "$SANDBOX/run/err")"
help="$("$SCRIPT" --help 2>&1)"
case "$help" in *'not-a-work-item'*) : ;; *) fail "S961/5 — --help does not name the scope not-a-work-item" ;; esac

test_done
