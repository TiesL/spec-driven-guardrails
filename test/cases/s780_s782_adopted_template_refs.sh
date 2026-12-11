#!/usr/bin/env bash
# S780-S782 — Adoption templates carry no dangling references (#758).
# S780: every reference in a freshly adopted project's template copies
# resolves there or is qualified as a spec-driven-guardrails reference
# (#758 AC1, decision 5). Copied templates carry none of "this repo",
# "this repository" or "this work item" outside two adopter-local uses, and
# the production scripts retain their executable lines (#806 AC1–AC3).
# S781: the Deployability text is fixed in its nfr/
# source and the generated block stays in sync (AC1). S782: no template
# names another project of the maintainer's (AC2).
# Covers: F1, F4
#
# adopt.sh copies templates/ byte for byte into a project. What "resolves"
# means depends on what adopt.sh creates and what its managed .gitignore
# block hides, so S780 scans a real scratch adoption, not templates/ itself.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# Adopts $1 (a sandbox copy of this repo) into a new fresh project named $2,
# with an executable `check`, then answers process-issue-tracking and
# process-context-document yes and adopts again, so every gated scaffold is
# created. Echoes the project path.
adopt_full() {
  local copy="$1" project
  project="$(fresh_project "$2")"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$project/check"
  chmod +x "$project/check"
  SPEC_DRIVEN_GUARDRAILS_DIR="$copy" "$copy/adopt.sh" "$project" >/dev/null 2>&1 \
    || echo "adopt-failed" >&2
  cat >> "$project/WORKFLOW-ADOPTION.md" <<'EOF'
| process-issue-tracking | yes | 2026-11-30 | S780 fixture |
| process-context-document | yes | 2026-11-30 | S780 fixture |
EOF
  SPEC_DRIVEN_GUARDRAILS_DIR="$copy" "$copy/adopt.sh" "$project" >/dev/null 2>&1 \
    || echo "adopt-failed" >&2
  echo "$project"
}

