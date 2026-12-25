#!/usr/bin/env bash
# S752 — The docs state what the Module does and does not do, item for item, and the launch example runs as written (#716; AC11, AC7 docs half, AC2 example)
# Covers: F75, F91
#
# Seam: docs/model-routing.md read through test/fixtures/role-process-docs.py
# (one sentence must hold all terms of a statement, S709's rule), the rows
# between `process-profiles` markers compared with the profile file, and the
# first fenced `role-process.sh launch` command run against the stub child.
# Deletion controls: a synthetic baseline page passes every statement, and
# deleting each statement paragraph in turn must report exactly that statement;
# a profile block with a row dropped must not match. A61's single-definition
# strings are guarded by S700 and S709 unchanged. Red on this head: the docs
# have none of these statements.
# Amendment #1069 (AC5; F91; A69 addendum 5): four more statements, each in one sentence and
# each with its baseline paragraph and deletion control: the Claude child gets
# `--setting-sources project` and loads only the project's settings; user-level deny rules and
# hooks no longer apply; the user's `CLAUDE.md` and rules do not reach the child, so the brief
# carries what the role must follow; the version requirement. Two pre-#1069 statements must be
# gone ("user's and the project's settings", "no settings source is cut off"), with controls.
# Amendment #1069 (AC5, AC3; A69 addendum 6, Review round 1 finding inherited-user-env): three more
# statements, each one sentence with its baseline paragraph and deletion control: a variable named
# under `env` in the user's or `.claude/settings.local.json` file is removed from a Claude role
# child's environment even when the launching session holds it (`user-env-removed`); what to do
# with such a value (`user-env-belongs`, see Amendment #1154); a
# malformed source fails the run closed (`user-env-fail-closed`).
# Amendment #1154 (AC4; F91 item 3): `user-env-belongs` is one sentence with all three points: remove
# the name from `env` in the user settings file and `.claude/settings.local.json`; set it in the
# environment that starts `role-process.sh` (for example in the shell profile); do not add it to an
# adopted project's `.claude/settings.json`, a git-ignored link into the shared checkout. The two old
# wordings that named that file as a destination are stale statements. Controls: a page lacking any
# point or the reason, naming the file without forbidding it, or holding the old sentence is reported.
# Amendment #1076 (F94, F95; D179, A119 E10 seam 2; AC7): eleven more statements, each one sentence with
# its baseline paragraph and deletion control, in this order: `base-merge-allowed` (Developer and QA may
# run `git fetch origin`, `git merge origin/main` and `git merge origin/release/*`),
# `base-merge-deny-row` (the `deny` row `git merge * *` removes a second argument or an option),
# `base-merge-refused` (`git pull`, a bare fetch, a refspec fetch, `--abort`, `FETCH_HEAD` and the refs
# `origin/wip/*`, `origin/feature/*` and `origin/fix/*` stay refused), `shasum-qa-only`,
# `base-merge-chained-variants` (chained commands and whitespace or expansion variants carry the same
# exposure as the existing wildcard rows), `base-merge-integration-branch` (no static row can know the
# integration branch, the brief names it under OR47, a launcher-resolved row is a follow-up),
# and five Codex statements of A119 E6: `codex-no-live-base-merge` (no network; its `origin` is the invoking
# clone), `codex-origin-main-local` (its `origin/main` is the invoking clone's local `main` at launch, only
# as fresh as its last update), `codex-origin-release-local-branch` (`origin/release/<epic>` exists only if
# the invoking clone has a local branch of that name), `codex-can-merge-local-branches` (P7) and
# `codex-rows-unchanged`. "Prevents accidents, not a security boundary" stays (`not-a-security-boundary`).
# The block-equals-profile check is unchanged and follows the TSV, so it is red until the Developer
# mirrors the nine rows into the docs.
# Amendment #1129 (AC6; F75; A122 addendum 1; Decision 193): eight more statements, each with its
# baseline paragraph and deletion control: the Claude Reviewer may call `security-review`;
# `code-review` needs no row; a Codex Reviewer gets neither; a project skill shadows the built-in one
# and gains its `Bash`; outward commands are not denied then; nothing blocks the billed
# `code-review ultra`; reviews cost more tokens; a stopgap, with #748. `CHANGELOG.md` holds one
# #1129 bullet that names the widening.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init

