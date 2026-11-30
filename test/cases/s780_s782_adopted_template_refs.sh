#!/usr/bin/env bash
# S780-S782 — Adoption templates carry no dangling references (#758).
# S780: every reference in a freshly adopted project's template copies
# resolves there or is qualified as a spec-driven-guardrails reference
# (AC1, decision 5). S781: the Deployability text is fixed in its nfr/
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
        lines = f.read().split("\n")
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
out="$(s780_scan "$copy" "$project")"
if [ -n "$out" ]; then
  fail "S780 — template copies carry dangling or unqualified references:"
  printf '%s\n' "$out" | sed 's/^/      /' >&2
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
fout="$(s780_scan "$fcopy" "$fproject")"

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
