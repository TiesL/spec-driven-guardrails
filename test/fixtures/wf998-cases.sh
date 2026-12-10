# shellcheck shell=bash
# Shared by test/cases/s1062 and s1063 (#998): source after test/lib.sh and sandbox_create.
# Seam: step 3 and step 4 of "Wrapping up" in the four copies, through test/fixtures/wf998.py.
# The text of both steps before #998 is recorded in test/fixtures/wf998-step3-base.txt and
# wf998-step4-base.txt, each with the SHA-256 below, so no command reads a commit. To
# re-record after a later item edits step 3 or 4 on purpose: write the new line (with its
# trailing newline) to the file, run `sha256sum` (or `shasum -a 256`) on it, and replace
# the value here in QA's own commit.

# shellcheck disable=SC2034  # WF998_FILES is read by the cases that source this file
WF998="$TEST_REPO_ROOT/test/fixtures/wf998.py"
WF998_FILES="policy/WORKFLOW.md WORKFLOW.md adapters/codex/AGENTS.md AGENTS.md"
WF998_STEP3_SHA256=aec5b280f163ed5c2ed58b7f30ef5cf63abd2112363fb93862d6a5982dfa5981
WF998_STEP4_SHA256=71d5460cecda631b60d17cbf94e2cddc91046ac35acb3232cd1dbbc81d4858b5
# The sentence the maintainer accepted exactly as written (R8, #800 comment 7580678559).
WF998_SENTENCE_SHA256=db9315cac66d8450d647720e3d2b728a22a7b12f78c7fb5291ace70ab19da990

wf998() { PYTHONDONTWRITEBYTECODE=1 python3 -I "$WF998" "$@"; }
wf998_sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d' ' -f1; }

# wf998_recorded ID: the recorded base texts and the sentence match their SHA-256, so a
# control built from them proves something.
wf998_recorded() {
  [ "$(wf998_sha256 < "$TEST_REPO_ROOT/test/fixtures/wf998-step3-base.txt")" = "$WF998_STEP3_SHA256" ] \
    || fail "$1 — the recorded step 3 base text differs from its SHA-256"
  [ "$(wf998_sha256 < "$TEST_REPO_ROOT/test/fixtures/wf998-step4-base.txt")" = "$WF998_STEP4_SHA256" ] \
    || fail "$1 — the recorded step 4 base text differs from its SHA-256"
  [ "$(printf '%s' "$(wf998 sentence)" | wf998_sha256)" = "$WF998_SENTENCE_SHA256" ] \
    || fail "$1 — the sentence in test/fixtures/wf998.py differs from the accepted wording's SHA-256"
}

# wf998_good ID: writes $SANDBOX/good.md, the policy file with the recorded base step 3 plus
# the sentence in place and the recorded step 4 (the positive control; it does not depend on
# whether the real files have the sentence yet).
wf998_good() {
  wf998 put "$TEST_REPO_ROOT/policy/WORKFLOW.md" "$SANDBOX/good.md" || fail "$1 — the control file could not be built"
}

# wf998_mut ID NAME [IN]: writes $SANDBOX/m.NAME from IN (default good.md) with the named
# mutation. A mutation that applies to nothing stops fabricating a pass: it fails the case.
wf998_mut() {
  wf998 mutate "${3:-$SANDBOX/good.md}" "$SANDBOX/m.$2" "$2" 2>"$SANDBOX/m.err" \
    || { fail "$1/$2 — the mutation did not apply: $(cat "$SANDBOX/m.err")"; return 1; }
  cmp -s "${3:-$SANDBOX/good.md}" "$SANDBOX/m.$2" && { fail "$1/$2 — the mutation left the file unchanged"; return 1; }
  return 0
}
