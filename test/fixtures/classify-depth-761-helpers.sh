# shellcheck shell=bash
# Shared fake-gh builder for S817/S818 (#761, A75). Same argv patterns as S154's
# inline fixtures (two REST calls, no third call): a witness line records any
# call the fixture has no arm for, then exit 1.
# Needs: test/lib.sh sourced, sandbox_create done.

CD_FAKEGH_OUT="$SANDBOX/fakegh-out"
CD_WITNESS="$SANDBOX/witness"

cd_files_args() { echo "api repos/{owner}/{repo}/pulls/$1/files --paginate --jq .[].filename"; }
cd_titlebody_args() { echo 'api repos/{owner}/{repo}/pulls/'"$1"' --jq (.title//"")+"\u0001"+(.body//"")'; }
cd_sq() { printf '%s' "$1" | sed "s/'/'\\\\''/g"; }

# cd_build_gh <pr> <files, newline separated> <title> <body>
cd_build_gh() {
  local pr="$1" files="$2" title="$3" body="$4" lines script_body
  lines=(
    'case "$*" in'
    "  '$(cd_files_args "$pr")')"
    "    printf '%s\\n' '$(cd_sq "$files")'"
    "    exit 0 ;;"
    "  '$(cd_titlebody_args "$pr")')"
    "    printf '%s\\x01%s' '$(cd_sq "$title")' '$(cd_sq "$body")'"
    "    exit 0 ;;"
    'esac'
    "printf 'UNEXPECTED: %s\\n' \"\$*\" >> '$CD_WITNESS'"
    'exit 1'
  )
  script_body="$(printf '%s\n' "${lines[@]}")"
  : > "$CD_WITNESS"
  fake_gh_bin "$script_body" > "$CD_FAKEGH_OUT"
}

# cd_build_gh_failing: no arm at all, every call fails (lookup failure).
cd_build_gh_failing() {
  local script_body
  script_body="$(printf '%s\n' "printf 'UNEXPECTED: %s\\n' \"\$*\" >> '$CD_WITNESS'" 'exit 1')"
  : > "$CD_WITNESS"
  fake_gh_bin "$script_body" > "$CD_FAKEGH_OUT"
}

# cd_expect <label> <expected verdict> <pr>
cd_expect() {
  local out cd_status
  out="$(PATH="$(cat "$CD_FAKEGH_OUT"):$PATH" "$CD_SCRIPT" "$3" 2>/dev/null)"
  cd_status=$?
  [ "$cd_status" -eq 0 ] || fail "$1 — exit code $cd_status, expected 0"
  [ "$out" = "$2" ] || fail "$1 — output was '$out', expected '$2'"
  if [ -s "$CD_WITNESS" ] && [ "$2" != "review-depth: thorough (lookup-failed)" ]; then
    fail "$1 — an unexpected (third or other) gh call was made: $(cat "$CD_WITNESS")"
  fi
}
