#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree,
# scratch directory, stash): A68 / #726. Read-only: gh GETs, git reads, lsof.
# No fetch, no ref update, no removal, no log write. Removal is the
# orchestrator's, from a `due` line (skills/role-contracts, Temporary role resources).
set -uo pipefail
export LC_ALL=C

usage() { echo 'usage: role-resources.sh --session <current session id> [--scan <dir>]... <issue>...'; }

session='' ; scans='' ; issues=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --session) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; session="$2"; shift 2 ;;
    --scan) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; scans="$scans
$2"; shift 2 ;;
    --help|-h) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *[!0-9]*|'') usage >&2; exit 2 ;;
    *) issues="$issues $1"; shift ;;
  esac
done
[ -n "$session" ] && [ -n "$issues" ] || { usage >&2; exit 2; }

top="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo 'role-resources.sh: not inside a git checkout' >&2; exit 1; }
box="$(mktemp -d)" || exit 1
trap 'rm -rf "$box"' EXIT
incomplete=0
note() { echo "role-resources.sh: $*" >&2; incomplete=1; }

norm() { if [ -d "$1" ]; then (cd -P "$1" 2>/dev/null && pwd) || printf '%s' "$1"; else printf '%s' "$1"; fi; }
kv() { # line key -> value of key=value
  printf ' %s\n' "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p" | head -n 1
}
has_line() { grep -qxF -- "$2" "$1"; }

top_n="$(norm "$top")"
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
    grep '^resource: ' "$box/log.$n" >> "$box/res"
    grep '^resource-disposition: ' "$box/log.$n" >> "$box/disp"
    grep '^resource-removed: ' "$box/log.$n" >> "$box/removed"
    grep '^dispatch: ' "$box/log.$n" >> "$box/dispatch"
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
open_pr_for() { # item branches... -> 0 when an open PR matches the item pattern or a branch
  local item="$1" b; shift
  awk -F'\t' -v n="$item" '$2=="open" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs" && return 0
  for b in "$@"; do
    awk -F'\t' -v b="$b" '$2=="open" && $4==b {f=1} END{exit !f}' "$box/prs" && return 0
  done
  return 1
}

# --- 3. evidence sources ------------------------------------------------------------------
lsof_ok=0
if command -v lsof >/dev/null 2>&1; then
  # a failing or empty listing is unreadable, which counts as in use
  lsof -a -d cwd -Fn > "$box/lsof.raw" 2>/dev/null
  if [ -s "$box/lsof.raw" ]; then sed -n 's/^n//p' "$box/lsof.raw" > "$box/cwds" && lsof_ok=1; fi
fi
cwd_under() { # path -> 0 when a process cwd is at or under it
  local p="$1" q c
  q="$(norm "$p")"
  while IFS= read -r c; do
    case "$c" in "$p"|"$p"/*|"$q"|"$q"/*) return 0 ;; esac
  done < "$box/cwds"
  return 1
}
has_disposition() { # path -> 0 when a valid resource-disposition covers it
  local l d
  while IFS= read -r l; do
    [ "$(kv "$l" path)" = "$1" ] || continue
    d="$(kv "$l" disposition)"
    case "$d" in
      archive:*|patch:*) return 0 ;;
      discard) [ -n "$(kv "$l" decision)" ] && return 0 ;;
    esac
  done < "$box/disp"
  return 1
}
agent_returned() { grep -q "^dispatch: .*agent=$1\( \|\$\)" "$box/dispatch"; }

# --- 4. per recorded resource ---------------------------------------------------------------
: > "$box/seen"
check_resource() { # one resource: line
  local line="$1" kind path owner agent item scope reasons="" tips sha d gd
  kind="$(kv "$line" kind)"; path="$(kv "$line" path)"; owner="$(kv "$line" session)"
  agent="$(kv "$line" agent)"; item="$(kv "$line" item)"; item="${item#\#}"; scope="$(kv "$line" scope)"
  [ -n "$path" ] || return 0
  printf '%s\n' "$(norm "$path")" >> "$box/seen"
  grep -qF -- " path=$path " "$box/removed" 2>/dev/null && return 0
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
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path"; then add active:lsof; fi
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || add active:owner-unverified
      fi ;;
    *)
      if [ ! -d "$path" ] || ! gd="$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)"; then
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
          # shellcheck disable=SC2046
          open_pr_for "$item" $(git -C "$path" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null) && add open-pr
        fi
        if git -C "$path" stash list --format=%H > "$box/stashes" 2>/dev/null; then
          while IFS= read -r sha; do has_disposition "$sha" || { add stash; break; }; done < "$box/stashes"
        else add unverifiable:stash; fi
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path"; then add active:lsof; fi
        [ -z "$(find "$gd" -name '*.lock' 2>/dev/null | head -n 1)" ] || add active:lock
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || add active:owner-unverified
      fi ;;
  esac
  if [ -z "$reasons" ]; then printf 'due %s item=#%s\n' "$path" "$item"
  else printf 'keep %s item=#%s reason=%s\n' "$path" "$item" "$reasons"; fi
}
while IFS= read -r l; do check_resource "$l"; done < "$box/res"

# --- 5. unrecorded: worktrees of this checkout and clones under --scan ----------------------
report_unrecorded() { # path
  local n; n="$(norm "$1")"
  [ "$n" = "$top_n" ] && return 0
  grep -qxF -- "$n" "$box/seen" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  printf 'unrecorded %s\n' "$1"
}
if [ "$log_failed" = 0 ]; then
  if wl="$(git -C "$top" worktree list --porcelain 2>/dev/null)"; then
    printf '%s\n' "$wl" | sed -n 's/^worktree //p' | while IFS= read -r w; do echo "$w"; done > "$box/wts"
    while IFS= read -r w; do report_unrecorded "$w"; done < "$box/wts"
  else note 'git worktree list failed'; fi
  origin="$(git -C "$top" remote get-url origin 2>/dev/null)"
  printf '%s\n' "$scans" | while IFS= read -r s; do
    [ -n "$s" ] && [ -d "$s" ] || continue
    for sub in "$s"/*/; do
      sub="${sub%/}"; [ -d "$sub" ] || continue
      [ "$(git -C "$sub" remote get-url origin 2>/dev/null)" = "$origin" ] && [ -n "$origin" ] || continue
      echo "$sub"
    done
  done > "$box/scanfound"
  while IFS= read -r sub; do report_unrecorded "$sub"; done < "$box/scanfound"
fi

if [ "$incomplete" = 1 ]; then echo 'result=incomplete'; else echo 'result=complete'; fi
exit 0
