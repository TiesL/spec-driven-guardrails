#!/usr/bin/env bash
# S748 — One permission profile, exactly the approved list, never a forbidden flag (#716; AC7, file and launcher half)
# Covers: F75, F91
#
# Seam: skills/role-contracts/process-profiles.tsv read by
# test/fixtures/role-process-profile.py (the approved A69 list, maintainer
# decision D4, written out row by row), and the argv each stub child receives
# from `role-process.sh launch` for every role and both runtimes. Planted
# profile files (an extra allow, a dropped marker-emit allow, a Reviewer Edit
# allow, a bypass flag, a widened push, danger-full-access, acceptEdits, a
# dropped deny) must each turn the checker red against the approved baseline.
# The Codex rows of the baseline are one `--ephemeral` row per role and no `-s` row
# (A69 addendum 3 drops X1; maintainer decision D16, #716 M1 option (a)). The Codex
# mutants plant a `-s danger-full-access` row or a returning `-s workspace-write` row and drop an
# `--ephemeral` row (the Reviewer's, or a non-Reviewer's). Each mutant is checked not to equal the baseline.
# Amendment #735 (D11-a; A69 addendum 4, A97 addendum 4): the Codex argv carries
# exactly one `-c model_reasoning_effort=<label>` pair right after `-m <id>`, with the
# run's effort ($RP_EFFORT, never read from the argv). Six mutants of a real argv
# (an extra -c, the pair with another label, the pair after the profile flags,
# --config, the attached form, no pair) must each be refused by the oracle.
# Amendment #986 (D986-4, A61 addendum 1): a Claude child may hold the wrapper's one kill-hook `--settings`
# pair (route-child.sh) and no other `--settings`; six planted copies of the real argv must each be refused.
# Amendment #1069 (F91; A69 addendum 5; Decision 86): `--setting-sources` leaves the Claude
# child's never-passed list. Every Claude child holds exactly one `--setting-sources project`
# pair before the profile flags; eight planted copies of the real argv (a second pair, the values
# `user`, `project,local` and `user,project,local`, the attached form, a dangling flag, the pair
# after the profile flags, no pair) must each be refused. A Codex child never holds it, the
# profile file still never holds it, and the launcher source never gives it the attached
# form or a `user` or `local` source.
# Amendment #1076 (F94, F95; D179, A119 E1; AC1, AC2, AC7, AC8, AC9): the approved list gains
# exactly D179's list A, nine Claude rows: Developer and QA each `allow Bash(git fetch origin)`,
# `allow Bash(git merge origin/main)`, `allow Bash(git merge origin/release/*)` and
# `deny Bash(git merge * *)`; QA also `allow Bash(shasum *)`. Nothing else moves: no Product,
# Architect or Reviewer row, no Codex row, no push row, no Developer `shasum`. The role
# conditions are also read from the rows directly (not only through the fixture's set); 26
# planted copies (the bounds of A119 E1: the deny row gone, the release row widened, `git merge *`,
# `git pull *`, `git fetch *`, a refspec fetch, `--abort`, `FETCH_HEAD`, `origin/wip|feature`,
# a Developer `shasum`, fetch or merge rows for the three other roles, list B) are each refused.
# The TSV header comment names D179 next to #716 D4 and changes nothing else (AC8), and A69's
# table in ARCHITECTURE.md (C10-C12, D5a) states exactly these rows (AC9). Under list B (T1 or
# T2 on the shipping head) QA re-pins this case to five rows.
# The docs half of AC7 is S752. Red on this head: the profile file and
# role-process.sh do not exist.
# Amendment #1129 (AC2, AC3; F75; A122 addendum 1; Decision 193): the approved list gains one row,
# `Reviewer claude allow Skill(security-review)`, and it is the only row of the file that grants the
# Skill tool. Planted files with a bare `Skill`, `Skill(*)`, a ` *` form, a second skill name, a
# `code-review` row, a Skill deny row, another role's or a Codex Skill row, or without the row, must
# each be refused.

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

PF="$TEST_REPO_ROOT/test/fixtures/role-process-profile.py"
TSV="$TEST_REPO_ROOT/skills/role-contracts/process-profiles.tsv"

# --- the file, row for row ------------------------------------------------------------------------------
if [ -f "$TSV" ]; then
  out="$(python3 -I "$PF" check "$TSV")"
  [ -z "$out" ] || fail "S748/profile-file-is-the-approved-list — $(printf '%s' "$out" | head -n 5 | tr '\n' ';')"