# Prints one S780 failure per line for project $2 adopted from copy $1;
# no output means S780 holds. The rules are S780's, verbatim.
s780_scan() {
  python3 - "$1" "$2" <<'PY'
import os, re, subprocess, sys

copy, project = sys.argv[1], sys.argv[2]
tdir = os.path.join(copy, "templates")

def files_under(root, skip_git):
    out = []
    for d, dirs, names in os.walk(root):
        if skip_git and ".git" in dirs:
            dirs.remove(".git")
        for n in names:
            p = os.path.join(d, n)
            if os.path.isfile(p) and not os.path.islink(p):
                out.append(p)
    return sorted(out)

def read(p):
    with open(p, "rb") as f:
        return f.read()

project_files = {}
for p in files_under(project, True):
    project_files.setdefault(read(p), []).append(os.path.relpath(p, project))

failures = []
scanned = []
for t in files_under(tdir, False):
    copies = project_files.get(read(t))
    if not copies:
        failures.append("S780/not-scaffolded:" + os.path.relpath(t, copy))
    else:
        scanned.extend(copies)
scanned = sorted(set(scanned))

top = set(os.listdir(copy)) | {".github", ".claude"}
exempt = {(".github/workflows/ci.yml", "package.json"), (".github/workflows/ci.yml", "./gitleaks")}
placeholders = {"F1", "F3", "F4", "S1", "S2", "S2b", "S3", "S7", "S8", "A1", "OP4", "F13a"}
QUAL = "spec-driven-guardrails"

issue_re = re.compile(r"(?<![A-Za-z0-9_&])#([0-9]+)")
run_re = re.compile(r"[A-Za-z0-9_./*-]+")
url_re = re.compile(r"\S*://\S*")
spec_re = re.compile(r"(?<![A-Za-z0-9_./#$-])[A-Z]{1,2}[0-9]+[a-z]?(?![A-Za-z0-9_])")
# The prose rule (#806, D806-3) is lexical: the whole text of a copy is
# searched for three phrases, and nothing else in the text can excuse a hit.
# A gap between words is spaces or tabs, or optional trailing blanks, one line
# break, optional indentation and at most one #, // or > leader. A blank or
# leader-only line is not a gap, and <!-- and --> are not leaders.
gap = r"(?:[ \t]+|[ \t]*\n[ \t]*(?:(?:#|//|>)[ \t]*)?)"
phrase_re = re.compile(
    r"(?<!\w)this" + gap + r"(?:(repository)|(repo)|(work)" + gap + r"(item))(?!\w)",
    re.I,
)
# The two allowed occurrences: the copied path and the exact one-line text
# whose first occurrence holds the allowed phrase.
adopter_local = {
    ".github/ISSUE_TEMPLATE/work-item.md": "**Covers:** names what this work item realizes",
    "wait-for-ci.sh": "can't judge CI in this repository.",
}

def phrase_failures(rel, text):
    allowed = None
    quoted = adopter_local.get(rel)
    if quoted and quoted in text:
        allowed = text.index(quoted) + phrase_re.search(quoted).start()
    for m in phrase_re.finditer(text):
        if m.start() == allowed:
            continue
        name = "this repository" if m[1] else "this repo" if m[2] else "this work item"
        yield "S780/prose:%s:%d:%s" % (rel, text.count("\n", 0, m.start()) + 1, name)

def ignored(rel):
    return subprocess.run(["git", "-C", project, "check-ignore", "-q", "--", rel],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0

def resolves(token):
    rel = token[2:] if token.startswith("./") else token
    rel = rel.rstrip("/") or "."
    if any(c in rel for c in "*?["):
        import glob
        hits = glob.glob(os.path.join(project, rel))
        return any(not ignored(os.path.relpath(h, project)) for h in hits)
    return os.path.exists(os.path.join(project, rel)) and not ignored(rel)

for rel in scanned:
    with open(os.path.join(project, rel), encoding="utf-8", errors="replace") as f:
        text = f.read()
    lines = text.split("\n")
    failures.extend(phrase_failures(rel, text))
    for num, line in enumerate(lines, 1):
        qualified = QUAL in line
        for m in issue_re.finditer(line):
            if not line[:m.start()].endswith("TiesL/spec-driven-guardrails"):
                failures.append("S780/issue:%s:%d:#%s" % (rel, num, m.group(1)))
        masked = url_re.sub(lambda m: " " * len(m.group(0)), line)
        for m in run_re.finditer(masked):
            if m.start() > 0 and masked[m.start() - 1] in "${":
                continue
            token = m.group(0).rstrip(".,;:)")
            if not token:
                continue
            first = token.split("/", 1)[0]
            candidate = (token.endswith((".md", ".sh", ".yml", ".yaml", ".json"))
                         or token.startswith("./")
                         or ("/" in token and first in top))
            if not candidate or qualified or (rel, token) in exempt:
                continue
            if not resolves(token):
                failures.append("S780/path:%s:%d:%s" % (rel, num, token))
        for m in spec_re.finditer(line):
            tok = m.group(0)
            if tok in placeholders or re.fullmatch(r"(AC|SC)[0-9]+", tok) or qualified:
                continue
            failures.append("S780/spec-id:%s:%d:%s" % (rel, num, tok))

for f in failures:
    print(f)
PY
}

# Prints one S782 failure per line for repo root $1; no output means S782
# holds. The list is read at run time: no name is written in this file.
s782_scan() {
  local root="$1" names name hits
  names="$(find "$root/test/fixtures/baseline" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; 2>/dev/null | sort)"
  if [ -z "$names" ]; then
    echo "S782/empty-list"
    return
  fi
  while IFS= read -r name; do
    hits="$(cd "$root" && grep -rniF -- "$name" templates 2>/dev/null)" || continue
    printf '%s\n' "$hits" | awk -F: -v n="$name" '{ print "S782/" $1 ":" $2 ":" n }'
  done <<EOF
$names
EOF
}

# ---- S780: the real templates -------------------------------------------
copy="$(sandbox_copy_repo copy)"
project="$(adopt_full "$copy" adopted 2>"$SANDBOX/adopt.err")"
[ -s "$SANDBOX/adopt.err" ] && fail "S780 — adopt.sh failed on the sandbox copy"
out="$(s780_scan "$copy" "$project")" || fail "S780 — template scan could not run"
if [ -n "$out" ]; then
  fail "S780 — template copies carry dangling or unqualified references:"
  printf '%s\n' "$out" | sed 's/^/      /' >&2
fi

# ---- #806 AC3: compare the production scripts to the recorded executable lines
# Two pins, one job each. $base is the #806 integration base, a commit of
# main's own history that a squash of the release PR keeps: the AC1–AC2
# controls below take the pre-correction prose from it and edit it by line
# number (194, 11, 44), so it stays. The executable lines of the three scripts
# are pinned by a recorded SHA-256 (exec_digest), taken from the #916 head
# $exec_base (PR #1044), which holds the traceability text accepted in Decision
# 34 (#991 first pinned the release head
# 9f926b99f9ef8b3131c1610ebd184b87c2737e0f). $exec_base is a label for messages
# and this comment; no command reads it. #760 rewrote both traceability twins on
# release/800-adopter-first-pr after $base, so $base no longer fits them;
# templates/check-pr-issue-link.sh has the same executable lines at both.
# Why a digest: the release PR reaches main as a squash commit, and then
# $exec_base is reachable from no ref, so a git lookup of it here would turn
# this case red on main. To re-pin, in the PR that changes an executable line:
# run executable_lines on `git show <ref>:<path>`, pipe the output to
# sha256_of, and replace that script's value in exec_digest.
base=7c0abdf73436edef40482ae3bfc73af2bf30eaa1
exec_base=68bd0f474fda225edc4766a8544cc3a54585aca5
base_dir="$SANDBOX/base"
production_scripts=(check-traceability.sh templates/check-traceability.sh templates/check-pr-issue-link.sh)
ac3_failures_before=$_test_failures
mkdir -p "$base_dir/templates"
for path in templates/check-traceability.sh templates/check-pr-issue-link.sh; do
  git -C "$TEST_REPO_ROOT" show "$base:$path" > "$base_dir/$path" || exit 1
done

executable_lines() {
  # Keep the interpreter directive and the exact text of non-comment lines.
  LC_ALL=C awk 'NR == 1 && /^#!/ { print; next } !/^[[:space:]]*(#|$)/' "$1"
}

sha256_of() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi | cut -d' ' -f1; }

