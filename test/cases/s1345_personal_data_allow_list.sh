#!/usr/bin/env bash
# S1345 — Known harmless forms are not reported, look-alikes are, and every
# allowed form comes from the one list (#748 AC3; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT
pd_require_script S1345

at="$pd_at" u="$pd_u" h="$pd_h" n="$pd_name" d="$pd_domain"

# --- Allowed by the list: each line holds a match that a row lets through -----
allowed=(
  "a${at}host.example"
  "a${at}host.test"
  "a${at}host.invalid"
  "a${at}mail.localhost"
  "a${at}example.com"
  "a${at}sub.example.net"
  "a${at}EXAMPLE.ORG"
  "123+jane${at}users.noreply.github.com"
  "noreply${at}github.com"
  "NoReply${at}GitHub.com"
  "git clone git${at}github.com:owner/repo.git"
  "git clone git${at}$d:owner/repo.git"
  "git config url.git${at}github.com:.insteadOf x"
  "/$u/lab/x"
  "/$h/runner/work"
  "/$u/example/project"
  "/$h/user"
  "/tmp/x/-$u-lab-Documents"
  "-$h-runner-work"
  "-$u-example-p"
)

# --- Never a match, whatever the list says -------------------------------------
# shellcheck disable=SC2016
never=(
  '$X/'"$h"'/.codex'
  "<sandbox>/$h/.Trash"
  "/$u/<name>"
  '${ROOT}/'"$h/$n"
  '$(pwd)/'"$h/$n"
  "abc/$h/$n"
  "v2/$u/$n"
  "a_/$h/$n"
  "x-/$h/$n"
  "./$h/$n"
  "/users/$n"
  "/HOME/$n"
  "/$h/.$n"
  "/$h/-$n"
  "approver-$h-mismatch"
  "x-$u-$n"
  "a1-$h-$n"
  "_-$h-$n"
  ".-$u-$n"
  "--$h-$n"
  "-users-$n"
  "uses: actions/checkout${at}v4"
  "pkg${at}1.2.3"
  "${at}types/node"
  "name${at}host"
)

pd_new_repo allowed
base="$PD_SHA"
pd_write "allowed.txt" "${allowed[@]}"
pd_write "never.txt" "${never[@]}"
pd_commit
head="$PD_SHA"
pd_run "$base" "$head"
pd_expect "S1345 allowed and non-matching forms" "$(pd_done 0 0 0 0)"

# --- Look-alikes: near an allowed value, but not it -----------------------------
pd_new_repo near
base="$PD_SHA"
pd_write "near.txt" \
  "a${at}notexample.com" \
  "a${at}example.com.$d" \
  "a${at}host.example.dev" \
  "a${at}users.noreply.github.com.$d" \
  "other${at}github.com" \
  "mygit${at}$d" \
  "git.jane${at}$d" \
  "/$u/labs/x" \
  "/$h/runner2" \
  "/$u/examples" \
  "-$u-labs-x" \
  "-$h-runners"
pd_commit
pd_run "$base" "$PD_SHA"
expected=()
for line in 1 2 3 4 5 6 7; do expected+=("$(pd_finding near.txt "$line" email)"); done
for line in 8 9 10; do expected+=("$(pd_finding near.txt "$line" home-path)"); done
for line in 11 12; do expected+=("$(pd_finding near.txt "$line" home-path-encoded)"); done
pd_expect "S1345 look-alikes" "$(pd_done 3 2 7 0)" "${expected[@]}"

# --- The script holds no allowed value of its own --------------------------------
PD_REPO="$SANDBOX/allowed"
base="$(git -C "$PD_REPO" rev-parse HEAD~1)"
head="$(git -C "$PD_REPO" rev-parse HEAD)"
pd_copy_module emptied
printf '%s\n' "# no rows" > "$PD_COPY/allow.tsv"
PD_SCRIPT="$PD_COPY/report.py" pd_run "$base" "$head"
[ "$PD_STATUS" -eq 0 ] || fail "S1345 emptied list — exit $PD_STATUS, expected 0: $PD_OUT"
i=1
while [ "$i" -le "${#allowed[@]}" ]; do
  grep -q "^personal-data: finding file=allowed.txt line=$i kind=" <<< "$PD_OUT" \
    || fail "S1345 emptied list — allowed sample on line $i is still let through, so it is not only in allow.tsv"
  i=$((i + 1))
done

# --- A new row is what lets a new value through; a value is never a pattern ------
pd_new_repo rows
base="$PD_SHA"
pd_write "rows.txt" "$PD_MAIL" "$PD_LINUX" "$PD_ENCODED"
pd_commit
head="$PD_SHA"

pd_copy_module patterns
printf 'email-domain\t*\tqa\nhome-name\t.*\tqa\nhome-name\t*\tqa\n' >> "$PD_COPY/allow.tsv"
PD_SCRIPT="$PD_COPY/report.py" pd_run "$base" "$head"
pd_expect "S1345 pattern-like values" "$(pd_done 1 1 1 0)" \
  "$(pd_finding rows.txt 1 email)" "$(pd_finding rows.txt 2 home-path)" \
  "$(pd_finding rows.txt 3 home-path-encoded)"

pd_copy_module added
printf 'email-domain\t%s\tqa row\nhome-name\t%s\tqa row\n' "$pd_domain" "$pd_name" >> "$PD_COPY/allow.tsv"
PD_SCRIPT="$PD_COPY/report.py" pd_run "$base" "$head"
pd_expect "S1345 added rows" "$(pd_done 0 0 0 0)"

# --- The committed list: known forms, three fields, a reason on every row --------
rows=0
while IFS= read -r row || [ -n "$row" ]; do
  case "$row" in ''|'#'*) continue ;; esac
  rows=$((rows + 1))
  awk -F '\t' 'NF == 3 && $1 ~ /^(email-domain|email-address|email-local|home-name)$/ && $2 != "" && $3 ~ /[^[:space:]]/ { ok = 1 } END { exit !ok }' <<< "$row" \
    || fail "S1345 — allow.tsv row $rows is not <form> TAB <value> TAB <reason> with a known form and a reason"
done < "$PD_DIR/allow.tsv"
[ "$rows" -gt 0 ] || fail "S1345 — allow.tsv has no rows"

test_done