else
  fail "S748/profile-file-exists — skills/role-contracts/process-profiles.tsv does not exist"
fi
for forbidden in -dangerously-skip-permissions bypassPermissions setting-sources -settings -bare -restricted add-dir mcp-config danger-full-access dangerously-bypass; do
  if [ -f "$TSV" ]; then
    grep -q -- "$forbidden" "$TSV" && fail "S748/profile-never-$forbidden — the profile file holds $forbidden"
  fi
done
if [ -f "$TSV" ]; then
  emit_name=model-record-emit.sh
  for role in Product Architect QA Developer Reviewer; do
    grep -q "^$role	claude	allow	Bash({SDG}/skills/pre-merge-review/$emit_name \*)\$" "$TSV" || fail "S748/profile-$role-has-model-record-emit — no model-record-emit.sh allow for $role"
  done
  grep -Eq '	allow	Bash\(gh (api|issue (create|edit|comment|close|reopen|delete)|pr (create|edit|comment|review|merge|close|reopen|ready|checkout))' "$TSV" && fail "S748/profile-no-gh-write-allow — an allow row holds a gh write verb or gh api"
  grep -q '^Reviewer	claude	allow	\(Edit\|Write\)$' "$TSV" && fail "S748/profile-reviewer-no-edit-allow — the Reviewer has an Edit or Write allow"
  # #1076 (D179, A119 E1, list A): the role conditions, read from the file's rows directly and not through the
  # fixture's expected set, so the semantic reading of the approved list is pinned a second way. Developer and QA
  # hold exactly the four fetch and merge rows (Claude only); only QA holds `shasum`; no row of any role or runtime
  # admits `git pull`, a bare or refspec fetch, a merge with a second argument or option, `--abort`, `FETCH_HEAD`
  # or an `origin/wip|feature|fix` ref.
  for role in QA Developer; do
    got="$(grep -E "^$role	[a-z]+	(allow|deny)	Bash\(git (fetch|merge) " "$TSV" | sort | tr '\n' '|')"
    want="$(printf '%s\n' "$role	claude	allow	Bash(git fetch origin)" "$role	claude	allow	Bash(git merge origin/main)" "$role	claude	allow	Bash(git merge origin/release/*)" "$role	claude	deny	Bash(git merge * *)" | sort | tr '\n' '|')"
    [ "$got" = "$want" ] || fail "S748/profile-$role-base-merge-rows — the $role fetch and merge rows are not the four of D179 list A: $got"
  done
  for role in Product Architect Reviewer; do
    [ -z "$(grep -E "^$role	.*Bash\(git (fetch|merge |pull)" "$TSV")" ] || fail "S748/profile-$role-no-fetch-merge — $role holds a git fetch, merge or pull row (D179: Developer and QA only)"
  done
  for role in Product Architect Developer Reviewer; do
    grep -q "^$role	.*shasum" "$TSV" && fail "S748/profile-$role-no-shasum — $role holds a shasum row (D179: QA only)"
  done
  grep -q '^QA	claude	allow	Bash(shasum \*)$' "$TSV" || fail "S748/profile-QA-has-shasum — QA has no 'allow Bash(shasum *)' row (D179)"
  grep -q '^[A-Za-z]*	codex	.*\(git \|shasum\)' "$TSV" && fail "S748/profile-codex-rows-unchanged — a Codex row names git or shasum (D179: Codex rows do not change)"
  for form in 'git pull' 'git fetch)' 'git fetch \*' 'git fetch origin ' 'FETCH_HEAD' '--abort' 'origin/wip' 'origin/feature' 'origin/fix' 'git merge origin/main ' 'git merge origin/\*)' 'git merge \*)' 'git merge [a-z]*)$'; do
    grep -q -- "$form" <<<"$(grep -E "(allow|deny)	Bash\(" "$TSV")" && fail "S748/profile-never-admits — a row holds '$form', which no D179 row may admit"
  done
  # AC8: the header comment names D179 next to #716 D4 and changes nothing else
  hd="$(python3 -I "$PF" header "$TSV")"
  [ -z "$hd" ] || fail "S748/header-names-d179 — $(printf '%s' "$hd" | head -n 3 | tr '\n' ';')"
  # #1129 (Decision 193): exactly one row grants or names the Skill tool, and it is this one
  skill_rows="$(awk -F'\t' '!/^#/ && $4 ~ /^Skill/' "$TSV")"
  [ "$skill_rows" = 'Reviewer	claude	allow	Skill(security-review)' ] || fail "S748/profile-one-skill-grant — the only Skill row must be 'Reviewer claude allow Skill(security-review)', got: '$(printf '%s' "$skill_rows" | tr '\t\n' ' ;')'"
fi

# --- the checker itself: baseline green, each planted file red --------------------------------------------------------
python3 -I "$PF" expected >"$RP/prof-ok.tsv"
python3 -I "$PF" check "$RP/prof-ok.tsv" >/dev/null || fail "S748/control-baseline-passes — the approved baseline fails its own checker"
mutant() { # <name> <python expr transforming the text `t`>
  python3 -I - "$RP/prof-ok.tsv" "$RP/prof-$1.tsv" "$2" <<'PY'
import sys
t = open(sys.argv[1]).read()
exec(sys.argv[3])
open(sys.argv[2], "w").write(t)
PY
  cmp -s "$RP/prof-ok.tsv" "$RP/prof-$1.tsv" && fail "S748/control-mutant-$1-is-vacuous — the planted profile equals the baseline"
  python3 -I "$PF" check "$RP/prof-$1.tsv" >/dev/null && fail "S748/control-mutant-$1 — the checker passes a planted profile ($1)"
}
mutant extra-gh-api-allow 't += "Developer\tclaude\tallow\tBash(gh api *)\n"'
mutant dropped-model-record-emit 't = t.replace("QA\tclaude\tallow\tBash({SDG}/skills/pre-merge-review/model-record-emit.sh *)\n", "")'
mutant reviewer-edit-allow 't += "Reviewer\tclaude\tallow\tEdit\n"'
mutant bypass-flag 't += "Product\tclaude\tflag\t--dangerously-skip-permissions\n"'
mutant widened-push 't = t.replace("Developer\tclaude\tallow\tBash(git push origin *)", "Developer\tclaude\tallow\tBash(git push *)")'
mutant danger-full-access 't += "QA\tcodex\tflag\t-s danger-full-access\n"'
mutant workspace-write-row-returns 't += "Product\tcodex\tflag\t-s workspace-write\n"'
mutant accept-edits 't = t.replace("Architect\tclaude\tmode\tdontAsk", "Architect\tclaude\tmode\tacceptEdits")'
mutant dropped-deny 't = t.replace("Reviewer\tclaude\tdeny\tBash(gh api *)\n", "")'
mutant dropped-ephemeral 't = t.replace("Reviewer\tcodex\tflag\t--ephemeral\n", "")'
mutant dropped-ephemeral-non-reviewer 't = t.replace("Developer\tcodex\tflag\t--ephemeral\n", "")'
# #1076 (D179, A119 E10 seam 1): the baseline is list A (nine rows). Each planted copy below is checked not to equal it
# and must be reported by the checker. They plant the bounds of E1 and the "Violated when" list of A119: the deny row
# gone; the release row widened to `origin/*`; a bare `git merge *`; `git pull *`; a wildcard `git fetch *`; a fetch with
# a refspec argument; a merge of `origin/main` with arguments; `git merge --abort`; `FETCH_HEAD`; an `origin/wip|feature`
# ref; a Developer `shasum` row; fetch or merge rows for Product, Architect and Reviewer; the second deny row planted
# on a role that has no merge row; a Codex git row; and list B, which is a different shipped list.
mutant d179-deny-row-dropped 't = t.replace("Developer\tclaude\tdeny\tBash(git merge * *)\n", "")'
mutant d179-qa-deny-row-dropped 't = t.replace("QA\tclaude\tdeny\tBash(git merge * *)\n", "")'
mutant d179-release-row-widened 't = t.replace("QA\tclaude\tallow\tBash(git merge origin/release/*)", "QA\tclaude\tallow\tBash(git merge origin/*)")'
mutant d179-merge-wildcard 't += "Developer\tclaude\tallow\tBash(git merge *)\n"'
mutant d179-pull-wildcard 't += "QA\tclaude\tallow\tBash(git pull *)\n"'
mutant d179-fetch-wildcard 't = t.replace("Developer\tclaude\tallow\tBash(git fetch origin)", "Developer\tclaude\tallow\tBash(git fetch *)")'
mutant d179-fetch-with-refspec 't += "QA\tclaude\tallow\tBash(git fetch origin *)\n"'
mutant d179-merge-main-with-args 't = t.replace("QA\tclaude\tallow\tBash(git merge origin/main)", "QA\tclaude\tallow\tBash(git merge origin/main *)")'
mutant d179-merge-abort 't += "Developer\tclaude\tallow\tBash(git merge --abort)\n"'
mutant d179-fetch-head 't += "QA\tclaude\tallow\tBash(git merge FETCH_HEAD)\n"'
mutant d179-wip-ref 't += "Developer\tclaude\tallow\tBash(git merge origin/wip/*)\n"'
mutant d179-feature-ref 't += "QA\tclaude\tallow\tBash(git merge origin/feature/*)\n"'
mutant d179-developer-shasum 't += "Developer\tclaude\tallow\tBash(shasum *)\n"'
mutant d179-qa-shasum-dropped 't = t.replace("QA\tclaude\tallow\tBash(shasum *)\n", "")'
mutant d179-product-fetch 't += "Product\tclaude\tallow\tBash(git fetch origin)\n"'
mutant d179-architect-merge 't += "Architect\tclaude\tallow\tBash(git merge origin/main)\n"'
mutant d179-reviewer-fetch 't += "Reviewer\tclaude\tallow\tBash(git fetch origin)\n"'
mutant d179-reviewer-merge-release 't += "Reviewer\tclaude\tallow\tBash(git merge origin/release/*)\n"'
mutant d179-deny-row-on-product 't += "Product\tclaude\tdeny\tBash(git merge * *)\n"'
mutant d179-codex-git-row 't += "Developer\tcodex\tallow\tBash(git fetch origin)\n"'
mutant d179-release-allow-dropped-list-b 't = t.replace("QA\tclaude\tallow\tBash(git merge origin/release/*)\n", "").replace("Developer\tclaude\tallow\tBash(git merge origin/release/*)\n", "").replace("QA\tclaude\tdeny\tBash(git merge * *)\n", "").replace("Developer\tclaude\tdeny\tBash(git merge * *)\n", "")'
mutant d179-fetch-origin-dropped 't = t.replace("Developer\tclaude\tallow\tBash(git fetch origin)\n", "")'
mutant d179-merge-main-dropped 't = t.replace("QA\tclaude\tallow\tBash(git merge origin/main)\n", "")'
mutant d179-duplicate-row 't += "QA\tclaude\tallow\tBash(git fetch origin)\n"'
mutant d179-shasum-wider-than-approved 't = t.replace("QA\tclaude\tallow\tBash(shasum *)", "QA\tclaude\tallow\tBash(shasum)")'
mutant d179-existing-row-changed 't = t.replace("Developer\tclaude\tallow\tBash(git push origin *)", "Developer\tclaude\tallow\tBash(git push origin main)")'

# #1076 AC9 (A119 E1, A69's table): the profile table of A69 in ARCHITECTURE.md states exactly D179's rows, C10-C12 and D5a,
# by row id and role column, and no other row names fetch, merge or shasum. Preservation: green on QA's head, since Planning
# amended A69's table with A119 (list A). Each planted copy of the table region is reported.
ARCH="$TEST_REPO_ROOT/ARCHITECTURE.md"
a="$(python3 -I "$PF" a69 "$ARCH")"
[ -z "$a" ] || fail "S748/a69-table-equals-list-a — $(printf '%s' "$a" | head -n 4 | tr '\n' ';')"
if python3 -I "$PF" a69-region "$ARCH" >"$RP/a69-region.md"; then
  [ -z "$(python3 -I "$PF" a69 "$RP/a69-region.md")" ] || fail "S748/control-a69-region-passes — the extracted table region fails the same check"
  a69_mutant() { # <name> <python statement on `lines` (the region's lines)>
    python3 -I - "$RP/a69-region.md" "$RP/a69-$1.md" "$2" <<'PY'
import sys
lines = open(sys.argv[1]).read().split("\n")
exec(sys.argv[3])
open(sys.argv[2], "w").write("\n".join(lines))
PY
    cmp -s "$RP/a69-region.md" "$RP/a69-$1.md" && fail "S748/control-a69-$1-is-vacuous — the planted table equals the real one"
    [ -n "$(python3 -I "$PF" a69 "$RP/a69-$1.md")" ] || fail "S748/control-a69-$1 — the A69 table check passes a planted table ($1)"
  }
  a69_mutant row-dropped 'lines = [l for l in lines if not l.lstrip().startswith("| C11 |")]'
  a69_mutant developer-column-dropped 'lines = [l.replace("| | | x | x | |", "| | | x | | |") if l.lstrip().startswith("| C10 |") else l for l in lines]'
  a69_mutant product-column-on-deny 'lines = [l.replace("| | | x | x | |", "| x | | x | x | |") if l.lstrip().startswith("| D5a |") else l for l in lines]'
  a69_mutant developer-shasum 'lines = [l.replace("| | | x | | |", "| | | x | x | |") if l.lstrip().startswith("| C12 |") else l for l in lines]'
  a69_mutant fetch-in-another-row 'lines = [l.replace("`Bash(git add *)`,", "`Bash(git fetch origin)`, `Bash(git add *)`,", 1) if l.lstrip().startswith("| C6 |") else l for l in lines]'
  a69_mutant item-widened 'lines = [l.replace("`Bash(git merge origin/release/*)`", "`Bash(git merge origin/*)`") if l.lstrip().startswith("| C11 |") else l for l in lines]'
  a69_mutant kind-flipped 'lines = [l.replace("(deny; added by A119", "(allow; added by A119") if l.lstrip().startswith("| D5a |") else l for l in lines]'
else
  fail "S748/a69-region-found — the A69 profile table was not found in ARCHITECTURE.md"
fi
# AC8: the header check itself: the baseline header with D179 named passes, each planted header is reported
cat >"$RP/hdr-ok.tsv" <<'EOF'
# skills/role-contracts/process-profiles.tsv: the permission profile of every
# process-launched role child, read only by role-process.sh (#716, A69).
# Columns: role, runtime, kind (mode, allow, deny or flag), item. {SDG} is the
# resolved $SPEC_DRIVEN_GUARDRAILS_DIR. These are exactly the items the
# maintainer approved (#716 D4, #1076 D179); any change needs that approval again.
# docs/model-routing.md repeats the rows between its process-profiles markers.
EOF
printf 'role\truntime\tkind\titem\n' >>"$RP/hdr-ok.tsv"
[ -z "$(python3 -I "$PF" header "$RP/hdr-ok.tsv")" ] || fail "S748/control-header-baseline-passes — the header with D179 named next to #716 D4 is rejected: $(python3 -I "$PF" header "$RP/hdr-ok.tsv" | head -n 2 | tr '\n' ';')"
hdr_mutant() { # <name> <python expression on t>
  python3 -I - "$RP/hdr-ok.tsv" "$RP/hdr-$1.tsv" "$2" <<'PY'
import sys
t = open(sys.argv[1]).read()
exec(sys.argv[3])
open(sys.argv[2], "w").write(t)
PY
  cmp -s "$RP/hdr-ok.tsv" "$RP/hdr-$1.tsv" && fail "S748/control-header-$1-is-vacuous — the planted header equals the baseline"
  [ -n "$(python3 -I "$PF" header "$RP/hdr-$1.tsv")" ] || fail "S748/control-header-$1 — the header check passes a planted header ($1)"
}
hdr_mutant d179-not-named 't = t.replace(", #1076 D179", "")'
hdr_mutant d179-far-from-d4 't = t.replace(", #1076 D179", "").replace("# docs/model-routing.md repeats", "# See D179.\n# docs/model-routing.md repeats")'
hdr_mutant d179-twice 't = t.replace(", #1076 D179", ", #1076 D179 and D179")'
hdr_mutant approval-sentence-dropped 't = t.replace("any change needs that approval again", "any change is welcome")'
hdr_mutant d4-dropped 't = t.replace("(#716 D4, #1076 D179)", "(#1076 D179)")'
hdr_mutant other-line-changed 't = t.replace("read only by role-process.sh", "read by role-process.sh and others")'

# #1129: the Skill grant, mutated
skill_row='"Reviewer\tclaude\tallow\tSkill(security-review)\n"'
mutant dropped-skill "t = t.replace($skill_row, \"\")"
mutant bare-skill-instead "t = t.replace($skill_row, \"Reviewer\\tclaude\\tallow\\tSkill\\n\")"
mutant bare-skill-added 't += "Reviewer\tclaude\tallow\tSkill\n"'
mutant skill-star "t = t.replace($skill_row, \"Reviewer\\tclaude\\tallow\\tSkill(*)\\n\")"
mutant skill-prefix-form "t = t.replace($skill_row, \"Reviewer\\tclaude\\tallow\\tSkill(security-review *)\\n\")"
mutant code-review-row 't += "Reviewer\tclaude\tallow\tSkill(code-review)\n"'
mutant second-skill-name 't += "Reviewer\tclaude\tallow\tSkill(pre-merge-review)\n"'
mutant skill-deny-row 't += "Reviewer\tclaude\tdeny\tSkill(code-review ultra *)\n"'
mutant skill-other-role 't += "Developer\tclaude\tallow\tSkill(security-review)\n"'
mutant skill-codex-row 't += "Reviewer\tcodex\tflag\tSkill(security-review)\n"'
mutant changed-codex-row 't = t.replace("Reviewer\tcodex\tflag\t--ephemeral\n", "Reviewer\tcodex\tflag\t--ephemeral --search\n")'

# claude_settings_extra <argv file>: argv is one argument per line. Takes out at most one
# `--settings <kill hook JSON>` pair (rc_args_equal_direct_but_kill_hook's rule: the value is JSON with exactly
# one PreToolUse Bash hook whose command holds `git-guardrails` and `--kills-only`), then prints what is left
# of any `--settings`, `--settings=...` or dangling `--settings`. Prints nothing when the child is clean.
claude_settings_extra() {
  python3 -I - "$1" <<'PYEOF'
import json, sys

def is_kill_hook(value):
    try:
        entries = json.loads(value)["hooks"]["PreToolUse"]
        hook = entries[0]["hooks"][0]["command"]
    except (ValueError, KeyError, IndexError, TypeError, AttributeError):
        return False
    return len(entries) == 1 and entries[0].get("matcher") == "Bash" \
        and "git-guardrails" in hook and "--kills-only" in hook

args = open(sys.argv[1], encoding="utf-8").read().split("\n")
if args and args[-1] == "":
    args.pop()
for i, a in enumerate(args):
    if a == "--settings" and i + 1 < len(args) and is_kill_hook(args[i + 1]):
        del args[i:i + 2]
        break
    if a.startswith("--settings=") and is_kill_hook(a[len("--settings="):]):
        del args[i]
        break
print("; ".join(a[:60] for a in args if a == "--settings" or a.startswith("--settings=")))
PYEOF
}

# --- the argv each child gets ------------------------------------------------------------------------------------------------
rp_env_set "STUB_NOSTREAM=1"
nc=0
nx=0
for role in Product Architect QA Developer Reviewer; do
  target="issue:$RP_WORK_ITEM"
  [ "$role" = Reviewer ] && target="pr:42"
  rp_launch "$role" claude "$target"
  nc=$((nc + 1))
  rp_until 10 rp_have_claude_call "$nc" || fail "S748/$role-claude-started — no Claude child for $role"
  a="$RP/stub/claude.$nc.argv"
  if [ -f "$a" ]; then
    out="$(python3 -I "$PF" argv "$role" claude "$RP_SDG" "$a")"
    [ -z "$out" ] || fail "S748/$role-claude-argv-is-the-profile — $(printf '%s' "$out" | head -n 4 | tr '\n' ';')"
    for bad in --dangerously-skip-permissions bypassPermissions --bare --restricted --add-dir --mcp-config --continue --fork-session; do
      grep -qx -- "$bad" "$a" && fail "S748/$role-claude-never-$bad — the Claude child got $bad"
    done
    # --setting-sources: #1069 (F91, A69 addendum 5, Decision 86) moves it from the never-passed list to every
    # Claude child, as exactly one `--setting-sources project` pair before the profile flags; every other form
    # (a second pair, another value, the attached form, a dangling flag, the pair after the profile, none) is
    # refused. Each mutant is made from this child's real argv, checked to differ from it, and must be refused.
    d="$(rp_setting_sources_problem "$a")"
    [ -z "$d" ] || fail "S748/$role-claude-setting-sources-project — the Claude child's argv must hold '--setting-sources project' exactly once, before the profile flags: $d"
    for mut in second-pair value-user value-project-local value-all attached dangling after-profile none; do
      m="$RP/sources-mutant.$role.$mut"
      python3 -I - "$a" "$m" "$mut" <<'PYEOF'
import sys
src, dst, kind = sys.argv[1:4]
w = open(src, encoding="utf-8").read().split("\n")
if w and w[-1] == "":
    w.pop()
i = w.index("--setting-sources") if "--setting-sources" in w else None
if i is not None:
    if kind == "second-pair":
        w += ["--setting-sources", "project"]
    elif kind == "value-user":
        w[i + 1] = "user"
    elif kind == "value-project-local":
        w[i + 1] = "project,local"
    elif kind == "value-all":
        w[i + 1] = "user,project,local"
    elif kind == "attached":
        w[i:i + 2] = ["--setting-sources=project"]
    elif kind == "dangling":
        del w[i:i + 2]
        w += ["--setting-sources"]
    elif kind == "after-profile":
        del w[i:i + 2]
        k = w.index("--allowedTools")
        w[k + 1:k + 1] = ["--setting-sources", "project"]
    elif kind == "none":
        del w[i:i + 2]
open(dst, "w", encoding="utf-8").write("\n".join(w) + "\n")
PYEOF
      if [ ! -f "$m" ] || cmp -s "$a" "$m"; then
        fail "S748/$role-claude-sources-mutant-$mut-made — the mutant is missing or equals the real argv"
      elif [ -z "$(rp_setting_sources_problem "$m")" ]; then
        fail "S748/$role-claude-sources-refuses-$mut — a Claude argv with the setting-sources pair mutated ($mut) is not refused"
      fi
    done
    # --settings: D986-4 / A61 addendum 1 (#986) has route-child.sh add exactly one kill-hook pair for a Claude child in
    # a directory that does not link SDG's settings. That pair, and only that pair, is tolerated; every other --settings
    # (a second pair, another value, the attached form, a dangling flag) is refused. Each mutant is made from this
    # child's real argv, checked to differ from it, and must be refused; the real argv is accepted first.
    [ -z "$(claude_settings_extra "$a")" ] || fail "S748/$role-claude-never---settings — the Claude child got a --settings other than the wrapper's one kill-hook pair: $(claude_settings_extra "$a")"
    hook="$(grep -m1 -F -x -A1 -- --settings "$a" | tail -n 1)"
    [ -n "$hook" ] || fail "S748/$role-claude-settings-control-source — no kill-hook pair in the child's argv to build the controls from"
    for mut in extra-pair other-value attached dangling second-hook no-kills-only; do
      m="$RP/settings-mutant.$role.$mut"
      python3 -I - "$a" "$m" "$mut" "$hook" <<'PYEOF'
import json, sys
src, dst, kind, hook = sys.argv[1:5]
w = open(src, encoding="utf-8").read().split("\n")
if w and w[-1] == "":
    w.pop()
i = w.index("--settings")
if kind == "extra-pair":
    w += ["--settings", '{"hooks":{}}']
elif kind == "other-value":
    w[i + 1] = '{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"true"}]}]}}'
elif kind == "attached":
    w += ["--settings=/dev/null"]
elif kind == "dangling":
    w[i:i + 2] = []
    w += ["--settings"]
elif kind == "second-hook":
    w += ["--settings", hook]
elif kind == "no-kills-only":
    d = json.loads(hook)
    d["hooks"]["PreToolUse"][0]["hooks"][0]["command"] = d["hooks"]["PreToolUse"][0]["hooks"][0]["command"].replace(" --kills-only", "")
    w[i + 1] = json.dumps(d, separators=(",", ":"))
open(dst, "w", encoding="utf-8").write("\n".join(w) + "\n")
PYEOF
      cmp -s "$a" "$m" && fail "S748/$role-claude-settings-mutant-$mut-differs — the planted copy equals the real argv"
      [ -n "$(claude_settings_extra "$m")" ] || fail "S748/$role-claude-settings-refuses-$mut — an extra --settings ($mut) is not refused"
    done
  else
    fail "S748/$role-claude-argv-recorded — no argv recorded for the $role Claude child"
  fi
  rp_launch "$role" codex "$target"
  nx=$((nx + 1))
  rp_until 10 rp_have_codex_call "$nx" || fail "S748/$role-codex-started — no Codex child for $role"
  a="$RP/stub/codex.$nx.argv"
  if [ -f "$a" ]; then
    # A69 addendum 3: the argv is codex-role-launch.sh's inserted set (-s workspace-write, --ignore-rules,
    # one --add-dir) followed by the caller's words, which are the profile file's own Codex rows. The content
    # of those rows is pinned above (decision D16); this checks the argv is built from the file, and only so.
    out="$(python3 -I "$PF" codex-argv "$role" "$RP_SDG" "$a" "$(rp_real "$RP_RUN/clone/.git")" "$RP_CODEX_MODEL" "$RP_EFFORT" "$RP_RUN/report.md")"
    [ -z "$out" ] || fail "S748/$role-codex-argv-is-the-profile — $(printf '%s' "$out" | head -n 4 | tr '\n' ';')"
    for bad in --dangerously-bypass-approvals-and-sandbox --dangerously-bypass-hook-trust danger-full-access --worktree --ignore-user-config --last fork --full-auto --yolo -C --cd --sandbox resume --setting-sources; do
      grep -qx -- "$bad" "$a" && fail "S748/$role-codex-never-$bad — the Codex child got $bad"
    done
    grep -q -- '^--setting-sources=' "$a" && fail "S748/$role-codex-never---setting-sources= — the Codex child got an attached --setting-sources (#1069: Codex children are unchanged)"
    # A69 addendum 4 (#735, D11-a): the oracle takes exactly one -c model_reasoning_effort=<label> pair right after
    # -m <id>, and refuses everything else. Each mutant is made from this child's real argv, is checked to differ
    # from it, and must be refused; the real argv must be accepted first, so a refusal is not a vacuous one.
    cw="$(rp_real "$RP_RUN/clone/.git")"
    codex_argv_ok() { python3 -I "$PF" codex-argv "$role" "$RP_SDG" "$1" "$cw" "$RP_CODEX_MODEL" "$RP_EFFORT" "$RP_RUN/report.md"; }
    [ -z "$(codex_argv_ok "$a")" ] || fail "S748/$role-codex-effort-baseline-accepted — the oracle refuses the child's real argv"
    for mut in extra-c other-label pair-after-flags config-long attached-form no-pair; do
      m="$RP/mutant.$role.$mut"
      python3 -I - "$a" "$m" "$mut" "$RP_EFFORT" <<'PYEOF'
import sys
src, dst, kind, effort = sys.argv[1:5]
w = open(src, encoding="utf-8").read().split("\n")
if w and w[-1] == "":
    w.pop()
i = w.index("--add-dir") + 2          # first caller word: -m <id> -c <pair> <flags> --json -o <report> -
assert w[i] == "-m" and w[i + 2:i + 4] == ["-c", "model_reasoning_effort=" + effort], w[i:i + 5]
j = i + 2
if kind == "extra-c":
    w[j + 2:j + 2] = ["-c", 'approval_policy="on-request"']
elif kind == "other-label":
    w[j + 1] = "model_reasoning_effort=" + ("low" if effort != "low" else "high")
elif kind == "pair-after-flags":
    pair = w[j:j + 2]
    del w[j:j + 2]
    k = w.index("--json", i)
    w[k:k] = pair
elif kind == "config-long":
    w[j] = "--config"
elif kind == "attached-form":
    w[j:j + 2] = ["-cmodel_reasoning_effort=" + effort]
elif kind == "no-pair":
    del w[j:j + 2]
else:
    sys.exit("unknown mutant " + kind)
open(dst, "w", encoding="utf-8").write("\n".join(w) + "\n")
PYEOF
      if [ ! -f "$m" ] || cmp -s "$a" "$m"; then
        fail "S748/$role-codex-effort-mutant-$mut-made — the mutant is missing or equals the real argv"
      elif [ -z "$(codex_argv_ok "$m")" ]; then
        fail "S748/$role-codex-effort-mutant-$mut-refused — the oracle accepts a Codex argv with the effort pair mutated ($mut)"
      fi
    done
  else
    fail "S748/$role-codex-argv-recorded — no argv recorded for the $role Codex child"
  fi
done

# --- the launcher's source never carries a never-passed flag (comments excluded) -----------------------------------
if rp_src_code >"$RP/src.txt"; then
  for bad in -dangerously-skip-permissions bypassPermissions -bare -restricted -add-dir -mcp-config -fork-session -dangerously-bypass-approvals-and-sandbox -dangerously-bypass-hook-trust danger-full-access -worktree -ignore-rules -ignore-user-config; do
    grep -q -- "-$bad\|$bad" "$RP/src.txt" && fail "S748/source-never-$bad — the launcher source holds $bad outside a comment"
  done
  grep -Eq -- '(^|[^A-Za-z0-9-])--settings([^A-Za-z0-9-]|$)' "$RP/src.txt" && fail "S748/source-never---settings — the launcher source holds --settings"
  # #1069 (Decision 86): the source never gives the setting-sources flag another source than `project`
  # (`user`, `local`, a list holding either) and never uses the attached form; the argv checks above are the oracle
  grep -q -- 'setting-sources=' "$RP/src.txt" && fail "S748/source-never-setting-sources= — the launcher source holds an attached setting-sources form"
  v="$(grep -Eo -- "setting-sources[[:space:]\"']+[^[:space:]\"')]+" "$RP/src.txt" | grep -E -- '(user|local)' | head -n 1)"
  [ -z "$v" ] || fail "S748/source-setting-sources-only-project — the launcher source passes another setting source: $v"
  grep -Eq -- '(^|[^A-Za-z0-9-])--(continue|last)([^A-Za-z0-9-]|$)' "$RP/src.txt" && fail "S748/source-never-continue-or-last — the launcher source holds --continue or --last"
else
  fail "S748/source-exists — role-process.sh does not exist"
fi

test_done