# The SHA-256 of executable_lines of each script at $exec_base. The twins are
# byte-identical there, so they share one value.
exec_digest() {
  case "$1" in
    check-traceability.sh | templates/check-traceability.sh)
      echo 2d4f57ae5a1651489fd532d9b9926d27a03e9e51ef658e6064b789feca34f61e ;;
    templates/check-pr-issue-link.sh)
      echo 9fc495d2b132723f70003cdb1ea6a57224c835e0467b39cb8f79ea457f23ef99 ;;
  esac
}

# matches_exec_base <path> <dir>: 0 when <dir>/<path> has the recorded executable
# lines, 1 when it differs (its digest is then in $exec_observed), 2 when no
# comparison is possible (no recorded digest, unreadable file, no digest tool).
exec_observed=
matches_exec_base() {
  local path="$1" dir="$2" want
  want="$(exec_digest "$path")"
  [ -n "$want" ] || return 2
  executable_lines "$dir/$path" > "$SANDBOX/candidate-executable" || return 2
  exec_observed="$(sha256_of < "$SANDBOX/candidate-executable")"
  [ -n "$exec_observed" ] || return 2
  [ "$exec_observed" = "$want" ]
}

for path in "${production_scripts[@]}"; do
  matches_exec_base "$path" "$copy"
  case $? in
    0) ;;
    1) fail "S780 AC3 — executable lines differ from the recorded SHA-256 ($exec_base) in $path: observed $exec_observed" ;;
    *) fail "S780 AC3 — could not compare $path to the recorded SHA-256 ($exec_base)" ;;
  esac
done
cmp -s "$copy/check-traceability.sh" "$copy/templates/check-traceability.sh" \
  || fail "S780 AC3 — traceability twins differ"

# ---- #806 AC1–AC2: independent controls in a corrected scratch adoption --
# Derive these two control templates from the pinned base so the same original
# sentences can be restored after the production corrections have landed.
pcopy="$(sandbox_copy_repo prose)"
pt="$pcopy/templates"
sed '194s/this repo/spec-driven-guardrails/' "$base_dir/templates/check-traceability.sh" \
  > "$pt/check-traceability.sh"
sed -e '11s/this work item/the spec-driven-guardrails work item/' \
    -e "44s/this$/spec-driven-guardrails'/" -e "45s/repo's own/own/" \
    "$base_dir/templates/check-pr-issue-link.sh" > "$pt/check-pr-issue-link.sh"
