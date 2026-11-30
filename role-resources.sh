#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree,
# scratch directory, stash): A68 / #726, #787. Read-only: gh GETs, git reads, lsof.
# No fetch, no ref update, no removal, no log write. Removal is the
# orchestrator's, from a `due` line (skills/role-contracts, Temporary role resources).
# Fail closed: a helper that validity, containment or a check outcome depends on
# returns a status; its failure rejects the record or keeps the resource, with a
# note or an `unverifiable:` reason, and the run ends result=incomplete.
# Containment: a clone or scratch path may not equal, contain or lie inside the
# checkout or any worktree; a worktree record must name a linked worktree that is
# neither the main one nor the current one. One trailing CR per log line is read away.
# Invariant E (every compared path is exact): the worktree list is read NUL-delimited with
# no text splitter, a path with a control character is not exact, every reader's status is read.
# This holds for paths from tool output, arguments and the environment: norm refuses a
# control character first, --scan values stay in an array (never joined or split), and the
# git dir is captured with a sentinel and checked.
# Rule F (A68 addendum 2, amendment 4): output lines are held in an array and printed at the end.
# Rule O: a run that ends result=incomplete prints no `due` line; each becomes keep ... reason=unverifiable:run.
set -uo pipefail
export LC_ALL=C
unset CDPATH

usage() { echo 'usage: role-resources.sh --session <current session id> [--scan <dir>]... <issue>...'; }

session='' ; scans=() ; issues=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --session) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; session="$2"; shift 2 ;;
    --scan) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; scans+=("$2"); shift 2 ;;
    --help|-h) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *[!0-9]*|'') usage >&2; exit 2 ;;
    *) issues="$issues $1"; shift ;;
  esac
done
[ -n "$session" ] && [ -n "$issues" ] || { usage >&2; exit 2; }

# a $(...) capture strips trailing newlines, so a path is captured with a sentinel (invariant E)
top="$(git rev-parse --show-toplevel 2>/dev/null && printf x)" || { echo 'role-resources.sh: not inside a git checkout' >&2; exit 1; }
top="${top%x}"; top="${top%?}"
box="$(mktemp -d)" || exit 1
trap 'rm -rf "$box"' EXIT
incomplete=0; out=()
note() { echo "role-resources.sh: $*" >&2; incomplete=1; }

norm() { # path -> canonical form; non-zero, no output, when an existing directory cannot be canonicalised
  local o
  ! has_ctl "$1" || return 1
  if [ -d "$1" ]; then
    o="$(cd -P "$1" 2>/dev/null && pwd && printf x)" || return 1  # sentinel keeps trailing newlines
    o="${o%x}"; o="${o%?}"
    ! has_ctl "$o" || return 1
    printf '%s' "$o"
  else printf '%s' "$1"; fi
}
kv() { # line key -> value of key=value
  printf ' %s\n' "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p" | head -n 1
}
has_ctl() { case "$1" in *[[:cntrl:]]*) return 0 ;; esac; return 1; }  # control character: not an exact path
has_line() { grep -qxF -- "$2" "$1"; }

! has_ctl "$top" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
top_n="$(norm "$top")" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
! has_ctl "$top_n" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
have_gh=1; command -v gh >/dev/null 2>&1 || have_gh=0

# --- 1. records, dispositions, dispatch lines: only from "Pipeline log" comments ---------
: > "$box/res"; : > "$box/disp"; : > "$box/removed"; : > "$box/dispatch"
log_failed=0
if [ "$have_gh" = 0 ]; then
  note 'gh is unavailable; Pipeline logs unread'; log_failed=1
else
  login="$(gh api user --jq .login 2>/dev/null)" || login=''
  case "$login" in
    ''|*[!A-Za-z0-9-]*) note 'authenticated gh login unreadable or invalid; Pipeline logs unread'; log_failed=1; login='' ;;
  esac
