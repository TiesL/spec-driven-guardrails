#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree,
# scratch directory, stash): A68 / #726, #787. Read-only: gh GETs, git reads, lsof.
# No fetch, no ref update, no removal, no log write. Removal is the
# orchestrator's or the cleanup session's, from a `due` line (skills/role-contracts, Temporary role resources).
# A108 / #1065: check 6's owner clause does not apply to a resource whose item's PR is merged into main
# (scope=release: whose release PR is) or whose path a valid resource-disposition covers (its decision an https URL,
# never a placeholder); no other check is lifted.
# A clone record of the checkout the reporter runs in is kept with reason=self, not rejected. Check 3 also counts the
# tip of a merged PR's refs/pull/<n>/head, in a clone of this checkout's own origin only. The lock check skips
# <git dir>/sdg-runs and codex-role-tmp, except that a clone the launcher made at <git dir>/sdg-runs/<issue>/<run>/clone is
# read as part of the clone that holds it (A108 addendum 2): role-clone:dirty, role-clone:local-commits, role-clone:stash,
# role-clone:lock, or unverifiable:role-clone. It is read through a view that runs none of its own configuration.
# Extra output, never `due`: an `evidence` line after each unrecorded path, an `at-stake` and a `suggest` line after each
# closed-unmerged keep. One helper (git_evidence) serves recorded resources, unrecorded paths and the at-stake line.
# Every git call has optional locks off: a report never refreshes an index.
# A directory recorded under two spellings gets one verdict, the strictest: no due line for a directory that a keep line names.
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
export GIT_OPTIONAL_LOCKS=0   # no git call of this report may refresh or lock an index (git status does, unless told not to)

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
incomplete=0; out=(); nl=$'\n'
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
# The repository of this checkout. A PR number names a pull request only inside one repository, so the head of a merged PR
# counts as preserved work only in a clone of this same origin (check 3); another repository's refs/pull/<n>/head is no PR here.
origin="$(git -C "$top" remote get-url origin 2>/dev/null)"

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
pr_merged_item_main() { # n -> 0 when a feature|fix/<n>-* PR into main merged (a PR into a release branch lifts nothing)
  awk -F'\t' -v n="$1" '$3=="true" && $5=="main" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
pr_merged_number() { # n -> 0 when PR number n is merged, whatever its base
  awk -F'\t' -v n="$1" '$1==n && $3=="true" {f=1} END{exit !f}' "$box/prs"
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
  local l d c w
  while IFS= read -r l; do
    w="$(words_bad "${l#resource-disposition: }" 'path disposition decision')" || continue
    [ -z "$w" ] || continue
    c="$(kv "$l" decision)"
    case "$c" in https://?*) ;; *) continue ;; esac   # the decision is a URL: a placeholder (<URL>), TBD or an http value is none
    [ "$(kv "$l" path)" = "$1" ] || continue
    d="$(kv "$l" disposition)"
    case "$c$d" in *[\<\>]*) continue ;; esac            # an unfinished line still holds a <placeholder>
    case "$d" in
      archive:?*|patch:?*) return 0 ;;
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
owner_lifted() { # scope item path -> 0 when check 6's owner clause does not apply (A108 M3): merged into main, or a valid disposition
  { [ "$pulls_ok" = 1 ] && if [ "$1" = release ]; then pr_merged_release "$2"; else pr_merged_item_main "$2"; fi; } || has_disposition "$3"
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
has_removed() { # path -> 0 when a resource-removed: line names exactly this recorded path (anchored on path and head=)
  awk -v p="resource-removed: path=$1 head=" 'index($0, p) == 1 { f = 1 } END { exit !f }' "$box/removed"
}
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
    # A worktree that git no longer lists was removed. Only a resource-removed: line for it keeps the record valid, and
    # check_resource then hides it. Without that line the record stays invalid and the run incomplete (fail-closed; A108 M5).
    grep -qxF -- "$c" "$box/wts_n" || { [ ! -e "$p" ] && has_removed "$p"; } || return 1
    while IFS= read -r q; do
      [ "$q" != "$c" ] || continue
      ! is_within "$q" "$c" && ! is_within "$c" "$q" || return 1
    done < "$box/P"
    return 0
  fi
  while IFS= read -r q; do
    [ "$kind" = clone ] && [ "$c" = "$top_n" ] && [ "$q" = "$top_n" ] && continue   # the checkout this run is in: a self record (A108 D1)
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
: > "$box/seen"; : > "$box/verd"   # verd: one line per due or keep verdict, "<verdict> <canonical path> <path as recorded>", tab separated
shadowed() { # path as recorded -> 0 when a keep verdict names the same directory under another spelling (the end of the run)
  # Compared in shell, not in awk: an awk -v value has its backslash escapes processed, and invariant E wants the path exact.
  local v c s canon=''
  while IFS=$'\t' read -r v c s; do
    [ "$v" = due ] && [ "$s" = "$1" ] && canon="$c"
  done < "$box/verd"
  [ -n "$canon" ] || return 1
  while IFS=$'\t' read -r v c s; do
    if [ "$v" = keep ] && [ "$c" = "$canon" ] && [ "$s" != "$1" ]; then return 0; fi
  done < "$box/verd"
  return 1
}
git_dir_of() { # path -> its absolute git directory, exact; non-zero when git cannot read it or it has a control character
  local g; g="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  g="${g%x}"; g="${g%?}"
  ! has_ctl "$g" || return 1
  printf '%s' "$g"
}
glob_escape() { printf '%s' "$1" | sed 's/[][\*?]/\\&/g'; }   # a path inside a find -path pattern is compared exactly (invariant E)
# Role clones (A108 addendum 2): a clone that the launcher made at <git dir>/sdg-runs/<issue>/<run>/clone is part of the clone
# that holds it, and removing the clone removes it. It is untrusted input (a Codex role writes its own .git, and git runs the
# programs that a configuration names), so no git runs in it and no git reads its configuration. Git reads a view in the box:
# a copy of the pipeline clone's own config, copies of HEAD and index (cp -p: the index keeps its modification time, so a racily
# clean entry stays detectable), and links to the role clone's objects, refs and packed-refs. Anything that is not what
# git clone makes (a gitfile, a link, the wrong file type) is unverifiable, never clean.
rcg() { # view role-clone git-args... -> git on the view with the role clone as its work tree
  local v="$1" c="$2"; shift 2
  env -u GIT_DIR -u GIT_COMMON_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES \
    GIT_OPTIONAL_LOCKS=0 git --git-dir="$v" --work-tree="$c" -c core.fsmonitor=false "$@" </dev/null
}
rc_view() { # pipeline-git-dir role-clone view -> 0 when the view is built
  local gd="$1" g="$2/.git" f
  [ -f "$gd/config" ] && [ -d "$g" ] && [ ! -L "$g" ] || return 1
  for f in objects refs; do [ -d "$g/$f" ] && [ ! -L "$g/$f" ] || return 1; done
  [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ] || return 1
  for f in index packed-refs; do   # each is absent, or a regular file and no link
    { [ ! -e "$g/$f" ] && [ ! -L "$g/$f" ]; } || { [ -f "$g/$f" ] && [ ! -L "$g/$f" ]; } || return 1
  done
  mkdir "$3" && cp "$gd/config" "$3/config" && cp "$g/HEAD" "$3/HEAD" || return 1
  ln -s "$g/objects" "$3/objects" && ln -s "$g/refs" "$3/refs" || return 1
  [ ! -e "$g/index" ] || cp -p "$g/index" "$3/index" || return 1
  [ ! -e "$g/packed-refs" ] || ln -s "$g/packed-refs" "$3/packed-refs" || return 1
}
# Four questions per role clone, each with its own failure (rc_bad): is anything uncommitted, does it hold a commit that no
# preserved tip of check 3 holds, does it hold a stash, does its own git directory hold a lock (its codex-role-tmp is scratch).
# Sets rc_dirty, rc_commits, rc_stash and rc_lock to 1 when any role clone of the clone has it, and rc_bad to 1 when a probe failed.
rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_bad=0
role_clones() { # pipeline-git-dir pipeline-clone tips-ok -> reads every role clone of that git directory
  local gd="$1" p="$2" ok="$3" c v="$box/rcview" d t r
  rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_bad=0
  [ -d "$gd/sdg-runs" ] || return 0
  # -type d and find's own refusal to follow links: a link at <issue>, <run> or clone is ignored (nothing inside the clone is behind it)
  find "$gd/sdg-runs" -mindepth 3 -maxdepth 3 -name clone -type d -print0 > "$box/rcs" 2>/dev/null || { rc_bad=1; return 0; }
  while IFS= read -r -d '' c; do
    if has_ctl "$c"; then rc_bad=1; continue; fi   # not an exact path (invariant E)
    rm -rf "$v"
    if rc_view "$gd" "$c" "$v"; then
      if d="$(rcg "$v" "$c" status --porcelain --untracked-files=normal 2>/dev/null)"; then [ -z "$d" ] || rc_dirty=1; else rc_bad=1; fi
      if d="$(rcg "$v" "$c" for-each-ref --format='%(objectname)' refs/stash 2>/dev/null)"; then [ -z "$d" ] || rc_stash=1; else rc_bad=1; fi
      if [ "$ok" = 1 ]; then   # skipped when check 3 built no list: unverifiable:ls-remote holds the clone already
        # the pipeline clone's object store, with this role clone's objects added for the one command: a commit that was never fetched is seen too
        if t="$(rcg "$v" "$c" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" \
            && r="$(rcg "$v" "$c" for-each-ref --format='%(objectname)' refs/heads 2>/dev/null)" \
            && case "$c" in *:*) false ;; esac; then   # a path with a colon cannot be an alternate
          # shellcheck disable=SC2046,SC2086
          if d="$(GIT_ALTERNATE_OBJECT_DIRECTORIES="$c/.git/objects" git -C "$p" rev-list $t $r --not $(cut -f1 "$box/tips") 2>/dev/null </dev/null)"; then
            [ -z "$d" ] || rc_commits=1
          else rc_bad=1; fi
        else rc_bad=1; fi
      fi
    else rc_bad=1; fi
    if find "$c/.git" \( -path "$(glob_escape "$c/.git")/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/rcl" 2>/dev/null; then
      [ ! -s "$box/rcl" ] || rc_lock=1
    else rc_bad=1; fi
  done < "$box/rcs"
  rm -rf "$v"
}
# The git evidence of one path (A108 D5), one helper for recorded resources, unrecorded paths and the at-stake line.
# Sets ev (the reasons of checks 2-6 in their order, then the role-clone words, comma separated) and ev_unpushed, ev_dirty, ev_stash, ev_heldby.
# It never sets `incomplete`: a recorded resource adds each reason through its own add(), an unrecorded path never does.
# items: the work items to look for an open PR of (empty: those that the local wip/<n>-* branch names give);
# stake 1: also list what holds HEAD (held-by); note-pulls 1: an unreadable PR list is a reason of its own.
ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
evr() { ev="${ev:+$ev,}$1"; }
git_evidence() { # path canonical-path git-dir items stake note-pulls
  local p="$1" c="$2" gd="$3" items="$4" stake="$5" note_pulls="$6" d lines sha ref name n b refs r pr gp tips_ok=0 hit stashed same=0
  ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
  if d="$(git -C "$p" status --porcelain --untracked-files=normal 2>/dev/null)"; then   # check 2 (the mode is forced: no setting of the clone hides an untracked file)
    if [ -z "$d" ]; then ev_dirty=no; else ev_dirty=yes; evr dirty; fi
  else evr unverifiable:status; fi
  [ -n "$origin" ] && [ "$(git -C "$p" remote get-url origin 2>/dev/null)" = "$origin" ] && same=1   # a clone of this checkout's own origin
  # check 3: the tips that count are the remote heads and the heads of merged PRs (of this checkout's repository only), when they exist in the clone
  if lines="$(git -C "$p" ls-remote origin 'refs/heads/*' 'refs/pull/*/head' 2>/dev/null)"; then
    tips_ok=1; : > "$box/tips"
    while IFS=$'\t' read -r sha ref; do
      case "$ref" in
        refs/heads/*) name="${ref#refs/heads/}" ;;
        refs/pull/*/head) n="${ref#refs/pull/}"; n="${n%/head}"; name="pr$n"
          { [ "$pulls_ok" = 1 ] && [ "$same" = 1 ] && pr_merged_number "$n"; } || continue ;;
        *) continue ;;
      esac
      git -C "$p" cat-file -e "$sha^{commit}" 2>/dev/null && printf '%s\t%s\n' "$sha" "$name" >> "$box/tips"
    done <<< "$lines"
    # shellcheck disable=SC2046
    if d="$(git -C "$p" rev-list HEAD --branches --not $(cut -f1 "$box/tips") 2>/dev/null)"; then
      if [ -z "$d" ]; then ev_unpushed=0; else evr local-commits; ev_unpushed="$(printf '%s\n' "$d" | grep -c .)"; fi
    else evr unverifiable:rev-list; fi
  else evr unverifiable:ls-remote; fi
  if [ "$pulls_ok" = 1 ]; then   # check 4
    if refs="$(git -C "$p" for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null)"; then
      if [ -z "$items" ]; then
        for b in $refs; do
          case "$b" in wip/[0-9]*-*) n="${b#wip/}"; n="${n%%-*}"; case "$n" in *[!0-9]*) ;; *) items="$items $n" ;; esac ;; esac
        done
        [ -n "$items" ] || items=0
      fi
      pr=1
      for n in $items; do
        # shellcheck disable=SC2086
        open_pr_for "$n" $refs; r=$?
        case $r in 0) pr=0; break ;; 1) ;; *) pr=2; break ;; esac
      done
      case $pr in 0) evr open-pr ;; 2) evr unverifiable:pulls ;; esac
    else evr unverifiable:git; fi
  elif [ "$note_pulls" = 1 ]; then evr unverifiable:pulls; fi
  if git -C "$p" stash list --format=%H > "$box/stashes" 2>/dev/null; then   # check 5
    ev_stash=0; stashed=0
    while IFS= read -r sha; do
      ev_stash=$((ev_stash + 1))
      [ "$stashed" = 1 ] || has_disposition "$sha" || stashed=1
    done < "$box/stashes"
    [ "$stashed" = 0 ] || evr stash
  else evr unverifiable:stash; fi
  if [ "$lsof_ok" = 0 ]; then evr unverifiable:lsof; elif cwd_under "$p" "$c"; then evr active:lsof; fi   # check 6
  gp="$(glob_escape "$gd")"
  find "$gd" \( -path "$gp/sdg-runs" -o -path "$gp/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/locks" 2>/dev/null || evr unverifiable:lock
  [ ! -s "$box/locks" ] || evr active:lock
  # the launcher's role clones inside this clone: one word each however many clones give it; after the lock check, before the owner clause
  role_clones "$gd" "$p" "$tips_ok"
  [ "$rc_dirty" = 0 ] || evr role-clone:dirty
  [ "$rc_commits" = 0 ] || evr role-clone:local-commits
  [ "$rc_stash" = 0 ] || evr role-clone:stash
  [ "$rc_lock" = 0 ] || evr role-clone:lock
  [ "$rc_bad" = 0 ] || evr unverifiable:role-clone
  if [ "$stake" = 1 ] && [ "$tips_ok" = 1 ]; then   # what already holds HEAD: remote heads by name, merged PRs as pr<N>
    hit=''
    while IFS=$'\t' read -r sha name; do
      [ -n "$sha" ] || continue
      git -C "$p" merge-base --is-ancestor HEAD "$sha" 2>/dev/null && hit="${hit:+$hit,}$name"
    done < "$box/tips"
    ev_heldby="${hit:-none}"
  fi
}
check_resource() { # one resource: line
  local line="$1" kind path owner agent item scope reasons="" gd r stake=0
  kind="$(kv "$line" kind)"; path="$(kv "$line" path)"; owner="$(kv "$line" session)"
  agent="$(kv "$line" agent)"; item="$(kv "$line" item)"; item="${item#\#}"; scope="$(kv "$line" scope)"
  ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
  if ! validate_record "$line"; then
    note "resource record rejected (invalid $bad_field): $(printf '%s' "$line" | tr -c ' -~' '?')"
    return 0
  fi
  printf '%s\n' "$canon_path" >> "$box/seen"
  has_removed "$path" && return 0
  # the clone this run is in: kept, said so, before any due event (A108 D1); the orchestrator cannot remove it
  if [ "$kind" = clone ] && [ "$canon_path" = "$top_n" ]; then
    out+=("keep $path item=#$item reason=self"); printf 'keep\t%s\t%s\n' "$canon_path" "$path" >> "$box/verd"; return 0
  fi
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
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || owner_lifted "$scope" "$item" "$path" || add active:owner-unverified
      fi ;;
    *)
      if [ ! -d "$path" ] || ! gd="$(git_dir_of "$path")"; then
        add unverifiable:git
      else
        case ",$reasons," in *,closed-unmerged,*) stake=1 ;; esac
        git_evidence "$path" "$canon_path" "$gd" "$item" "$stake" 0
        while IFS= read -r r; do [ -z "$r" ] || add "$r"; done <<< "${ev//,/$nl}"
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || owner_lifted "$scope" "$item" "$path" || add active:owner-unverified
      fi ;;
  esac
  if [ -z "$reasons" ]; then out+=("due $path item=#$item"); printf 'due\t%s\t%s\n' "$canon_path" "$path" >> "$box/verd"
  else
    out+=("keep $path item=#$item reason=$reasons"); printf 'keep\t%s\t%s\n' "$canon_path" "$path" >> "$box/verd"
    case ",$reasons," in   # what is at stake and the line to complete, never a due line (A108 D5)
      *,closed-unmerged,*)
        case "$kind" in clone|worktree) out+=("at-stake $path item=#$item unpushed=$ev_unpushed dirty=$ev_dirty stash=$ev_stash held-by=$ev_heldby") ;; esac
        out+=("suggest resource-disposition: path=$path disposition=<archive:<ref>|patch:<path>|discard> decision=<URL>") ;;
    esac
  fi
}
while IFS= read -r l; do check_resource "$l"; done < "$box/res"