pproject="$(adopt_full "$pcopy" prose_adopted 2>"$SANDBOX/prose-adopt.err")"
prose_failures_before=$_test_failures
[ -s "$SANDBOX/prose-adopt.err" ] && fail "S780 prose control — scratch adoption failed"

prose_verdict() {
  local description="$1" expected="$2" actual
  if ! actual="$(s780_scan "$pcopy" "$pproject")"; then
    fail "S780 prose control — scanner failed for $description"
  elif [ "$actual" != "$expected" ]; then
    fail "S780 prose control — $description: expected '$expected', got '$actual'"
  fi
}

item=".github/ISSUE_TEMPLATE/work-item.md"
ci=".github/workflows/ci.yml"
grep -Fq 'names what this work item realizes' "$pproject/$item" \
  || fail "S780 prose control — adopter-local Covers explanation missing"
grep -Fq "can't judge CI in this repository." "$pproject/wait-for-ci.sh" \
  || fail "S780 prose control — adopter-local runtime diagnostic missing"
prose_verdict "corrected templates and both adopter-local uses" ""

restore_original() {
  local path="$1" first="$2" last="$3" line="$4" phrase="$5" template
  template="$pt/$path"
  cp "$template" "$SANDBOX/corrected"
  awk -v first="$first" -v last="$last" '
    NR == FNR { original[FNR] = $0; next }
    FNR >= first && FNR <= last { print original[FNR]; next }
    { print }
  ' "$base_dir/templates/$path" "$SANDBOX/corrected" > "$template"
  cp "$template" "$pproject/$path"
  prose_verdict "original $path:$line restored alone" "S780/prose:$path:$line:$phrase"
  cp "$SANDBOX/corrected" "$template"
  cp "$template" "$pproject/$path"
}

restore_original check-traceability.sh 193 197 194 "this repo"
restore_original check-pr-issue-link.sh 10 12 11 "this work item"
restore_original check-pr-issue-link.sh 42 48 44 "this repo"

# Each append mutates one source/copy pair and then restores both. The
# template stays discoverable through the scanner's byte-identity check.
append_prose() {
  local source="$1" adopted="$2" style="$3" phrase="$4" sentence="$5"
  local template="$pt/$source" line expected=""
  cp "$template" "$SANDBOX/corrected"
  line=$(awk 'END { print NR + 2 }' "$template")
  case "$style" in
    shell) printf '\n# %s\n' "$sentence" >> "$template" ;;
    ci) printf '\n  # %s\n' "$sentence" >> "$template" ;;
    html)
      line=$((line + 1))
      printf '\n<!--\n%s\n-->\n' "$sentence" >> "$template"
      ;;
    markdown) printf '\n%s\n' "$sentence" >> "$template" ;;
  esac
  cp "$template" "$pproject/$adopted"
  [ -z "$phrase" ] || expected="S780/prose:$adopted:$line:$phrase"
  prose_verdict "$adopted with $sentence" "$expected"
  cp "$SANDBOX/corrected" "$template"
  cp "$template" "$pproject/$adopted"
}

# AC2 control 2: each phrase, appended in a sentence to a script comment, a CI
# comment, an issue-template comment and Markdown prose, fails at its line.
for phrase in "this repo" "this repository" "this work item"; do
  sentence="Earlier PRs in $phrase set the precedent."
  append_prose check-traceability.sh check-traceability.sh shell "$phrase" "$sentence"
  append_prose check-pr-issue-link.sh check-pr-issue-link.sh shell "$phrase" "$sentence"
  append_prose wait-for-ci.sh wait-for-ci.sh shell "$phrase" "$sentence"
  append_prose ci.yml "$ci" ci "$phrase" "$sentence"
  append_prose ISSUE_TEMPLATE/work-item.md "$item" html "$phrase" "$sentence"
  append_prose CONTEXT.md CONTEXT.md markdown "$phrase" "$sentence"
done

# AC2 control 5, the examples table: rows 1-6 report the phrase at the line of
# `this`, rows 7-10 report nothing. Rows 1-3 and 6 also run wrapped across a
# `#` leader. $2 is the spelling of `this` to wrap after; empty means no wrap.
table_row() {
  local phrase="$1" word="$2" sentence="$3" wrap
  append_prose check-traceability.sh check-traceability.sh shell "$phrase" "$sentence"
  [ -z "$word" ] && return
  wrap="$word"$'\n# '
  append_prose check-traceability.sh check-traceability.sh shell "$phrase" "${sentence/$word /$wrap}"
}