fi
if [ "$have_gh" = 1 ] && [ -n "$login" ]; then
  for n in $issues; do
    if ! gh api "repos/{owner}/{repo}/issues/$n/comments" --paginate \
        --jq ".[] | select(.user.login == \"$login\") | .body | select(startswith(\"Pipeline log\"))" > "$box/log.$n" 2>/dev/null; then
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    # one trailing CR per line (a log edited in the browser); a second CR or one inside a line stays an offence
    if awk '{ sub(/\r$/, ""); print }' "$box/log.$n" > "$box/log.$n.lf" 2>/dev/null; then
      mv "$box/log.$n.lf" "$box/log.$n"
    else
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    # grep status 1 is "no match"; 2 or more is an unreadable log
    for g in res disp removed dispatch; do
      case "$g" in
        res) k='resource: ' ;; disp) k='resource-disposition: ' ;;
        removed) k='resource-removed: ' ;; *) k='dispatch: ' ;;
      esac
      grep "^$k" "$box/log.$n" >> "$box/$g"
      if [ "$?" -ge 2 ]; then note "Pipeline log of #$n unreadable"; log_failed=1; break; fi
    done
  done
fi

# --- 2. PR and issue state ---------------------------------------------------------------
pulls_ok=0
if [ "$have_gh" = 1 ]; then
  if gh api "repos/{owner}/{repo}/pulls?state=all&per_page=100" --paginate \
      --jq '.[] | [.number, .state, (.merged_at != null), .head.ref, .base.ref] | @tsv' > "$box/prs" 2>/dev/null; then
    pulls_ok=1
  else
    note 'pull request list unreadable'
  fi
fi
issue_state() { # n -> open|closed|unknown
  local n="$1" s
  if [ -f "$box/state.$n" ]; then cat "$box/state.$n"; return; fi
  s=unknown
  if [ "$have_gh" = 1 ]; then
    s="$(gh api "repos/{owner}/{repo}/issues/$n" --jq .state 2>/dev/null)" || s=unknown
    case "$s" in open|closed) ;; *) s=unknown ;; esac
  fi
  printf '%s' "$s" > "$box/state.$n"; printf '%s' "$s"
}
# prs fields: number state merged head base (tab separated)
pr_merged_item() { # n -> 0 when a feature|fix/<n>-* PR merged
  awk -F'\t' -v n="$1" '$3=="true" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
pr_merged_release() { # n -> 0 when a release/<n>-* PR into main merged
  awk -F'\t' -v n="$1" '$3=="true" && $5=="main" && ($4 ~ ("^release/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
open_pr_for() { # item branches... -> 0 when an open PR matches the item pattern or a branch, 1 when none, 2 when unknown
  local item="$1" b; shift
  awk -F'\t' -v n="$item" '$2=="open" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
  case $? in 0) return 0 ;; 1) ;; *) return 2 ;; esac
  for b in "$@"; do
    awk -F'\t' -v b="$b" '$2=="open" && $4==b {f=1} END{exit !f}' "$box/prs"
    case $? in 0) return 0 ;; 1) ;; *) return 2 ;; esac
  done
  return 1
}

# --- 3. evidence sources ------------------------------------------------------------------
lsof_ok=0
if command -v lsof >/dev/null 2>&1; then
  # a listing counts only on exit 0 with output; any other result is unreadable, which counts as in use
  if lsof -a -d cwd -Fn > "$box/lsof.raw" 2>/dev/null && [ -s "$box/lsof.raw" ]; then
    sed -n 's/^n//p' "$box/lsof.raw" > "$box/cwds" && lsof_ok=1
  fi
