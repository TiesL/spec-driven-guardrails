#!/usr/bin/env bash
# S94 — templates/ARCHITECTURE.md documents the multiple-decisions pattern
# without naming a real project.
# Covers: F1

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

template="$TEST_REPO_ROOT/templates/ARCHITECTURE.md"
[ -f "$template" ] || { fail "S94 — templates/ARCHITECTURE.md is missing"; test_done; }

# S782's name list, read at run time: every directory name under
# test/fixtures/baseline/. No name is written in this file (#758 AC2).
names="$(find "$TEST_REPO_ROOT/test/fixtures/baseline" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort)"
[ -n "$names" ] || { fail "S94 — S782's name list is empty"; test_done; }

# Prints one diagnostic per violated S94 rule for the template copy $1;
# no output means S94 holds.
s94_check() {
  local file="$1" section needle name expected actual
  # The section, up to the next `---` line, whitespace runs collapsed.
  section="$(awk '
    $0 == "## Multiple decisions in one document" { f = 1; next }
    f && /^---/ { exit }
    f
  ' "$file" | tr -s '[:space:]' ' ')"
  if [ -z "$section" ]; then
    echo "S94/section-missing"
    return
  fi

  # Then: the pattern — the block repeated per decision, and the shared
  # part once per document.
  for needle in '## Decision N' '### Evaluation criteria' '### Options weighed' \
    '### Comparison and choice' 'Architecture requirements that follow from this' 'A<n>'; do
    case "$section" in
      *"$needle"*) : ;;
      *) echo "S94/pattern-missing:$needle" ;;
    esac
  done

  # And: no real project named as the example.
  while IFS= read -r name; do
    if grep -qiF -- "$name" <<< "$section"; then
      echo "S94/names-project"
    fi
  done <<EOF
$names
EOF
  if grep -qE '`[^`]*\.md`' <<< "$section"; then
    echo "S94/md-span"
  fi

  # And: the single-decision skeleton is unchanged, as an exact, ordered
  # sequence: a reorder is also a restructuring.
  expected='## The decision
## Evaluation criteria
## Options weighed
## Comparison and choice
## Architecture requirements that follow from this
## System boundaries and ownership
## Dependencies
## When we would revisit this choice
## Still open after this document'
  actual="$(grep -E '^## ' "$file" | grep -vxF '## Multiple decisions in one document')"
  if [ "$expected" != "$actual" ]; then
    echo "S94/skeleton-changed"
  fi
}

out="$(s94_check "$template")"
if [ -n "$out" ]; then
  fail "S94 — templates/ARCHITECTURE.md: $(printf '%s' "$out" | tr '\n' ' ')"
fi

# Falsifiers, each on its own scratch copy of the template.
sandbox_create
trap sandbox_destroy EXIT

falsify() {
  local label="$1" diagnostic="$2" script="$3" copy
  copy="$(mktemp "$SANDBOX/arch.XXXXXX")"
  cp "$template" "$copy"
  python3 - "$copy" "$script" <<'PY'
import sys
p, script = sys.argv[1], sys.argv[2]
s = open(p).read()
exec(script)
open(p, "w").write(s)
PY
  case "$(s94_check "$copy")" in
    *"$diagnostic"*) : ;;
    *) fail "S94 falsifier — $label did not fail with $diagnostic" ;;
  esac
}

first_name="$(printf '%s\n' "$names" | head -1)"
sec='## Multiple decisions in one document\n'
falsify "deleting '### Options weighed'" "S94/pattern-missing:### Options weighed" \
  "i = s.index('## Multiple decisions'); j = s.index('\n---', i); s = s[:i] + s[i:j].replace('### Options\n  weighed', 'x').replace('### Options weighed', 'x') + s[j:]"
# shellcheck disable=SC2016  # literal backticks for Python
falsify "a backtick span ending in .md" "S94/md-span" \
  "s = s.replace('$sec', '$sec' + 'See \`OTHER.md\`.\n', 1)"
falsify "a name from S782's list" "S94/names-project" \
  "s = s.replace('$sec', '$sec' + 'See $first_name.\n', 1)"
falsify "two swapped skeleton headings" "S94/skeleton-changed" \
  "s = s.replace('## Dependencies\n', '## TMP\n').replace('## System boundaries and ownership\n', '## Dependencies\n').replace('## TMP\n', '## System boundaries and ownership\n')"

test_done