table_row "this repo" this \
  "In spec-driven-guardrails, this repo's own test suite started running its cases in parallel (TiesL/spec-driven-guardrails#216)."
table_row "this repository" this \
  "In spec-driven-guardrails, this repository's release-branch PRs put closing references only in titles (TiesL/spec-driven-guardrails#311)."
table_row "this work item" this \
  "In spec-driven-guardrails, an audit of this work item's earlier PRs would keep failing (see spec-driven-guardrails F13)."
table_row "this repo" "" \
  "This repo (spec-driven-guardrails) started running its test cases in parallel."
table_row "this repository" "" \
  'This repository is named "spec-driven-guardrails".'
table_row "this repo" This \
  "This repo's own test suite started running its cases in parallel (TiesL/spec-driven-guardrails#216)."
table_row "" "" \
  "spec-driven-guardrails' own test suite started running its cases in parallel (TiesL/spec-driven-guardrails#216)."
table_row "" "" \
  "spec-driven-guardrails' release-branch PRs put closing references only in titles (TiesL/spec-driven-guardrails#311)."
table_row "" "" \
  "An audit of spec-driven-guardrails' earlier work items would keep failing (see spec-driven-guardrails F13)."
table_row "" "" \
  "The parallel test suite started running its cases in parallel (TiesL/spec-driven-guardrails#216)."

# Reversed D806-2 controls: introductions, qualifiers and identifying
# parentheses no longer turn a match into a pass (rule item 5).
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "In spec-driven-guardrails, after the audit, this repo ran parallel tests."
append_prose CONTEXT.md CONTEXT.md markdown "this repo" \
  "This repo (spec-driven-guardrails) ran parallel tests."
append_prose CONTEXT.md CONTEXT.md markdown "this work item" \
  "This work item (in spec-driven-guardrails) records the release-branch workflow."
markdown_source='([spec-driven-guardrails](https://github.com/TiesL/spec-driven-guardrails)).'
append_prose CONTEXT.md CONTEXT.md markdown "this repo" \
  "In spec-driven-guardrails, this repo ran parallel tests $markdown_source"
append_prose CONTEXT.md CONTEXT.md markdown "this repo" \
  "This repo ran parallel tests as spec-driven-guardrails reported."

# Closure of review finding s780-scope-crosses-clauses: an introduction never
# scopes a phrase, whatever clause break sits between them.
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "In spec-driven-guardrails, maintainers ran parallel tests, whereas this repo ran them serially."
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  $'In spec-driven-guardrails, maintainers ran parallel tests but this\n# repo ran them serially.'
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "In spec-driven-guardrails, maintainers ran tests in parallel, so this repo is the last project still running them serially."

# Closure of review finding s780-explicit-repository-name-rejected: naming
# the project with a phrase fails; the quoted name is table row 5.
append_prose check-traceability.sh check-traceability.sh shell "this repository" \
  "This repository is named spec-driven-guardrails."
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "This repo is called spec-driven-guardrails."
append_prose check-traceability.sh check-traceability.sh shell "this repository" \
  "This repository is named TiesL/spec-driven-guardrails#216."

# Closure of review finding s780-work-item-accepts-project-prefix: no project
# name after the phrase passes it, the exact name included.
append_prose check-traceability.sh check-traceability.sh shell "this work item" \
  "This work item belongs to spec-driven-guardrails-tools."
append_prose check-traceability.sh check-traceability.sh shell "this work item" \
  "This work item belongs to spec-driven-guardrails."

# AC2 control 3, spelling and wrapping: the report is lowercase with single
# spaces, at the physical line of `this`, across each comment leader.
append_prose check-traceability.sh check-traceability.sh shell "this repository" \
  "THIS Repository's release-branch PRs put closing references only in titles."
append_prose check-traceability.sh check-traceability.sh shell "this work item" \
  $'the audit of this   WORK\n#   Item would keep failing.'
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  $'Earlier PRs in this\n# repo set the precedent.'
append_prose CONTEXT.md CONTEXT.md markdown "this repo" \
  $'Earlier PRs in this\n// repo set the precedent.'
append_prose CONTEXT.md CONTEXT.md markdown "this repository" \
  $'Earlier PRs in this\n> repository set the precedent.'
append_prose CONTEXT.md CONTEXT.md markdown "this repo" \
  $'Historically, this\nrepo ran parallel tests.'

