#!/usr/bin/env bash
# S1080 — link 1 reports an empty Covers: field or an unreadable spec file (#916 AC1, AC4)
# Covers: F13

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

script="$TEST_REPO_ROOT/templates/check-traceability.sh"
sandbox_create
trap sandbox_destroy EXIT
project="$SANDBOX/project"
mkdir -p "$project"

run() {
  out="$("$script" "$project" 2>"$SANDBOX/stderr")"
  rc=$?
  err="$(cat "$SANDBOX/stderr")"
}

printf '### F1 — requirement\n' > "$project/PRD.md"
for spaces in '' '   '; do
  field="**Covers:**$spaces"
  printf '%s\n' '### S1 — scenario' '**Covers:** F1' "$field" > "$project/TEST-SCENARIOS.md"
  run
  [ "$rc" -eq 1 ] && [ -z "$out" ] \
    || fail "S1080 — empty Covers: with ${#spaces} trailing spaces gave exit $rc, stdout [$out]; expected exit 1 without success"
  expected="traceability: TEST-SCENARIOS.md:3: '$field' is a Covers: field with nothing after the label — a Covers: field is one line of comma-separated IDs, with at least one ID after the label"
  [ "$err" = "$expected" ] || fail "S1080 — empty Covers: with ${#spaces} trailing spaces lacked its file, line and text diagnostic: [$err]"
done

for placeholder in '<F1>' '<F<n>>'; do
  printf '%s\n' '### S1 — scaffold example' "**Covers:** $placeholder" > "$project/TEST-SCENARIOS.md"
  run
  [ "$rc" -eq 0 ] || fail "S1080 — placeholder $placeholder gave exit $rc: $err"
  case "$err" in *'Covers: field with nothing'*) fail "S1080 — placeholder $placeholder counted as empty" ;; esac
done

cp "$TEST_REPO_ROOT/PRD.md" "$TEST_REPO_ROOT/TEST-SCENARIOS.md" "$project/"
run
[ "$rc" -eq 0 ] && [ "$out" = 'traceability: ok' ] && [ -z "$err" ] \
  || fail "S1080 — readable control gave exit $rc, stdout [$out], stderr [$err]"

# Fail the selected read with an existing regular file, even as root.
# All other awk invocations delegate to the runner's awk.
export REAL_AWK
REAL_AWK="$(command -v awk)"
mkdir "$SANDBOX/bin"
cat > "$SANDBOX/bin/awk" <<'AWK'
#!/usr/bin/env bash
input=""
for input; do :; done
case " ${UNREADABLE_SPECS:-} " in
  *" ${input##*/} "*)
    printf 'awk: cannot read %s\n' "$input" >&2
    exit 2
    ;;
esac
exec "$REAL_AWK" "$@"
AWK
chmod +x "$SANDBOX/bin/awk"

for unreadable in 'PRD.md' 'TEST-SCENARIOS.md' 'PRD.md TEST-SCENARIOS.md'; do
  UNREADABLE_SPECS="$unreadable" PATH="$SANDBOX/bin:$PATH" run
  [ "$rc" -eq 1 ] && [ -z "$out" ] \
    || fail "S1080 — unreadable $unreadable gave exit $rc, stdout [$out]; expected exit 1 without success"
  expected=""
  for file in PRD.md TEST-SCENARIOS.md; do
    case " $unreadable " in
      *" $file "*)
        expected="${expected}${expected:+$'\n'}awk: cannot read $project/$file
traceability: $file could not be read in $project"
        ;;
    esac
  done
  if [ "$err" != "$expected" ]; then
    fail "S1080 — unreadable $unreadable did not produce only the awk and read-failure diagnostics"
    printf '%s\n' "$err" >&2
  fi
done

if [ "$(id -u)" -ne 0 ]; then
  chmod 000 "$project/PRD.md"
  run
  chmod 600 "$project/PRD.md"
  [ "$rc" -eq 1 ] && [ -z "$out" ] \
    || fail "S1080 — mode-000 PRD.md gave exit $rc, stdout [$out]; expected exit 1 without success"
  [ "$(sed -n '/^traceability: /p' <<<"$err")" = "traceability: PRD.md could not be read in $project" ] \
    || fail "S1080 — mode-000 PRD.md gave the wrong traceability diagnostic: $err"
  awk_err="$(sed '/^traceability: /d' <<<"$err")"
  assert_contains "S1080 — real awk read failure remains on stderr" "$project/PRD.md" "$awk_err"
fi

mv "$project/TEST-SCENARIOS.md" "$SANDBOX/readable-scenarios"
UNREADABLE_SPECS=PRD.md PATH="$SANDBOX/bin:$PATH" run
[ "$rc" -eq 1 ] && [ -z "$out" ] && [ "$err" = "traceability: TEST-SCENARIOS.md is missing in $project" ] \
  || fail "S1080 — a missing file did not stop the run before reading the other file: exit $rc, stdout [$out], stderr [$err]"

test_done "S1080"
