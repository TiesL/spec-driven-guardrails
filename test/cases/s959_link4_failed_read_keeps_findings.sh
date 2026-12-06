#!/usr/bin/env bash
# S959 — a failed comment read never hides a link-4 finding: the finding stays, a warning names the issue and the cause, and the exit stays 0 (#759 AC7)
# Covers: F29
#
# Seam: issue-structure-gate.sh <pr> with the recording fake gh failing the
# comments call (HTTP 403), and a sandbox copy of the gate with no lib/
# beside it (the record reader missing). In both, #100's comments hold a
# valid not-a-work-item record that a working read would honour.
# Falsifiers: reading a failure as "marked" (the skip line), reading it as
# "no record" silently (no warning), turning the failure into exit 1, a gate
# that dies on a missing reader.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/issue-structure-759-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/issue-structure-759-helpers.sh"

script="$TEST_REPO_ROOT/skills/pre-merge-review/issue-structure-gate.sh"
[ -x "$script" ] || { fail "S959 — issue-structure-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S959 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
export ISG_DATA="$SANDBOX/isg"
ISG_BIN="$(isg_fake_gh "$ISG_DATA")"

isg_pr 246 "Closes #100" ""
isg_issue 100 "" "No structure."
isg_comments 100 "$(isg_posted not-a-work-item)"

findings_stay() { # label
  case "$isg_out" in *"$(isg_no_ac 100)"*) : ;; *) fail "S959/$1 — AC-heading finding is missing: $isg_out" ;; esac
  case "$isg_out" in *"$(isg_no_covers 100)"*) : ;; *) fail "S959/$1 — Covers finding is missing: $isg_out" ;; esac
  case "$isg_out" in *"$(isg_skip_line 100)"*) fail "S959/$1 — a failed read was taken for a marker: $isg_out" ;; esac
  [ "$isg_rc" -eq 0 ] || fail "S959/$1 — exit $isg_rc, expected 0 (a failed read never blocks)"
}

# 1. The comments call fails.
ISG_COMMENTS_FAIL=1 isg_run "$script" 246
findings_stay gh-fails
want="warning: issue-structure-gate couldn't read issue #100's comments (no network or no access), so a not-a-work-item record can't apply; link 4 is still reported."
case "$isg_err" in *"$want"*) : ;; *) fail "S959/1 — stderr lacks the warning line; got: $isg_err" ;; esac
case "$isg_out" in *warning*) fail "S959/1 — the warning went to stdout: $isg_out" ;; esac

# 2. The record reader is missing: a sandbox copy of the gate with no lib/ next to it.
copy="$SANDBOX/copy/skills/pre-merge-review"
mkdir -p "$copy"
cp "$script" "$copy/issue-structure-gate.sh"
chmod +x "$copy/issue-structure-gate.sh"
isg_run "$copy/issue-structure-gate.sh" 246
findings_stay no-lib
case "$isg_err" in *"couldn't read issue #100's comments (record reader not found)"*) : ;; *) fail "S959/2 — stderr does not name the missing record reader; got: $isg_err" ;; esac

# 3. A failure on one issue does not hide another's finding or mark it: #101 reads fine and is marked.
isg_pr 246 "Closes #100 and closes #101" ""
isg_issue 101 "" "No structure either."
isg_comments 101 "$(isg_posted not-a-work-item)"
rm -f "$ISG_DATA/comments-100.json"   # #100's comments call now answers 404
isg_run "$script" 246
findings_stay one-unreadable
case "$isg_out" in *"$(isg_skip_line 101)"*) : ;; *) fail "S959/3 — #101 (readable, marked) lost its skip line: $isg_out" ;; esac
case "$isg_err" in *"couldn't read issue #100's comments"*) : ;; *) fail "S959/3 — no warning for the unreadable #100: $isg_err" ;; esac

test_done