# AC2 control 4, boundaries: whole words only, and a blank or leader-only
# line between the words is a paragraph break, not a gap.
append_prose check-traceability.sh check-traceability.sh shell "" \
  "This report lists the failing PRs."
append_prose check-traceability.sh check-traceability.sh shell "" \
  "This reporter lists the failing PRs."
append_prose check-traceability.sh check-traceability.sh shell "" \
  "The suite and this repos list differ."
append_prose check-traceability.sh check-traceability.sh shell "" \
  "The prefix_this repo and v2this repo names are identifiers."
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "The failing PRs came from this repo's suite."
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "The failing PRs came from this repo."
append_prose check-traceability.sh check-traceability.sh shell "this repo" \
  "The failing PRs came from this repo-level suite."
append_prose check-traceability.sh check-traceability.sh shell "" \
  $'The audit of this\n#\n# repo would keep failing.'
append_prose CONTEXT.md CONTEXT.md markdown "" \
  $'The audit of this\n\nrepo would keep failing.'

# AC2 control 6, adopter-local uses: both allowed sentences pass unchanged
# (checked above). Anything beyond the exact quoted text in its own copied
# path fails; the allowance is content, not a file exemption.
# shellcheck disable=SC2329  # called indirectly, via mutate_prose
replace_once() {
  python3 - "$1" "$2" "$3" <<'PY'
import sys
path, old, new = sys.argv[1:]
with open(path, encoding="utf-8", newline="") as f:
    text = f.read()
if text.count(old) != 1:
    sys.exit(1)
with open(path, "w", encoding="utf-8", newline="") as f:
    f.write(text.replace(old, new))
PY
}

# shellcheck disable=SC2329  # called indirectly, via mutate_prose
duplicate_line() {
  awk -v n="$2" '{ print } NR == n { print }' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
}

# Rewrites scratch template $1 with a function and its arguments ($5 on, the
# template path first), adopts it as $2 and expects verdict $3.
mutate_prose() {
  local source="$1" adopted="$2" expected="$3" description="$4"
  local template="$pt/$source"
  shift 4
  cp "$template" "$SANDBOX/corrected"
  "$1" "$template" "${@:2}" || fail "S780 prose control — $description: the rewrite did not apply"
  cp "$template" "$pproject/$adopted"
  prose_verdict "$description" "$expected"
  cp "$SANDBOX/corrected" "$template"
  cp "$template" "$pproject/$adopted"
}

covers="**Covers:** names what this work item realizes"
covers_line=$(grep -nF -- "$covers" "$pt/ISSUE_TEMPLATE/work-item.md" | cut -d: -f1)
diagnostic="can't judge CI in this repository."
diagnostic_line=$(grep -nF -- "$diagnostic" "$pt/wait-for-ci.sh" | cut -d: -f1)
covers_failure="S780/prose:$item:$covers_line:this work item"
diagnostic_failure="S780/prose:wait-for-ci.sh:$diagnostic_line:this repository"

mutate_prose ISSUE_TEMPLATE/work-item.md "$item" "$covers_failure" \
  "a second this work item in the allowed Covers sentence" \
  replace_once "$covers" "$covers for this work item"
mutate_prose wait-for-ci.sh wait-for-ci.sh "$diagnostic_failure" \
  "a second this repository in the allowed diagnostic" \
  replace_once "is missing or not executable" "is missing or not executable in this repository"
mutate_prose ISSUE_TEMPLATE/work-item.md "$item" "$covers_failure" \
  "the Covers sentence reworded (realises)" \
  replace_once "$covers" "${covers/realizes/realises}"
mutate_prose wait-for-ci.sh wait-for-ci.sh "$diagnostic_failure" \
  "the diagnostic reworded (repository!)" \
  replace_once "$diagnostic" "${diagnostic/%./!}"
mutate_prose ISSUE_TEMPLATE/work-item.md "$item" "$covers_failure" \
  "the Covers sentence wrapped after this" \
  replace_once "$covers" $'**Covers:** names what this\n  work item realizes'
mutate_prose ISSUE_TEMPLATE/work-item.md "$item" \
  "S780/prose:$item:$((covers_line + 1)):this work item" \
  "the Covers sentence duplicated" \
  duplicate_line "$covers_line"