DOCS="$TEST_REPO_ROOT/docs/model-routing.md"
DF="$TEST_REPO_ROOT/test/fixtures/role-process-docs.py"
BASE="$TEST_REPO_ROOT/test/fixtures/role-process-docs-baseline.md"
TSV="$TEST_REPO_ROOT/skills/role-contracts/process-profiles.tsv"
[ -f "$DOCS" ] || { fail "S752/docs-exist — docs/model-routing.md does not exist"; test_done; }

# --- the statements ------------------------------------------------------------------------------------------------------------
miss="$(python3 -I "$DF" missing "$DOCS")"
for label in $miss; do
  fail "S752/statement-$label — no sentence of docs/model-routing.md makes the '$label' statement"
done
grep -q 'model_provider="openai"' "$DOCS" || fail "S752/codex-direct-flag — the docs never write model_provider=\"openai\""
# #1069 (F91, AC5; A69 addendum 5): the pre-#1069 statements that a Claude role child merges the user's
# settings and that no settings source is cut off are gone
for label in $(python3 -I "$DF" stale "$DOCS"); do
  fail "S752/stale-$label — docs/model-routing.md still makes the outdated '$label' statement"
done

# preserved: the old sections stay
grep -qx '## Who is routed' "$DOCS" || fail "S752/keeps-who-is-routed — the 'Who is routed' section is gone"
grep -qx '## Hand-off to #640 and #513' "$DOCS" || fail "S752/keeps-hand-off — the 'Hand-off' section is gone"
grep -q 'route-child.sh" claude -- claude -p' "$DOCS" || fail "S752/keeps-raw-wrapper-example — the raw wrapper example is gone"

# --- deletion controls on the synthetic baseline ---------------------------------------------------------------------------------
[ -z "$(python3 -I "$DF" missing "$BASE")" ] || fail "S752/control-baseline-passes — the synthetic baseline fails its own checker: $(python3 -I "$DF" missing "$BASE" | tr '\n' ' ')"
labels="verbs launch-effort run-directory-local metered-uncut no-savings-claim orchestrator-not-told codex-orchestrator-direct codex-input-export codex-launcher codex-launcher-doc codex-fresh-clone codex-clone-untrusted codex-fetch-ref codex-orchestrator-pushes-and-removes codex-drift codex-role-commits codex-never-resumed codex-orchestrator-limit not-a-security-boundary settings-allow-merged children-run-scripts dontask-explicit-edit-write setting-sources-project user-deny-hooks-dropped user-rules-in-brief setting-sources-version user-env-removed user-env-belongs user-env-fail-closed base-merge-allowed base-merge-deny-row base-merge-refused shasum-qa-only base-merge-chained-variants base-merge-integration-branch codex-no-live-base-merge codex-origin-main-local codex-origin-release-local-branch codex-can-merge-local-branches codex-rows-unchanged reviewer-security-review-grant reviewer-code-review-no-row codex-reviewer-no-skills skill-shadowing shadowing-outward-not-denied ultra-not-blocked skill-cost reviewer-skills-stopgap"
k=0
for label in $labels; do
  k=$((k + 1))
  python3 -I - "$BASE" "$RP/mutant.md" "$k" <<'PY'
import sys
paras = open(sys.argv[1], encoding="utf-8").read().split("\n\n")
k = int(sys.argv[3]) + 1          # paragraph 0 is the title, 1 the intro
del paras[k]
open(sys.argv[2], "w", encoding="utf-8").write("\n\n".join(paras))
PY
  miss="$(python3 -I "$DF" missing "$RP/mutant.md")" && grep -qx "$label" <<<"$miss" || fail "S752/control-delete-$label — deleting the '$label' paragraph is not reported"
done

# stale-statement controls: the baseline has none; each stale sentence appended to it is reported
[ -z "$(python3 -I "$DF" stale "$BASE")" ] || fail "S752/control-baseline-not-stale — the synthetic baseline holds a stale statement: $(python3 -I "$DF" stale "$BASE" | tr '\n' ' ')"
for pair in "user-settings-merged|Claude merges the allow rules of the user's and the project's settings files with these items." \
            "no-source-cut-off|Because no settings source is cut off, the project's hooks still run in every Claude child." \
            "user-env-old-destination|Such a variable belongs in the shell profile or in the \`env\` of the project's \`.claude/settings.json\` instead." \
            "user-env-old-destination-short|Such a value belongs in the shell profile or the project's \`.claude/settings.json\` instead."; do
  { cat "$BASE"; printf '\n%s\n' "${pair#*|}"; } >"$RP/stale.md"
  grep -qx "${pair%%|*}" <<<"$(python3 -I "$DF" stale "$RP/stale.md")" || fail "S752/control-stale-${pair%%|*} — the appended stale sentence is not reported"
