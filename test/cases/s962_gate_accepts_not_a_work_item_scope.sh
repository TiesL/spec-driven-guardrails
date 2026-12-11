#!/usr/bin/env bash
# S962 — model-record-gate.sh accepts not-a-work-item like single-session: no near-miss, no stage records expected, a waiver line naming the scope, in the main path and in --epic-overrides (#759 AC4)
# Covers: F38
#
# Seam: the installed gate run with the project as cwd against the data-driven
# fake gh of fixtures/pipeline-371-helpers.sh (the S183/S377 pattern), and the
# gate's `--epic-overrides` filter on stdin. The oracle for "as single-session
# does" is the gate's own single-session output on the same world, with the
# scope name swapped; S183, S230 and S377 keep pinning that output.
# Falsifiers: a near-miss line for the new scope, a role-played or stage-missing
# finding left, a waiver line naming the wrong scope, a project that has not
# opted in getting output, a scope list the epic filter does not know.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"

gate_script="$TEST_REPO_ROOT/skills/pre-merge-review/model-record-gate.sh"
[ -x "$gate_script" ] || { fail "S962 — model-record-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S962 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_rest "$SANDBOX/ghdata")"
export FAKE_GH_DATA="$SANDBOX/ghdata"
mkdir -p "$FAKE_GH_DATA"
project="$(fresh_project optin)"
write_adoption "$project/WORKFLOW-ADOPTION.md" process-multi-agent-roles yes
outproject="$(fresh_project optout)"
write_adoption "$outproject/WORKFLOW-ADOPTION.md" process-multi-agent-roles no

rec() { printf '<!-- pipeline-override: decided-by="human" scope="%s" reason="adoption setup, not a work item" -->' "$1"; }
all_five="$(mr Discovery)
$(mr Planning)
$(mr Test)
$(mr Implementation)
$(mr Review)"

# world <issue-239-comment>...: PR 246 closes #239; the PR carries the stage markers given by $PR_MARKERS.
world() {
  rm -f "${FAKE_GH_DATA:?}"/*.json
  json_pr "$FAKE_GH_DATA/pr-246.json" "Adopt the workflow" "Closes #239"
  json_comments "$FAKE_GH_DATA/comments-246.json" ${PR_MARKERS:+"$PR_MARKERS"}
  json_comments "$FAKE_GH_DATA/reviews-246.json"
  json_comments "$FAKE_GH_DATA/comments-239.json" "$@"
}
gate() { # project -> $out, $status
  out="$(cd "$1" && PATH="$fakebin:$PATH" "$gate_script" 246 2>/dev/null)"
  status=$?
}
nawi_waiver='model-record: a pipeline-override (scope=not-a-work-item) waived the role-play findings'

# 1. An adoption issue: the record, and no stage record anywhere (OR3: no pipeline).
PR_MARKERS="" world "$(rec not-a-work-item)"
gate "$project"
nawi_out="$out"
[ "$status" -eq 0 ] || fail "S962/1 — gate exit $status"
case "$nawi_out" in *near-miss*) fail "S962/1 — the new scope is reported as a near-miss: $nawi_out" ;; esac
grep -q '^role-played: ' <<<"$nawi_out" && fail "S962/1 — a role-played line is left: $nawi_out"
# the same world with single-session is the oracle: same output, the scope name swapped
PR_MARKERS="" world "$(rec single-session)"
gate "$project"
want="${out//scope=single-session/scope=not-a-work-item}"
[ "$nawi_out" = "$want" ] || fail "S962/1 — not-a-work-item output differs from single-session's with the name swapped.
got:  $nawi_out
want: $want"
case "$out" in *'(scope=single-session) waived'*) : ;; *) fail "S962/1 — the single-session oracle world printed no waiver line (fixture drift): $out" ;; esac
case "$nawi_out" in *"$nawi_waiver"*) : ;; *) fail "S962/1 — the waiver line for not-a-work-item is missing: $nawi_out" ;; esac

# 2. All five markers in one text are waived too (the whole-item class), as single-session waives them.
PR_MARKERS="$all_five" world "$(rec not-a-work-item)"
gate "$project"
grep -q '^role-played: ' <<<"$out" && fail "S962/2 — not-a-work-item left a role-played line: $out"
case "$out" in *near-miss*) fail "S962/2 — near-miss reported: $out" ;; esac
case "$out" in *"$nawi_waiver"*) : ;; *) fail "S962/2 — the waiver line is missing: $out" ;; esac

# 3. Both whole scopes present: one waiver line each, single-session first.
PR_MARKERS="$all_five" world "$(rec not-a-work-item)" "$(rec single-session)"
gate "$project"
lines="$(grep -n 'waived the role-play findings' <<<"$out" | cut -d: -f1 | tr '\n' ' ')"
case "$out" in *'(scope=single-session) waived'*'(scope=not-a-work-item) waived'*) : ;; *) fail "S962/3 — expected the single-session line, then the not-a-work-item line; got: $out" ;; esac
[ "$(grep -c 'waived the role-play findings' <<<"$out")" = 2 ] || fail "S962/3 — expected exactly one line per whole scope; waiver lines at: $lines"

# 4. A record with a blank reason is still a near-miss, and waives nothing.
PR_MARKERS="$all_five" world '<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason=" " -->'
gate "$project"
case "$out" in *near-miss*) : ;; *) fail "S962/4 — a blank reason must still be a near-miss: $out" ;; esac
grep -q '^role-played: ' <<<"$out" || fail "S962/4 — a near-miss waived the role-play finding: $out"

# 5. Not opted in: no output for the same record.
PR_MARKERS="" world "$(rec not-a-work-item)"
gate "$outproject"
case "$out" in *'role-played'*|*"$nawi_waiver"*) fail "S962/5 — a project that has not opted in got role-play output: $out" ;; esac

# 6. The epic path: --epic-overrides prints every scope the lib accepts, the new one included.
eo() { printf '%s\n' "$@" | PATH="$fakebin:$PATH" "$gate_script" --epic-overrides 2>/dev/null; }
got="$(eo "$(rec single-session)" "$(rec not-a-work-item)" "$(rec skip=Test)")"
[ "$got" = "single-session
not-a-work-item
skip=Test" ] || fail "S962/6 — --epic-overrides output differs; got: $got"
got="$(eo "$(rec not-a-work-items)" '<!-- pipeline-override: decided-by="h" scope="not-a-work-item" reason=" " -->' "> $(rec not-a-work-item)")"
[ -z "$got" ] || fail "S962/6 — a near-miss or quoted record was printed by --epic-overrides: $got"

test_done