mutate_prose wait-for-ci.sh wait-for-ci.sh \
  "S780/prose:wait-for-ci.sh:$((diagnostic_line + 1)):this repository" \
  "the diagnostic duplicated" \
  duplicate_line "$diagnostic_line"
append_prose CONTEXT.md CONTEXT.md markdown "this work item" "$covers"
append_prose CONTEXT.md CONTEXT.md markdown "this repository" "$diagnostic"

if [ "$_test_failures" -eq "$prose_failures_before" ]; then
  echo "    S780 prose controls passed: independent restorations, comment matrix, lexical rule controls and adopter-local uses"
fi

# Change the same statement in each of the three scripts. The twins still match
# each other, so only the comparison to the recorded executable lines can catch
# the change. Each mutated file is made from the production copy, which must
# match its recorded SHA-256 before the change and differ from the mutated file
# after it, so the one statement is the only reason for a red.
ac3_falsifier_failures_before=$_test_failures
for path in "${production_scripts[@]}"; do
  matches_exec_base "$path" "$copy" \
    || fail "S780 AC3 falsifier — the unmutated $path does not match its recorded SHA-256, so the control proves nothing"
  sed 's/^set -uo pipefail$/set -u/' "$copy/$path" > "$pcopy/$path" || exit 1
  ! cmp -s "$copy/$path" "$pcopy/$path" \
    || fail "S780 AC3 falsifier — the mutation left $path unchanged"
  matches_exec_base "$path" "$pcopy"
  case $? in
    0) fail "S780 AC3 falsifier — changed shell statement in $path matched the recorded SHA-256" ;;
    1) ;;
    *) fail "S780 AC3 falsifier — could not compare $path to the recorded SHA-256 ($exec_base)" ;;
  esac
done
cmp -s "$pcopy/check-traceability.sh" "$pcopy/templates/check-traceability.sh" \
  || fail "S780 AC3 falsifier — the mutated twins should still match"

if [ "$prose_failures_before" -eq "$ac3_failures_before" ] \
  && [ "$_test_failures" -eq "$ac3_falsifier_failures_before" ]; then
  echo "    S780 AC3 passed: executable lines match the recorded SHA-256, and the changed statement is rejected in all three scripts"
fi

# ---- S780 falsifiers (a second copy, adopted into a new fresh project) --
fcopy="$(sandbox_copy_repo fcopy)"
t="$fcopy/templates"
echo 'See #12.' >> "$t/CONTEXT.md"
ctx_issue=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
# shellcheck disable=SC2016  # literal backticks
echo ' See `nfr/`. ' >> "$t/ARCHITECTURE.md"
arch_path=$(wc -l < "$t/ARCHITECTURE.md" | tr -d ' ')
# shellcheck disable=SC2016
echo ' See `CLAUDE.md`. ' >> "$t/TEST-SCENARIOS.md"
ts_path=$(wc -l < "$t/TEST-SCENARIOS.md" | tr -d ' ')
# shellcheck disable=SC2016
echo 'See TiesL/spec-driven-guardrails#12 and `nfr/` in spec-driven-guardrails.' >> "$t/CONTEXT.md"
ctx_ok=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
echo 'See F13.' >> "$t/CONTEXT.md"
ctx_spec=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
echo 'See F13 in spec-driven-guardrails.' >> "$t/CONTEXT.md"
ctx_spec_ok=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
# shellcheck disable=SC2016
echo ' `F1` ' >> "$t/CONTEXT.md"
ctx_f1=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
echo 'AC9' >> "$t/CONTEXT.md"
ctx_ac=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
echo 'S99' >> "$t/CONTEXT.md"
ctx_s99=$(wc -l < "$t/CONTEXT.md" | tr -d ' ')
echo '# Extra' > "$t/EXTRA.md"
fproject="$(adopt_full "$fcopy" falsified 2>/dev/null)"
fout="$(s780_scan "$fcopy" "$fproject")" || fail "S780 token falsifier — template scan could not run"