# --- 5. unrecorded: worktrees of this checkout, clones and other directories under --scan ------
# Each is reported with one evidence line (A108 D5). Evidence is advice, never a removal reason: it never ends the run incomplete.
group_of() { # path -> its base name without the last - or . separated token; the whole name when no token is left
  local b="${1##*/}" g
  g="${b%[-.]*}"
  if [ -n "$g" ]; then printf '%s' "$g"; else printf '%s' "$b"; fi
}
is_checkout() { # dir -> 0 when the top level of the git checkout holding it is the directory itself, both exact
  local t a b
  t="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null && printf x)" || return 1
  t="${t%x}"; t="${t%?}"
  a="$(norm "$t")" || return 1
  b="$(norm "$1")" || return 1
  [ "$a" = "$b" ]
}
report_unrecorded() { # path kind(worktree|clone|directory)
  has_ctl "$1" && { note "unrecorded path with a control character: $(printf '%s' "$1" | tr -c ' -~' '?')"; return 0; }
  local n reasons=none gd; n="$(norm "$1")" || n="$1"
  [ "$n" = "$top_n" ] && return 0
  grep -qxF -- "$n" "$box/seen" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  out+=("unrecorded $1")
  if [ "$2" = directory ]; then   # no git evidence exists for it: only a process in it
    if [ "$lsof_ok" = 0 ]; then reasons=unverifiable:lsof; elif cwd_under "$1" "$n"; then reasons=active:lsof; fi
  elif gd="$(git_dir_of "$1")"; then
    git_evidence "$1" "$n" "$gd" '' 0 1
    [ -z "$ev" ] || reasons="$ev"
  else reasons=unverifiable:git; fi
  out+=("evidence $1 kind=$2 group=$(group_of "$1") reasons=$reasons")
}
if [ "$log_failed" = 0 ]; then
  if [ "$wt_ok" = 1 ]; then
    while IFS= read -r w; do report_unrecorded "$w" worktree; done < "$box/wts"
  fi
  for s in ${scans[@]+"${scans[@]}"}; do
    [ -n "$s" ] && [ -d "$s" ] || continue
    for sub in "$s"/*/; do
      sub="${sub%/}"; [ -d "$sub" ] || continue
      mine=0; [ -n "$origin" ] && [ "$(git -C "$sub" remote get-url origin 2>/dev/null)" = "$origin" ] && mine=1
      if has_ctl "$sub"; then   # not an exact path: dropped; only a clone of this origin ends the run incomplete, as before
        if [ "$mine" = 1 ]; then report_unrecorded "$sub" clone
        else echo "role-resources.sh: unrecorded directory with a control character: $(printf '%s' "$sub" | tr -c ' -~' '?')" >&2; fi
      elif is_checkout "$sub"; then
        [ "$mine" = 1 ] && report_unrecorded "$sub" clone   # another project's checkout stays unlisted
      else report_unrecorded "$sub" directory; fi
    done
  done
fi

for l in ${out[@]+"${out[@]}"}; do
  case "$l" in
    'due '*)
      if [ "$incomplete" = 1 ]; then echo "keep ${l#due } reason=unverifiable:run"; continue; fi
      # One verdict per directory, the strictest (review r1): two records may spell one directory in two ways (/tmp, /private/tmp),
      # and a reader that matches the printed paths would not see that a keep line holds the directory a due line names. So a due
      # line is not printed for a directory that a keep line names under another spelling. The same spelling needs no help: the keep line is read next to it.
      sp="${l#due }"; sp="${sp%% item=#*}"
      shadowed "$sp" || echo "$l" ;;
    *) echo "$l" ;;
  esac
done
if [ "$incomplete" = 1 ]; then echo 'result=incomplete'; else echo 'result=complete'; fi
exit 0