fi
cwd_under() { # path canonical-path -> 0 when a process cwd is at or under it
  local p="$1" q="$2" c
  while IFS= read -r c; do
    case "$c" in "$p"|"$p"/*|"$q"|"$q"/*) return 0 ;; esac
  done < "$box/cwds"
  return 1
}
words_bad() { # body allowed-keys -> prints the first offence, nothing when the body is valid
  # printable ASCII; single-space separated key=value words; known keys, each once, none empty
  printf '%s\n' "$1" | awk -v allowed=" $2 " '
    { if ($0 ~ /[^ -~]/) { print "characters"; exit }
      if ($0 == "" || $0 ~ /^ / || $0 ~ / $/ || $0 ~ /  /) { print "spacing"; exit }
      n = split($0, w, / /)
      for (i = 1; i <= n; i++) {
        e = index(w[i], "=")
        if (e < 2) { print "word " w[i]; exit }
        k = substr(w[i], 1, e - 1)
        if (index(allowed, " " k " ") == 0) { print "key " k; exit }
        if (e == length(w[i])) { print k; exit }
        if (k in seen) { print "repeated " k; exit }
        seen[k] = 1
      } }'
}
has_disposition() { # path -> 0 when a valid resource-disposition covers it
  local l d w
  while IFS= read -r l; do
    w="$(words_bad "${l#resource-disposition: }" 'path disposition decision')" || continue
    [ -z "$w" ] || continue
    [ -n "$(kv "$l" decision)" ] || continue
    [ "$(kv "$l" path)" = "$1" ] || continue
    d="$(kv "$l" disposition)"
    case "$d" in
      archive:*|patch:*) return 0 ;;
      discard) return 0 ;;
    esac
  done < "$box/disp"
  return 1
}
agent_returned() { # agent -> 0 when a dispatch line has the word agent=<agent> and the reported size
  awk -v a="agent=$1" '
    { ag = 0; tk = 0; tl = 0
      for (i = 1; i <= NF; i++) {
        if ($i == a) ag = 1
        if ($i ~ /^tokens=[0-9]+[km]?$/) tk = 1
        if ($i ~ /^tools=[0-9]+$/) tl = 1
      }
      if (ag && tk && tl) f = 1 }
    END { exit !f }' "$box/dispatch"
}

# --- 3b. worktree list, read once: protected set P, main worktree, linked worktrees ----------
# P holds every canonical worktree entry plus the canonical checkout top. The main worktree
# is the first entry (not necessarily the checkout top). wts_n: linked worktrees, neither main nor top.
wt_ok=0; : > "$box/wts"; : > "$box/wts_n"; : > "$box/P"; main_n=''
if git -C "$top" worktree list --porcelain -z > "$box/wl" 2>/dev/null; then
  wt_ok=1
  while IFS= read -r -d '' f; do
    case "$f" in 'worktree '*) w="${f#worktree }" ;; *) continue ;; esac
    if has_ctl "$w"; then wt_ok=0; continue; fi
    if n="$(norm "$w")" && [ -n "$n" ] && ! has_ctl "$n"; then
      printf '%s\n' "$w" >> "$box/wts"
      [ -n "$main_n" ] || main_n="$n"
      printf '%s\n' "$n" >> "$box/P"
      { [ "$n" = "$main_n" ] || [ "$n" = "$top_n" ]; } || printf '%s\n' "$n" >> "$box/wts_n"
    else wt_ok=0; fi
  done < "$box/wl"
  [ -n "$main_n" ] || wt_ok=0
  printf '%s\n' "$top_n" >> "$box/P"
fi
[ "$wt_ok" = 1 ] || note 'git worktree list (needs git 2.36 for -z) failed or unusable; clone, scratch and worktree records rejected'

# --- 3c. record validation ---------------------------------------------------------------------
is_within() { # path root -> 0 when path is root or lies under it
  [ "$2" = / ] && return 0
  case "$1" in "$2"|"$2"/*) return 0 ;; esac
  return 1
}
strict_under() { case "$1" in "$2"/*) return 0 ;; esac; return 1; }
canon_dir() { local c; c="$(norm "$1")" || return 1; ! has_ctl "$c" || return 1; while [ "${#c}" -gt 1 ] && [ "${c%/}" != "$c" ]; do c="${c%/}"; done; printf '%s' "$c"; }
home_n=''; home_ok=0
case "${HOME:-}" in /*) [ -d "$HOME" ] && home_n="$(canon_dir "$HOME")" && [ -n "$home_n" ] && home_ok=1 ;; esac
[ "$home_ok" = 1 ] || note 'home directory (HOME) unset, relative or not canonicalisable; clone, scratch and worktree records rejected'
: > "$box/roots"
if r="$(canon_dir "${TMPDIR:-/tmp}")"; then printf '%s\n' "$r" >> "$box/roots"
else note 'temporary directory cannot be canonicalised; dropped as a root'; fi
for s in ${scans[@]+"${scans[@]}"}; do
  [ -n "$s" ] && [ -d "$s" ] || continue
  if r="$(canon_dir "$s")"; then printf '%s\n' "$r" >> "$box/roots"
  else note "--scan directory cannot be canonicalised; dropped as a root: $(printf '%s' "$s" | tr -c ' -~' '?')"; fi
done
canon_path=''
path_ok() { # kind path -> 0 when the path may name a resource of that kind; sets canon_path
  local kind="$1" p="$2" c r q
  canon_path="$p"
  if [ "$kind" = stash ]; then
    case "$p" in *[!0-9a-f]*) return 1 ;; esac
    [ "${#p}" = 40 ]; return
  fi
  case "$p" in /*) ;; *) return 1 ;; esac
  case "$p" in *[!A-Za-z0-9._/+@-]*|*/|*//*|*/./*|*/.|*/../*|*/..) return 1 ;; esac
  c="$(norm "$p")" || return 1
  canon_path="$c"
  ! has_ctl "$c" || return 1
  [ "$c" != / ] || return 1
  [ "$home_ok" = 1 ] && [ "$wt_ok" = 1 ] || return 1
  ! is_within "$home_n" "$c" || return 1
  if [ "$kind" = worktree ]; then
    grep -qxF -- "$c" "$box/wts_n" || return 1
    while IFS= read -r q; do
      [ "$q" != "$c" ] || continue
      ! is_within "$q" "$c" && ! is_within "$c" "$q" || return 1
    done < "$box/P"
    return 0
  fi
  while IFS= read -r q; do
    ! is_within "$c" "$q" && ! is_within "$q" "$c" || return 1
  done < "$box/P"
  while IFS= read -r r; do
    [ -n "$r" ] && [ "$r" != / ] && strict_under "$c" "$r" && return 0
  done < "$box/roots"
  return 1
}
bad_field=''
validate_record() { # line -> 0 when valid; else sets bad_field
  local line="$1" f v
  bad_field="$(words_bad "${line#resource: }" 'kind path session agent item scope base head created')" || { bad_field=checker; return 1; }
  [ -z "$bad_field" ] || return 1
  for f in kind path session item scope; do
    [ -n "$(kv "$line" "$f")" ] || { bad_field="missing $f"; return 1; }
  done
  case "$(kv "$line" kind)" in clone|worktree|scratch|stash) ;; *) bad_field=kind; return 1 ;; esac
  case "$(kv "$line" scope)" in item|release) ;; *) bad_field=scope; return 1 ;; esac
  v="$(kv "$line" agent)"
  case "$v" in *[!A-Za-z0-9._-]*) bad_field=agent; return 1 ;; esac
  v="$(kv "$line" item)"
  case "$v" in "#"[1-9]*) ;; *) bad_field=item; return 1 ;; esac
  case "${v#\#}" in *[!0-9]*) bad_field=item; return 1 ;; esac
  path_ok "$(kv "$line" kind)" "$(kv "$line" path)" || { bad_field=path; return 1; }
  return 0
}