expect_hit() {
  case "$fout" in
    *"$2"*) : ;;
    *) fail "S780 falsifier — $1 was not reported as '$2'" ;;
  esac
}
expect_quiet() {
  case "$fout" in
    *":CONTEXT.md:$2:"*) fail "S780 falsifier — $1 was reported: $(printf '%s\n' "$fout" | grep ":CONTEXT.md:$2:")" ;;
  esac
}
expect_hit "'See #12.' in CONTEXT.md" "S780/issue:CONTEXT.md:$ctx_issue:#12"
expect_hit "'nfr/' in ARCHITECTURE.md" "S780/path:ARCHITECTURE.md:$arch_path:nfr/"
expect_hit "'CLAUDE.md' (present, ignored) in TEST-SCENARIOS.md" "S780/path:TEST-SCENARIOS.md:$ts_path:CLAUDE.md"
expect_quiet "the qualified issue-and-path line" "$ctx_ok"
expect_hit "'See F13.' in CONTEXT.md" "S780/spec-id:CONTEXT.md:$ctx_spec:F13"
expect_quiet "'See F13 in spec-driven-guardrails.'" "$ctx_spec_ok"
expect_quiet "the placeholder F1" "$ctx_f1"
expect_quiet "the label AC9" "$ctx_ac"
expect_hit "'S99' in CONTEXT.md" "S780/spec-id:CONTEXT.md:$ctx_s99:S99"
expect_hit "a new templates/EXTRA.md" "S780/not-scaffolded:templates/EXTRA.md"

# ---- S781: the generated NFR block --------------------------------------
gcopy="$(sandbox_copy_repo gcopy)"
cp "$gcopy/templates/PRD.md" "$SANDBOX/PRD.before"
if ! (cd "$gcopy" && ./generate-prd-block >/dev/null 2>&1); then
  fail "S781 — ./generate-prd-block exited non-zero on the committed template"
fi
cmp -s "$SANDBOX/PRD.before" "$gcopy/templates/PRD.md" \
  || fail "S781 — ./generate-prd-block changed templates/PRD.md: the block is not what nfr/ produces"
if ! gout="$("$gcopy/check" --no-tests "$gcopy" 2>&1)"; then
  fail "S781 — check --no-tests fails on the sandbox copy: $gout"
fi
grep -q '^<!-- nfr-block:begin' "$gcopy/templates/PRD.md" \
  || fail "S781 — no begin marker line starts with '<!-- nfr-block:begin'"
grep -qx '<!-- nfr-block:end -->' "$gcopy/templates/PRD.md" \
  || fail "S781 — the end marker is no longer '<!-- nfr-block:end -->'"

# Falsifier: a hand edit of the Deployability text in the template only.
hcopy="$(sandbox_copy_repo hcopy)"
python3 - "$hcopy/templates/PRD.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
i = s.index("<!-- nfr-block:begin")
j = s.index("Deployability", i)
k = s.index("\n", j)
open(p, "w").write(s[:k] + " Edited by hand." + s[k:])
PY
hout="$("$hcopy/check" --no-tests "$hcopy" 2>&1)" \
  && fail "S781 falsifier — a hand edit of the generated Deployability text was not reported"
assert_contains "S781 falsifier — the drift names its source" "spec-deployability" "$hout"

# Falsifier: the template's begin marker changed without the generator.
python3 - "$gcopy/templates/PRD.md" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
i = s.index("<!-- nfr-block:begin")
k = s.index("-->", i)
open(p, "w").write(s[:i] + "<!-- nfr-block:begin changed -->" + s[k + 3:])
PY
if (cd "$gcopy" && ./generate-prd-block >/dev/null 2>&1); then
  fail "S781 falsifier — ./generate-prd-block accepted a begin marker it does not write"
fi

# ---- S782: no baseline-fixture project name in templates/ ---------------
out782="$(s782_scan "$TEST_REPO_ROOT")"
if [ -n "$out782" ]; then
  fail "S782 — a template names another project of the maintainer's:"
  printf '%s\n' "$out782" | sed 's/^/      /' >&2
fi
ncopy="$(sandbox_copy_repo ncopy)"
first_name="$(find "$ncopy/test/fixtures/baseline" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort | head -1)"
printf 'See %s.\n' "$first_name" >> "$ncopy/templates/CONTEXT.md"
case "$(s782_scan "$ncopy")" in
  *"S782/templates/CONTEXT.md:"*) : ;;
  *) fail "S782 falsifier — a list name appended to templates/CONTEXT.md was not reported" ;;
esac
rm -rf "$ncopy/test/fixtures/baseline"
mkdir -p "$ncopy/test/fixtures/baseline"
case "$(s782_scan "$ncopy")" in
  *"S782/empty-list"*) : ;;
  *) fail "S782 — an empty name list did not fail S782/empty-list" ;;
esac

test_done