done

# #1154 (AC4): each wrong form of the `user-env-belongs` paragraph, put in the baseline's place of the
# correct one, is reported as exactly that statement.
belongs_control() { # <kind> <replacement paragraph>
  python3 -I - "$BASE" "$RP/belongs.md" "$2" <<'PY' || { fail "S752/control-belongs-$1 — the baseline paragraph to replace is not there once"; return; }
import sys
paras = open(sys.argv[1], encoding="utf-8").read().split("\n\n")
hits = [i for i, p in enumerate(paras) if p.startswith("To give a role such a value")]
if len(hits) != 1:
    sys.exit(1)
paras[hits[0]] = sys.argv[3]
open(sys.argv[2], "w", encoding="utf-8").write("\n\n".join(paras))
PY
  [ "$(python3 -I "$DF" missing "$RP/belongs.md")" = user-env-belongs ] || fail "S752/control-belongs-$1 — the wrong paragraph is not reported as user-env-belongs alone"
}
# shellcheck disable=SC2016 # literal backticks
{
  p_start='To give a role such a value, '
  p_remove='remove its name from `env` in the user settings file and `.claude/settings.local.json`, '
  p_set='set it in the environment that starts `role-process.sh` (for example in the shell profile), '
  p_forbid='and do not add it to an adopted project'\''s `.claude/settings.json`'
  p_reason=', which is a git-ignored link into the shared checkout.'
  belongs_control no-removal "$p_start$p_set$p_forbid$p_reason"
  belongs_control no-launch-environment "$p_start$p_remove$p_forbid$p_reason"
  belongs_control no-prohibition "$p_start$p_remove${p_set%, }."
  belongs_control named-not-forbidden "$p_start$p_remove${p_set}and check an adopted project's \`.claude/settings.json\`$p_reason"
  belongs_control named-as-destination "$p_start$p_remove${p_set}or add it to an adopted project's \`.claude/settings.json\`$p_reason"
  belongs_control no-reason "$p_start$p_remove$p_set$p_forbid."
  belongs_control old-sentence 'Such a variable belongs in the shell profile or in the `env` of the project'\''s `.claude/settings.json` instead.'
}

# --- the profile block against the profile file -------------------------------------------------------------------------------
data_rows() { grep -v '^#' "$1" | grep -v '^[[:space:]]*$' | grep -v '^role	'; }
blk="$(python3 -I "$DF" block "$DOCS")"
if [ -f "$TSV" ] && [ -n "$blk" ]; then
  [ "$blk" = "$(data_rows "$TSV")" ] || fail "S752/block-equals-profile — the rows between the process-profiles markers differ from process-profiles.tsv"
else
  fail "S752/block-equals-profile — the docs have no process-profiles block, or the profile file is missing"
fi
python3 -I "$TEST_REPO_ROOT/test/fixtures/role-process-profile.py" expected >"$RP/exp.tsv"
{ echo '<!-- BEGIN process-profiles -->'; echo '```'; cat "$RP/exp.tsv"; echo '```'; echo '<!-- END process-profiles -->'; } >"$RP/block-ok.md"
[ "$(python3 -I "$DF" block "$RP/block-ok.md")" = "$(data_rows "$RP/exp.tsv")" ] || fail "S752/control-block-reader — the block reader does not return the rows of a correct block"
{ echo '<!-- BEGIN process-profiles -->'; echo '```'; sed 1d "$RP/exp.tsv"; echo '```'; echo '<!-- END process-profiles -->'; } >"$RP/block-short.md"
[ "$(python3 -I "$DF" block "$RP/block-short.md")" != "$(data_rows "$RP/exp.tsv")" ] || fail "S752/control-block-short-detected — a block with a dropped row compares equal"
[ "$(grep -c 'BEGIN process-profiles' "$DOCS")" = 1 ] && [ "$(grep -c 'END process-profiles' "$DOCS")" = 1 ] || fail "S752/block-markers-once — the docs do not hold exactly one BEGIN and one END process-profiles marker"