# --- 4. per recorded resource ---------------------------------------------------------------
: > "$box/seen"
check_resource() { # one resource: line
  local line="$1" kind path owner agent item scope reasons="" tips sha d gd
  kind="$(kv "$line" kind)"; path="$(kv "$line" path)"; owner="$(kv "$line" session)"
  agent="$(kv "$line" agent)"; item="$(kv "$line" item)"; item="${item#\#}"; scope="$(kv "$line" scope)"
  if ! validate_record "$line"; then
    note "resource record rejected (invalid $bad_field): $(printf '%s' "$line" | tr -c ' -~' '?')"
    return 0
  fi
  printf '%s\n' "$canon_path" >> "$box/seen"
  awk -v p="resource-removed: path=$path head=" 'index($0, p) == 1 { f = 1 } END { exit !f }' "$box/removed" && return 0
  add() { reasons="${reasons:+$reasons,}$1"; case "$1" in unverifiable*) incomplete=1 ;; esac; }

  # due event
  if [ "$pulls_ok" = 0 ]; then
    add unverifiable:pulls
  elif [ "$scope" = release ]; then
    if ! pr_merged_release "$item"; then
      if [ "$(issue_state "$item")" = closed ]; then has_disposition "$path" || add closed-unmerged
      else add not-due; fi
    fi
  elif ! pr_merged_item "$item"; then
    case "$(issue_state "$item")" in
      closed) has_disposition "$path" || add closed-unmerged ;;
      open) add not-due ;;
      *) add unverifiable:issue ;;
    esac
  fi

  case "$kind" in
    stash)
      if ! git -C "$top" stash list --format=%H > "$box/stashes" 2>/dev/null; then add unverifiable:stash
      elif ! has_line "$box/stashes" "$path"; then add unverifiable:missing
      elif ! has_disposition "$path"; then add stash; fi ;;
    scratch)
      if [ ! -d "$path" ]; then add unverifiable:missing; else
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path" "$canon_path"; then add active:lsof; fi
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || add active:owner-unverified
      fi ;;
    *)
      if [ ! -d "$path" ] || ! gd="$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null && printf x)" \
          || { gd="${gd%x}"; gd="${gd%?}"; has_ctl "$gd"; }; then
        add unverifiable:git
      else
        if d="$(git -C "$path" status --porcelain 2>/dev/null)"; then
          [ -z "$d" ] || add dirty
        else add unverifiable:status; fi
        if tips="$(git -C "$path" ls-remote --heads origin 2>/dev/null | cut -f1)"; then
          : > "$box/tips"
          for sha in $tips; do git -C "$path" cat-file -e "$sha^{commit}" 2>/dev/null && printf '%s\n' "$sha" >> "$box/tips"; done
          # shellcheck disable=SC2046
          if d="$(git -C "$path" rev-list HEAD --branches --not $(cat "$box/tips") 2>/dev/null)"; then
            [ -z "$d" ] || add local-commits
          else add unverifiable:rev-list; fi
        else add unverifiable:ls-remote; fi
        if [ "$pulls_ok" = 1 ]; then
          if refs="$(git -C "$path" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null)"; then
            # shellcheck disable=SC2086
            open_pr_for "$item" $refs
            case $? in 0) add open-pr ;; 1) ;; *) add unverifiable:pulls ;; esac
          else add unverifiable:git; fi
        fi
        if git -C "$path" stash list --format=%H > "$box/stashes" 2>/dev/null; then
          while IFS= read -r sha; do has_disposition "$sha" || { add stash; break; }; done < "$box/stashes"
        else add unverifiable:stash; fi
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path" "$canon_path"; then add active:lsof; fi
        find "$gd" -name '*.lock' > "$box/locks" 2>/dev/null || add unverifiable:lock
        [ ! -s "$box/locks" ] || add active:lock
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || add active:owner-unverified
      fi ;;
  esac
  if [ -z "$reasons" ]; then out+=("due $path item=#$item")
  else out+=("keep $path item=#$item reason=$reasons"); fi
}
while IFS= read -r l; do check_resource "$l"; done < "$box/res"

