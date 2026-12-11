#!/usr/bin/env bash
# S1082 — link 1 and both modes of link 2 read the same scenario heading IDs (#916 AC3)
# Covers: F13

set -uo pipefail
export LC_ALL=C
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
link2_state
fakebin="$(fake_gh_link2)"
printf '[]\n' > "$FAKE_LINK2/issues.json"
project="$SANDBOX/project"
mkdir -p "$project"
script="$TEST_REPO_ROOT/templates/check-traceability.sh"
gate="$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh"
scenarios="$project/TEST-SCENARIOS.md"

# Observe link 1's accepted IDs through PRD references to all the fixture
# candidates. The fixture supplies the candidates and the expected IDs.
# The test only parses diagnostics from the command, never the headings.
compare_readers() {
  local label="$1" unclosed_line="$2" id rc out answer json
  (
    IFS=,
    printf '### F1 — requirement\n**Covers:** %s\n' "${candidates[*]}"
  ) > "$project/PRD.md"
  printf '%s\n' "${candidates[@]}" | sort -u > "$SANDBOX/candidates"
  printf '%s\n' "${accepted[@]}" | sort -u > "$SANDBOX/accepted"
  comm -23 "$SANDBOX/candidates" "$SANDBOX/accepted" > "$SANDBOX/rejected"

  out="$("$script" "$project" 2>"$SANDBOX/link1.err")"
  rc=$?
  if [ -s "$SANDBOX/rejected" ]; then
    [ "$rc" -eq 1 ] && [ -z "$out" ] || fail "S1082 [$label] — link 1 should reject the unresolved references, got exit $rc: $out"
  else
    [ "$rc" -eq 0 ] && [ "$out" = 'traceability: ok' ] || fail "S1082 [$label] — all link 1 references should resolve, got exit $rc: $out"
  fi
  {
    if [ -n "$unclosed_line" ]; then
      printf 'traceability: TEST-SCENARIOS.md:%s: a code fence opened here is never closed — no heading after it is read\n' "$unclosed_line"
    fi
    while IFS= read -r id; do
      printf "traceability: PRD.md refers to %s, but that ID doesn't exist in TEST-SCENARIOS.md\n" "$id"
    done < "$SANDBOX/rejected"
  } | sort > "$SANDBOX/link1.expected"
  sort "$SANDBOX/link1.err" > "$SANDBOX/link1.actual"
  assert_ids_equal "S1082 [$label] link 1 diagnostics" "$SANDBOX/link1.expected" "$SANDBOX/link1.actual"
  sed -n "s/^traceability: PRD\.md refers to \([^,]*\), but that ID doesn't exist in TEST-SCENARIOS\.md$/\1/p" \
    "$SANDBOX/link1.err" | sort -u > "$SANDBOX/unresolved"
  comm -23 "$SANDBOX/candidates" "$SANDBOX/unresolved" > "$SANDBOX/link1.ids"

  for answer in no yes; do
    write_adoption "$project/WORKFLOW-ADOPTION.md" traceability-link-2 "$answer"
    : > "$FAKE_LINK2/calls.log"
    PATH="$fakebin:$PATH" "$gate" "$project" >"$SANDBOX/gate.out" 2>"$SANDBOX/gate.err"
    rc=$?
    [ "$rc" -eq 0 ] && [ ! -s "$SANDBOX/gate.err" ] \
      || fail "S1082 [$label] — link 2 ($answer) gave exit $rc: $(cat "$SANDBOX/gate.err")"
    if [ "$answer" = yes ]; then
      json=number,body
      [ "$(head -n 1 "$SANDBOX/gate.out")" = 'link2-unchecked: no PR number, so PR-added IDs are unknown' ] \
        || fail "S1082 [$label] — yes-mode gate did not classify the local scenarios"
      sed '1d' "$SANDBOX/gate.out" > "$SANDBOX/listed"
    else
      json="body --jq .[].body"
      cp "$SANDBOX/gate.out" "$SANDBOX/listed"
    fi
    [ "$(cat "$FAKE_LINK2/calls.log")" = "issue list --state all --limit 500 --json $json" ] \
      || fail "S1082 [$label] — gate did not use the expected $answer-mode issue read"
    sed 's/ is covered by no issue (link 2)$//' "$SANDBOX/listed" | sort -u > "$SANDBOX/gate.ids"
    assert_ids_equal "S1082 [$label] link 2 ($answer) vs link 1" "$SANDBOX/link1.ids" "$SANDBOX/gate.ids"
  done
}

# Ordinary whitespace-delimited headings keep the previous verdict.
printf '%s\n' '### S8 w' '**Covers:** F1' > "$scenarios"
accepted=(S8)
candidates=(S8)
compare_readers ordinary ''

cat > "$scenarios" <<'MARKDOWN'
### S5: x
**Covers:** F1
### S6. y
### S7—z
### S8 w
### S10-hyphen
### S11:nospace
###S12
  ### S13 indented heading
##### OP14a deeper heading
### S15:
### S16.
### S17
### S18.nospace
```example
### S9 fenced heading
```
~~~example
### S19 fenced heading
```
### S20 still tilde-fenced
~~~~
````example
```
### S21 still backtick-fenced
````
    ~~~example
### S22 under an indented fence
    ~~~
```bad`info
### S23 visible after invalid backtick opener
MARKDOWN
accepted=(S5 S6 S7 S8 OP14a S15 S16 S17 S23)
candidates=("${accepted[@]}" S9 S10 S11 S12 S13 S18 S19 S20 S21 S22)
compare_readers 'closed LF' ''

while IFS= read -r line; do printf '%s\r\n' "$line"; done < "$scenarios" > "$SANDBOX/crlf"
cp "$SANDBOX/crlf" "$scenarios"
compare_readers 'closed CRLF' ''

unclosed_line=$(( $(wc -l < "$scenarios") + 1 ))
printf '%s\r\n' '~~~example' '### S24 after an unclosed fence' >> "$scenarios"
candidates+=(S24)
compare_readers 'unclosed CRLF' "$unclosed_line"

test_done "S1082"