# --- #1129 (AC6): CHANGELOG.md names the widening --------------------------------------------------------------------------------
# One bullet labelled #1129 (not pinned to `## Unreleased`: a release moves it under its version) that
# names the Claude Reviewer and `security-review`.
cl_problem() { # <changelog file>: prints nothing when exactly one #1129 bullet names the widening
  python3 -I - "$1" <<'PY'
import re, sys
bullets, cur = [], None
for line in open(sys.argv[1], encoding="utf-8").read().split("\n"):
    if line.startswith("- "):
        cur = [line]
        bullets.append(cur)
    elif cur is not None and line.startswith("  "):
        cur.append(line)
    else:
        cur = None
mine = [" ".join(" ".join(b).split()) for b in bullets if re.match(r"- [^:]*#1129(?![0-9])", b[0])]
if len(mine) != 1:
    print("%d bullets are labelled #1129, not one" % len(mine))
    sys.exit(0)
for term in ("Claude", "Reviewer", "security-review"):
    if term.lower() not in mine[0].lower():
        print("the #1129 bullet does not name '%s'" % term)
PY
}
d="$(cl_problem "$TEST_REPO_ROOT/CHANGELOG.md")"
[ -z "$d" ] || fail "S752/changelog-names-the-widening — CHANGELOG.md: $d"
# shellcheck disable=SC2016 # literal backticks
printf '# Changelog\n\n## Unreleased\n\n- #1129: The Claude Reviewer profile may\n  call `security-review`.\n' >"$RP/cl-ok.md"
[ -z "$(cl_problem "$RP/cl-ok.md")" ] || fail "S752/control-changelog-ok — a correct bullet is refused: $(cl_problem "$RP/cl-ok.md")"
# shellcheck disable=SC2016 # literal backticks
printf '# Changelog\n\n## Unreleased\n\n- #1128: The Claude Reviewer profile may\n  call `security-review`.\n' >"$RP/cl-none.md"
[ -n "$(cl_problem "$RP/cl-none.md")" ] || fail "S752/control-changelog-no-bullet — a changelog without a #1129 bullet passes"
printf '# Changelog\n\n## Unreleased\n\n- #1129: A profile changed.\n' >"$RP/cl-vague.md"
[ -n "$(cl_problem "$RP/cl-vague.md")" ] || fail "S752/control-changelog-vague — a #1129 bullet that names no widening passes"

# --- the launch example runs as written (stdin from the file, no warning) ---------------------------------------------------------
ex="$(python3 -I "$DF" example "$DOCS")"
if [ -z "$ex" ]; then
  fail "S752/launch-example-exists — no fenced command with 'role-process.sh ... launch' in the docs"
else
  prompt="$(rp_prompt QA)"
  cmd="$(python3 -I - "$ex" "$prompt" "$RP_CLAUDE_MODEL" "issue:$RP_WORK_ITEM" <<'PY'
import re, sys
ex, prompt, model, target = sys.argv[1:5]
ex = re.sub(r"--runtime\s+\S+", "--runtime claude", ex)
ex = re.sub(r"--model\s+\S+", "--model " + model, ex)
ex = re.sub(r"--effort\s+\S+", "--effort high", ex)
ex = re.sub(r"--target\s+\S+", "--target " + target, ex)
ex = re.sub(r"\s+--route-off\s+('[^']*'|\"[^\"]*\"|\S+)", "", ex)
ex = re.sub(r"\S+\s*$", "'" + prompt + "'", ex)
print(ex)
PY
)"
  rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
  (cd "$RP_PROJ" && env -i "${RP_ENV[@]}" /bin/bash -c "$cmd") >"$RP/out" 2>"$RP/err"
  st=$?
  [ "$st" = 0 ] || fail "S752/launch-example-runs — the example exited $st as written: $(cat "$RP/err")"
  run="$(sed -n 's/^run=//p' "$RP/out" | head -n 1)"
  [ -d "$run" ] || fail "S752/launch-example-run-dir — the example printed no run directory"
  rp_until 10 rp_have_claude_call 1 || fail "S752/launch-example-starts-child — the example started no child"
  d="$(rp_stdin_eq QA "$prompt" "$RP/stub/claude.1.stdin" S752/launch-example-stdin)"
  [ -z "$d" ] || fail "$d (the example's child reads the brief then the marker block on stdin, D11)"
  rp_until 20 test -e "$run/exit"
  grep -q 'no stdin data received' "$run/stderr.log" 2>/dev/null && fail "S752/launch-example-no-stdin-warning — the child's log has the stdin warning"
  [ -f "$run/stderr.log" ] || fail "S752/launch-example-stderr-log — no stderr.log to read"
fi

test_done