# --- 5. unrecorded: worktrees of this checkout and clones under --scan ----------------------
report_unrecorded() { # path
  has_ctl "$1" && { note "unrecorded path with a control character: $(printf '%s' "$1" | tr -c ' -~' '?')"; return 0; }
  local n; n="$(norm "$1")" || n="$1"
  [ "$n" = "$top_n" ] && return 0
  grep -qxF -- "$n" "$box/seen" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  out+=("unrecorded $1")
}
if [ "$log_failed" = 0 ]; then
  if [ "$wt_ok" = 1 ]; then
    while IFS= read -r w; do report_unrecorded "$w"; done < "$box/wts"
  fi
  origin="$(git -C "$top" remote get-url origin 2>/dev/null)"
  for s in ${scans[@]+"${scans[@]}"}; do
    [ -n "$s" ] && [ -d "$s" ] || continue
    for sub in "$s"/*/; do
      sub="${sub%/}"; [ -d "$sub" ] || continue
      [ "$(git -C "$sub" remote get-url origin 2>/dev/null)" = "$origin" ] && [ -n "$origin" ] || continue
      report_unrecorded "$sub"
    done
  done
fi

for l in ${out[@]+"${out[@]}"}; do
  case "$l" in
    'due '*) [ "$incomplete" = 0 ] && echo "$l" || echo "keep ${l#due } reason=unverifiable:run" ;;
    *) echo "$l" ;;
  esac
done
if [ "$incomplete" = 1 ]; then echo 'result=incomplete'; else echo 'result=complete'; fi
exit 0
