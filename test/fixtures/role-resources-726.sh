#!/usr/bin/env bash
# #726 / A68 helpers: fixture git world (bare origin, main checkout, scan dir),
# fake gh / lsof / git shim on PATH, reporter runner, verdict assertions.
# Sourced by test/cases/s736-s740. Bash 3.2-compatible.
# Needs: sandbox_create already ran, test/lib.sh sourced.

RR_SCRIPT="${RR_SCRIPT_UNDER_TEST:-$TEST_REPO_ROOT/role-resources.sh}"
RR_SESSION="S-current"
RR_REAL_GIT="$(command -v git)"
RR_REAL_FIND="$(command -v find)"
RR_REAL_AWK="$(command -v awk)"
RR_REAL_GREP="$(command -v grep)"
export RR_REAL_GIT RR_REAL_FIND RR_REAL_AWK RR_REAL_GREP

rr_init() { # builds $W: origin.git, main-checkout, scratch (scan dir), fix, bin
  W="$(cd -P "$SANDBOX" && pwd)/rr"
  ORIGIN="$W/origin.git"; MAIN="$W/main-checkout"; SCRATCH="$W/scratch"; FIX="$W/fix"
  mkdir -p "$SCRATCH" "$FIX" "$W/bin" "$W/wts"
  export RR726_FIXTURE="$FIX" RR_W="$W"
  git init -q --bare "$ORIGIN" && git -C "$ORIGIN" symbolic-ref HEAD refs/heads/main
  git clone -q "$ORIGIN" "$W/seed" 2>/dev/null
  ( cd "$W/seed" && git checkout -q -b main && echo base > f && git add f && git commit -qm base \
    && git push -q origin main && git push -q origin main:refs/heads/release/742-process-hygiene )
  git clone -q "$ORIGIN" "$MAIN" 2>/dev/null
  printf '#!/usr/bin/env bash\nexec python3 -I %q "$@"\n' "$TEST_REPO_ROOT/test/fixtures/role-resources-726-gh.py" > "$W/bin/gh"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-lsof.sh" "$W/bin/lsof"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-git.sh" "$W/bin/git"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-find.sh" "$W/bin/find"   # #787: fake find, pass-through unless RR_FIND_MODE=fail
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-787-awk.sh" "$W/bin/awk"   # #787 amendment 1: fake awk, pass-through unless RR_AWK_MODE is set
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-787-grep.sh" "$W/bin/grep"   # #787 amendment 2: fake grep, pass-through unless RR_GREP_MODE is set
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-1065-trash.sh" "$W/bin/trash"   # #1065, A108 addendum 9: the fake of `/usr/bin/trash -s -v <path>`; a call from the reporter would be logged too
  chmod +x "$W/bin/gh" "$W/bin/lsof" "$W/bin/git" "$W/bin/find" "$W/bin/awk" "$W/bin/grep" "$W/bin/trash"
  RR_PATH="$W/bin:$PATH"
  mkdir -p "$W/trash"; export RR_TRASH_DIR="$W/trash"; RR_TRASH_CMD="$W/bin/trash"; RR_TRASH_MODE=ok; export RR_TRASH_MODE   # the Trash of the fixture's volume (a fixture-owned directory; the real Trash is never touched)
  CLN_PENDING=""
  : > "$FIX/calls.jsonl"; : > "$FIX/witness.jsonl"; : > "$FIX/unsupported.jsonl"
  : > "$FIX/git-calls.txt"; : > "$FIX/lsof-calls.txt"; : > "$FIX/find-calls.txt"; : > "$FIX/git-ctx.txt"
  : > "$FIX/git-env.txt"; : > "$FIX/trash-calls.txt"   # #1065, A108 addenda 4 and 9: the shim's per-call configuration variables; every call of the Trash fake
  RR_PRS=""; RR_ISSUES=""; RR_FAILURE=""
  RR_LOGIN="orch-maintainer"; RR_USER_FAIL=""; RR_FOREIGN_LOGIN="mallory"  # gh api user: login, failure (A68 Addendum 1)
  RR_REPO="Fixture/repo-726"   # the repository that the fake service names and the reporter verifies (#1065, review round 17: a pull request's head repository is compared with it)
  rr_clone_dirs=""
}

rr_head() { "$RR_REAL_GIT" -C "$1" rev-parse HEAD; }

rr_clone() { # name -> clone of origin in the scan dir, on its own branch wip/726-<name>
  "$RR_REAL_GIT" clone -q "$ORIGIN" "$SCRATCH/$1" 2>/dev/null
  "$RR_REAL_GIT" -C "$SCRATCH/$1" checkout -q -b "wip/726-$1"
  echo "$SCRATCH/$1"
}

rr_commit() { "$RR_REAL_GIT" -C "$1" commit -q --allow-empty -m "${2:-work} in $(basename "$1")"; }

rr_record() { # issue kind path scope [owner-session] [agent] -> one resource: line in that issue's Pipeline log
  local issue="$1" kind="$2" path="$3" scope="$4" owner="${5:-$RR_SESSION}" agent="${6:-}" head
  case "$kind" in stash) head="$(rr_head "$MAIN")" ;; scratch) head="$(rr_head "$MAIN")" ;; *) head="$(rr_head "$path")" ;; esac
  rr_log "$issue" "resource: kind=$kind path=$path session=$owner${agent:+ agent=$agent} item=#$issue scope=$scope base=main head=$head created=2026-11-28T10:00:00Z"
}

rr_dispatch() { # agent -> the OR22 dispatch line after its size was edited in (tokens= and tools= present)
  printf 'dispatch: agent=%s role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k tools=12' "$1"
}
rr_rawrec() { # issue fields... -> "resource: <fields>" exactly as given (no defaults, no validation)
  local issue="$1"; shift
  rr_log "$issue" "resource: $*"
}

rr_log() { printf '%s\n' "$2" >> "$FIX/lines.$1"; RR_ISSUES="$RR_ISSUES $1"; }

rr_forge() { # issue line -> the line in a second "Pipeline log" comment by a foreign login (not the gh api user login)
  printf '%s\n' "$2" >> "$FIX/foreign.$1"; RR_ISSUES="$RR_ISSUES $1"
}

rr_pr() { # number state(open|closed) merged(yes|no) head base [head-repository]
  # #1065, review round 17 (`cleanup-pr-match-loses-head-repository`): the head lies in the verified repository (RR_REPO) unless owner/name names another one, a fork's.
  # The service then answers that repository as the head's (head.repo, head.user, head.label), the branch name unchanged.
  RR_PRS="$RR_PRS$1|$2|$3|$4|$5|${6:-}
"
}
rr_issue() { RR_ISSUES="$RR_ISSUES $1"; printf '%s %s\n' "$1" "$2" >> "$FIX/issue-states"; } # issue open|closed

rr_world() { # (re)writes world.json from the collected lines, PRs and issue states
  # #1065, A108 addendum 3: the clone URL that `gh api repos/{owner}/{repo}` answers is the fixture origin unless RR_CLONE_URL says
  # otherwise (set and empty: an empty answer); RR_REPO_FAIL makes that one read fail. Both come from the caller's environment.
  RR_PRS_DATA="$RR_PRS" RR_FAILURE_DATA="$RR_FAILURE" RR_LOGIN_DATA="$RR_LOGIN" RR_USER_FAIL_DATA="$RR_USER_FAIL" RR_REPO_DATA="${RR_REPO:-Fixture/repo-726}" \
    RR_FOREIGN_DATA="$RR_FOREIGN_LOGIN" RR_CLONE_URL_DATA="${RR_CLONE_URL-$ORIGIN}" RR_REPO_FAIL_DATA="${RR_REPO_FAIL:-}" python3 -I - "$FIX" <<'PY'
import json, os, sys
from pathlib import Path
fix = Path(sys.argv[1])
pages, issues = {}, {}
for f in sorted(fix.glob('lines.*')):
    n = f.name.split('.', 1)[1]
    log = 'Pipeline log\n\n' + f.open(newline='').read()   # newline='': a CR in a line reaches the reporter (#787 C3)
    decoy = ('Unrelated comment, not the Pipeline log.\n'
             'resource: kind=clone path=%s/scratch/decoy-comment session=S-current item=#%s scope=item '
             'base=main head=%s created=2026-11-28T10:00:00Z\n' % (os.environ.get('RR_W', ''), n, '0' * 40))
    pages[n] = [[{'id': 1, 'body': decoy}], [{'id': 2, 'body': log}]]
for f in sorted(fix.glob('foreign.*')):
    n = f.name.split('.', 1)[1]
    pages.setdefault(n, [[], []])[-1].append(
        {'id': 3, 'login': os.environ['RR_FOREIGN_DATA'], 'body': 'Pipeline log\n\n' + f.open(newline='').read()})
for f in sorted(fix.glob('comment.*')):   # #1065: further comments of the same login (the cleanup session's own; new comments only)
    n = f.name.split('.')[1]
    pages.setdefault(n, [[], []])[-1].append({'id': 4, 'body': f.open(newline='').read()})
for f in sorted(fix.glob('fcomment.*')):   # #1065, A108 addendum 4: further comments of the foreign login, under the heading the caller chose
    n = f.name.split('.')[1]
    pages.setdefault(n, [[], []])[-1].append(
        {'id': 5, 'login': os.environ['RR_FOREIGN_DATA'], 'body': f.open(newline='').read()})
state = fix / 'issue-states'
if state.exists():
    for line in state.read_text().split('\n'):
        if line.strip():
            n, s = line.split()
            issues[n] = {'state': s}
prs = []
for line in os.environ['RR_PRS_DATA'].split('\n'):
    if line.strip():
        parts = line.split('|')   # number|state|merged|head|base and, since review round 17 of #1065, the head's repository (empty: the verified one)
        num, st, merged, head, base = parts[:5]
        prs.append({'number': int(num), 'state': st, 'merged': merged == 'yes', 'head': head, 'base': base,
                    'head_repo': parts[5] if len(parts) > 5 else ''})
(fix / 'world.json').write_text(json.dumps({
    'repo': os.environ.get('RR_REPO_DATA') or 'Fixture/repo-726', 'pages': pages, 'issues': issues, 'prs': prs,
    'failure': os.environ.get('RR_FAILURE_DATA', ''),
    'clone_url': os.environ.get('RR_CLONE_URL_DATA', ''), 'repo_failure': bool(os.environ.get('RR_REPO_FAIL_DATA')),
    'login': os.environ.get('RR_LOGIN_DATA', ''), 'user_failure': bool(os.environ.get('RR_USER_FAIL_DATA'))}))
PY
}

rr_gh_repo_field() { # jq-expression -> what the fake service answers for the repository that the reporter verifies (`gh api repos/{owner}/{repo}`): a premise reads the service, never the fixture's own variables
  rr_world
  "$W/bin/gh" api 'repos/{owner}/{repo}' --jq "$1" 2>/dev/null
}
rr_gh_pr_field() { # number jq-expression -> what the fake service answers for one pull request in the list the reporter reads (REST, every state, every page)
  rr_world
  "$W/bin/gh" api 'repos/{owner}/{repo}/pulls?state=all&per_page=100' --paginate --jq ".[] | select(.number == $1) | $2" 2>/dev/null
}

rr_path_without() { # tool-to-omit -> PATH dir with the usual tools, fakes, and without that tool
  local omit="$1" bin="$W/path-without-$1" t p
  mkdir -p "$bin"
  for t in bash sh env python3 jq find sort head tail mktemp rm cat dirname basename tr grep egrep sed awk chmod \
    mkdir cp mv ls readlink realpath cut wc uniq xargs printf sleep date tee diff cmp touch ln stat id uname tar \
    expr test cksum shasum perl od; do
    [ "$t" = "$omit" ] && continue
    p="$(command -v "$t" 2>/dev/null)" && ln -sf "$p" "$bin/$t"
  done
  for t in gh lsof git find awk grep; do [ "$t" = "$omit" ] || ln -sf "$W/bin/$t" "$bin/$t"; done
  [ "$omit" = git ] || true
  echo "$bin"
}

# --- #1065 / A108 addendum 10 (Decision 143): the session list that the outside caller hands the reporter ---------------------------------
# The caller supplies a fresh list of the live sessions' working directories (`--sessions <file>`, one absolute directory per line; an empty
# file read successfully is an empty list). The fixture is the session-list Seam: RR_SESSIONS holds the directories (one per line, default
# none), RR_SESSIONS_MODE how rr_run hands the list over: ok (the default; the file is rewritten from RR_SESSIONS on EVERY run, so a hook
# between two reports can change what the second one sees), omit (no --sessions argument), missing (a file that is not there), unreadable (a
# file with no read permission), malformed-relative (a line that is no absolute path), malformed-control (a path with an ESC byte) or
# malformed-nul (a line that holds a NUL byte, which a shell conversion would drop silently).
# The build that has no --sessions yet (its usage text does not name it) is run WITHOUT the argument: its old-design arms then fail on their
# own assertion, not on a usage error, and every arm that holds for both designs stays green on it.
RR_SESSIONS=""; RR_SESSIONS_MODE=ok; RR_SESS_ARGS=()
rr_sessions_supported() { # -> 0 when the reporter under test names --sessions in its usage text (the interface of addendum 10)
  local h; h="$("$RR_SCRIPT" --help 2>/dev/null)"
  case "$h" in *--sessions*) return 0 ;; esac
  return 1
}
rr_session_add() { local d nl=$'\n'; for d in "$@"; do RR_SESSIONS="${RR_SESSIONS:+$RR_SESSIONS$nl}$d"; done; }   # dir... -> a live session works in each
rr_session_clear() { RR_SESSIONS=""; }                                                                   # -> no session works anywhere
rr_enters_below_by_link() { # session-path folder -> 0 when the session's path names a directory STRICTLY BELOW the folder and reaches it only through a link (#1065, review round 17,
  # `cleanup-session-descendant-alias-misses-active-use`): the path is not spelled below the folder (its own spelling or its physical one), and neither it nor any of its lexical parents is the folder
  # (device and inode), so a walk of the path's own parents never meets the folder. Only a resolution of the WHOLE path, every link in it followed, shows that it works in the folder.
  local s="$1" f="$2" fp sp d
  fp="$(rr_phys "$f")"; sp="$(rr_phys "$s")"
  [ -n "$fp" ] && [ -n "$sp" ] || return 1
  case "$sp" in "$fp"/*) ;; *) return 1 ;; esac                       # it resolves to a directory strictly below the folder
  case "$s" in "$f"|"$f"/*|"$fp"|"$fp"/*) return 1 ;; esac             # and is not spelled below the folder
  d="$s"
  while :; do
    [ -n "$d" ] || d=/
    [ ! "$d" -ef "$f" ] || return 1                                    # a parent that is the folder would be found by the walk of the parents
    [ "$d" != / ] || break
    d="${d%/*}"
  done
  return 0
}
rr_sessions_args() { # -> RR_SESS_ARGS: what hands the session list over for this run (nothing for a build without --sessions, or for mode omit)
  local f="$FIX/sessions.txt"
  RR_SESS_ARGS=()
  rr_sessions_supported || return 0
  rm -f "$f"
  case "${RR_SESSIONS_MODE:-ok}" in
    omit) return 0 ;;
    missing) RR_SESS_ARGS=(--sessions "$FIX/no-such-sessions.txt"); return 0 ;;
    malformed-relative) { [ -z "$RR_SESSIONS" ] || printf '%s\n' "$RR_SESSIONS"; printf 'relative/not/absolute\n'; } > "$f" ;;
    malformed-control) { [ -z "$RR_SESSIONS" ] || printf '%s\n' "$RR_SESSIONS"; printf '/tmp/with-escape-\033-byte\n'; } > "$f" ;;
    malformed-nul) { [ -z "$RR_SESSIONS" ] || printf '%s\n' "$RR_SESSIONS"; printf '/tmp/before-nul\0after-nul\n'; } > "$f" ;;
    unreadable|ok) { [ -z "$RR_SESSIONS" ] || printf '%s\n' "$RR_SESSIONS"; } > "$f"
      [ "${RR_SESSIONS_MODE:-ok}" != unreadable ] || chmod 000 "$f" ;;
    *) printf 'rr_sessions_args: unknown RR_SESSIONS_MODE %s\n' "$RR_SESSIONS_MODE" >&2; return 1 ;;
  esac
  RR_SESS_ARGS=(--sessions "$f")
}

rr_run() { # [--cwd dir] [--path PATH] args... -> $out (stdout) $err (stderr) $rc
  # The reporter runs with TMPDIR=${RR_TMPDIR:-$W} (A68 Addendum 2: clones and scratch directories must lie
  # strictly under the temporary directory or a --scan directory) and HOME=${RR_HOME:-$HOME}.
  # #1065, A108 addendum 10: --sessions <file> carries the session list of RR_SESSIONS (rr_sessions_args); a case that passes its own
  # --sessions or --help is run as given.
  local cwd="$MAIN" path="$RR_PATH" a own=""
  while [ $# -gt 0 ]; do
    case "$1" in --cwd) cwd="$2"; shift 2 ;; --path) path="$2"; shift 2 ;; *) break ;; esac
  done
  rr_world
  if [ ! -x "$RR_SCRIPT" ]; then
    out=""; err="role-resources.sh is missing or not executable"; rc=127
    return 0
  fi
  for a in "$@"; do case "$a" in --sessions|--help|-h) own=1 ;; esac; done
  RR_SESS_ARGS=(); [ -n "$own" ] || rr_sessions_args
  # #1065, A108 addendum 9 (falsifier 83): the reporter's standard output and standard error are kept byte for byte in $FIX/stdout and $FIX/stderr
  # (a command substitution drops a NUL and trailing newlines); $out and $err are their text as before.
  if [ -n "${RR_HOME_UNSET:-}" ]; then   # #787 C2: HOME unset in the reporter's environment
    ( cd "$cwd" && env -u HOME RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" "$RR_SCRIPT" ${RR_SESS_ARGS[@]+"${RR_SESS_ARGS[@]}"} "$@" >"$FIX/stdout" 2>"$FIX/stderr" ); rc=$?
  else
    ( cd "$cwd" && RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" HOME="${RR_HOME:-$HOME}" "$RR_SCRIPT" ${RR_SESS_ARGS[@]+"${RR_SESS_ARGS[@]}"} "$@" >"$FIX/stdout" 2>"$FIX/stderr" ); rc=$?
  fi
  out="$(cat "$FIX/stdout")"
  err="$(cat "$FIX/stderr")"
}

rr_verdict() { # path -> verdict lines whose second field is exactly that path
  printf '%s\n' "$out" | awk -v p="$1" '($1=="due"||$1=="keep"||$1=="unrecorded") && $2==p'
}
rr_reasons() { printf '%s\n' "$1" | sed -n 's/.* reason=\([^ ]*\).*/\1/p' | tr ',' '\n'; }
rr_has_reason() { # line token -> token or token:<detail>
  grep -Eq "^$2(:.*)?\$" <<< "$(rr_reasons "$1")"
}
rr_one() { # path desc -> verdict line in $line, fails unless exactly one
  local n; line="$(rr_verdict "$1")"
  n="$(printf '%s' "$line" | grep -c .)"
  if [ "$n" != 1 ]; then fail "$2 — expected one verdict line for $1, got $n (rc=$rc; stderr: $(printf '%s' "$err" | head -n 2))"; return 1; fi
}
expect_due() { rr_one "$1" "$2" || return 0; case "$line" in due\ *) ;; *) fail "$2 — expected due, got: $line" ;; esac; }
expect_keep() { # path token desc
  rr_one "$1" "$3" || return 0
  case "$line" in keep\ *) ;; *) fail "$3 — expected keep, got: $line"; return 0 ;; esac
  rr_has_reason "$line" "$2" || fail "$3 — reason $2 missing: $line"
}
expect_keep_not() { # path token desc: kept, but not for this reason (a keep for another reason is fine)
  rr_one "$1" "$3" || return 0
  case "$line" in
    due\ *) ;;
    keep\ *) rr_has_reason "$line" "$2" && fail "$3 — reason $2 must be absent: $line" ;;
    *) fail "$3 — unexpected verdict: $line" ;;
  esac
}
expect_keep_only() { # path token desc: kept for this one reason and no other (A108 addendum 9: a registered linked worktree or stash is kept trash:not-movable-intact, its other evidence clean)
  rr_one "$1" "$3" || return 0
  case "$line" in keep\ *) ;; *) fail "$3 — expected keep ... reason=$2 only, got: ${line//"$W"/…}"; return 0 ;; esac
  [ "$(rr_reasons "$line" | tr '\n' ',')" = "$2," ] || fail "$3 — expected the only reason $2, got: ${line//"$W"/…}"
}
expect_unrecorded() { rr_one "$1" "$2" || return 0; case "$line" in unrecorded*) ;; *) fail "$2 — expected unrecorded, got: $line" ;; esac; }
expect_no_line() { [ -z "$(rr_verdict "$1")" ] || fail "$2 — unexpected verdict line: $(rr_verdict "$1")"; }
expect_result() { # complete|incomplete desc
  local n; n="$(printf '%s\n' "$out" | grep -cx "result=$1")"
  [ "$n" = 1 ] || fail "$2 — expected one 'result=$1' line (rc=$rc; stderr: $(printf '%s' "$err" | head -n 2))"
  if [ "$1" = incomplete ] && grep -q '^due ' <<< "$out"; then   # #787 amendment 4 F: an incomplete run prints no due line
    fail "$2 — a due line in an incomplete run: $(grep '^due ' <<< "$out" | head -n 1)"
  fi
}
expect_rc() { [ "$rc" = "$1" ] || fail "$2 — exit $rc, expected $1 (stderr: $(printf '%s' "$err" | head -n 2))"; }
expect_rejected() { # path desc [stderr-needle]: a record that does not validate (A68 Addendum 2): no stdout line names the path, stderr names path=<needle> (default the path; unprintable bytes are shown as ?), result incomplete
  if grep -qF -- "$1" <<< "$out"; then fail "$2 — a stdout line names $1: $(grep -F -- "$1" <<< "$out" | head -n 1)"; fi
  grep -qF -- "path=${3:-$1}" <<< "$err" || fail "$2 — stderr does not name path=${3:-$1} (stderr: $(printf '%s' "$err" | head -n 2))"
  expect_result incomplete "$2"
}
expect_rejected_not_due() { # path desc: as expect_rejected, but a line that is not a due or keep verdict may name the path (an `unrecorded` line for a real worktree, the main checkout run from a linked worktree, or a scanned clone)
  [ -z "$(rr_verdict "$1" | grep -E '^(due|keep) ')" ] || fail "$2 — a due or keep line names $1: $(rr_verdict "$1" | head -n 1)"
  grep -qF -- "path=$1" <<< "$err" || fail "$2 — stderr does not name path=$1 (stderr: $(printf '%s' "$err" | head -n 2))"
  expect_result incomplete "$2"
}
expect_no_due() { grep -q '^due ' <<< "$out" && fail "$1 — a due line was printed: $(printf '%s\n' "$out" | grep '^due ')"; return 0; }
expect_no_witness() { [ ! -s "$FIX/witness.jsonl" ] || fail "$1 — write call witnessed: $(head -n 1 "$FIX/witness.jsonl")"; }
expect_no_unsupported() { [ ! -s "$FIX/unsupported.jsonl" ] || fail "$1 — fake gh served no such read: $(head -n 1 "$FIX/unsupported.jsonl")"; }

# Denylist of git subcommands a read-only reporter must never run.
rr_git_write_calls() { # git-calls file -> offending lines
  # The subcommand is read after every leading global option: -C <x>, -c <x>, --git-dir=<x>, --work-tree=<x> and
  # --no-optional-locks, in any order (#1065, A108 addendum 2 N9: a call through --git-dir= was never judged).
  awk '
    { do { n = 0
           if (sub(/^-C [^ ]+ /, "")) n = 1
           else if (sub(/^-c [^ ]+ /, "")) n = 1
           else if (sub(/^--git-dir=[^ ]+ /, "")) n = 1
           else if (sub(/^--work-tree=[^ ]+ /, "")) n = 1
           else if (sub(/^--no-optional-locks /, "")) n = 1
         } while (n)
      cmd=$1; sub0=$2 }
    cmd ~ /^(fetch|pull|push|commit|add|rm|reset|clean|checkout|switch|restore|merge|rebase|cherry-pick|tag|gc|prune|update-ref|init|clone|apply|am|revert|mv|notes|replace|pack-refs|repack|maintenance)$/ { print; next }
    cmd=="stash" && sub0!="list" && sub0!="show" { print; next }
    cmd=="worktree" && sub0!="list" { print; next }
    cmd=="branch" && $0 ~ / (-d|-D|-m|-M|-c|-C|-f|--delete|--move|--copy|--force|--set-upstream-to|--unset-upstream)( |$)/ { print; next }
    cmd=="remote" && sub0!="get-url" && sub0!="show" && sub0!="-v" && sub0!="" { print; next }
    cmd=="config" && $0 !~ / (--get|--get-all|--list|-l|--get-regexp)( |$)/ { print; next }
  ' "$1"
}

rr_snapshot() { # prints a stable text snapshot of everything the reporter must not change
  local d
  {
    echo "origin: $("$RR_REAL_GIT" -C "$ORIGIN" for-each-ref)"
    for d in "$MAIN" "$SCRATCH"/* "$W"/wts/* "$W"/extra/*; do
      [ -e "$d" ] || continue
      echo "== $d"
      if [ -e "$d/.git" ]; then
        "$RR_REAL_GIT" -C "$d" for-each-ref
        "$RR_REAL_GIT" -C "$d" stash list
        "$RR_REAL_GIT" -C "$d" status --porcelain=v1 --ignored
        "$RR_REAL_GIT" -C "$d" worktree list --porcelain
        (cd "$d" && find .git -type f | sort)
      fi
      (cd "$d" && find . -path ./.git -prune -o -type f -print | sort | xargs cksum 2>/dev/null)
    done
  }
}

# --- #1065 / A108 addendum 1 (M5): PR heads, the cleanup session's comments, the manager's duty as a harness ----------
# Additive: nothing above changes. The comment store and the cleaner only append; the fake gh has no edit call.

rr_pr_head() { # clone n [sha] -> the clone's HEAD (or sha) becomes refs/pull/<n>/head of the fixture origin; nothing else changes
  "$RR_REAL_GIT" -C "$1" push -q origin "${3:-HEAD}:refs/pull/$2/head"
}
rr_push_ref() { # clone name [sha] -> the clone's HEAD (or sha) becomes refs/heads/<name> of the fixture origin
  "$RR_REAL_GIT" -C "$1" push -q origin "${3:-HEAD}:refs/heads/$2"
}
rr_origin_ref_delete() { # ref -> removes one ref from the fixture origin (the branch deletion of a squash merge)
  "$RR_REAL_GIT" -C "$ORIGIN" update-ref -d "$1"
}

rr_comment() { # issue heading line... -> a further comment of the same login (a new comment, never an edit of an earlier one)
  local issue="$1" heading="$2" f; shift 2
  RR_COMMENT_N=$(( ${RR_COMMENT_N:-0} + 1 ))
  f="$FIX/comment.$issue.$RR_COMMENT_N"
  { printf '%s\n\n' "$heading"; [ "$#" -eq 0 ] || printf '%s\n' "$@"; } > "$f"
  RR_ISSUES="$RR_ISSUES $issue"
}
rr_cleanup_comment() { # issue session line... -> the cleanup session's comment, headed "Pipeline log (cleanup, session <id>)"
  local issue="$1" sess="$2"; shift 2
  rr_comment "$issue" "Pipeline log (cleanup, session $sess)" "$@"
}

rr_pr_state() { # n state(open|closed) merged(yes|no) -> a later event: the PR with that number changes state in the world
  RR_PRS="$(printf '%s' "$RR_PRS" | sed "s#^$1|[a-z]*|[a-z]*|#$1|$2|$3|#")"$'\n'
}

rr_record_of() { # path [item] -> the resource: line of the fixture store that names path= (the record of that resource); with an item, the one of THAT item
  # #1065, review round 17 (`cleanup-reused-path-receipt-borrows-head`): one folder can be registered under several items, each with the head of ITS registration. A lookup by the
  # path alone returns the first of them, so every later registration of the folder borrowed its head. Whoever states a registration's head (a receipt, rr_cap) names the item.
  local f l
  for f in "$FIX"/lines.* "$FIX"/comment.*; do   # a record may sit in the first Pipeline log comment or in a further one
    [ -e "$f" ] || continue
    while IFS= read -r l; do
      case "$l" in "resource: "*" path=$1 "*) ;; *) continue ;; esac
      if [ -n "${2:-}" ]; then case "$l" in *" item=#$2 "*|*" item=#$2") ;; *) continue ;; esac; fi
      printf '%s\n' "$l"; return 0
    done < "$f"
  done
  return 1
}

rr_attached() { # path kind -> the lines of $out that start with <kind> and sit between the verdict line of path and the next verdict line
  printf '%s\n' "$out" | awk -v p="$1" -v k="$2" '
    $1 == "due" || $1 == "keep" || $1 == "unrecorded" { cur = ($2 == p); next }
    /^result=/ { cur = 0; next }
    cur && $1 == k { print }'
}

# --- #1065 / A108 addendum 9: the cleanup moves a resource to the Trash (the Trash seam, identity reads, receipts) -----------------------
rr_enc() { # text -> the text with every byte outside the registry's path alphabet percent-encoded (a space is %20, a percent sign %25)
  python3 -I -c '
import sys
ok = set(b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._/+@-")
print("".join(chr(c) if c in ok else "%%%02X" % c for c in sys.argv[1].encode("utf-8", "surrogateescape")))' "$1"
}
rr_ident() { # path -> <device>:<inode> of what the path names (a link is followed); empty when it cannot be read
  python3 -I -c '
import os, sys
try:
    s = os.stat(sys.argv[1])
except OSError:
    sys.exit(1)
print("%d:%d" % (s.st_dev, s.st_ino))' "$1" 2>/dev/null
}
rr_phys() { ( cd -P "$1" 2>/dev/null && pwd -P ); }                                             # dir -> its physical absolute path; empty when it is not there
rr_head_of() { "$RR_REAL_GIT" -C "$1" rev-parse --verify -q 'HEAD^{commit}' 2>/dev/null; }     # clone -> its full current commit; empty when it cannot be read
rr_trash_n() { local n; n="$(wc -l < "$FIX/trash-calls.txt")"; echo "${n// /}"; }              # -> the number of calls that the Trash fake logged
rr_records_of_ident() { # device:inode -> "<issue> <recorded path>" for every clone or scratch record of the store whose directory has that identity (one process, whatever the store holds)
  python3 -I - "$1" "$FIX" <<'PY'
import glob, os, re, sys
want, fix = sys.argv[1], sys.argv[2]
for f in sorted(glob.glob(fix + '/lines.*')) + sorted(glob.glob(fix + '/comment.*')):
    try:
        text = open(f, newline='').read()
    except OSError:
        continue
    for line in text.split('\n'):
        if not (line.startswith('resource: kind=clone ') or line.startswith('resource: kind=scratch ')):
            continue
        m = re.search(r' path=(\S+) ', line)
        i = re.search(r' item=#(\d+)', line)
        if not m or not i:
            continue
        try:
            s = os.stat(m.group(1))
        except OSError:
            continue
        if '%d:%d' % (s.st_dev, s.st_ino) == want:
            print('%s %s' % (i.group(1), m.group(1)))
PY
}
rr_state() { # path -> present, absent or unknown: the state of the directory entry itself (a link is an entry, never followed)
  # `[ -e ]` and `[ -L ]` are both false when the lookup FAILS (a parent that cannot be searched, a path that is too long), so a test of them is no proof of absence.
  # Only ENOENT and ENOTDIR (an ancestor is no directory) show an entry that is certainly not there; every other error leaves the state unknown (A108 addendum 9, Removal 3:
  # "Treat permission/lookup errors separately from confirmed absence").
  python3 -I -c '
import errno, os, sys
try:
    os.lstat(sys.argv[1])
except OSError as e:
    print("absent" if e.errno in (errno.ENOENT, errno.ENOTDIR) else "unknown")
else:
    print("present")' "$1"
}
rr_records_under() { # physical-dir -> one line per clone or scratch record of the store whose directory lies strictly inside dir: <issue> TAB <recorded path> TAB <physical path> TAB <device:inode> TAB <path inside dir> TAB <kind>
  # Such a record is a covered path: it travels with the folder that holds it, and it is its own registration (its own item, its own receipt, its own hold).
  python3 -I - "$1" "$FIX" <<'PY'
import glob, os, re, sys
top, fix = sys.argv[1].rstrip('/'), sys.argv[2]
seen = set()
for f in sorted(glob.glob(fix + '/lines.*')) + sorted(glob.glob(fix + '/comment.*')):
    try:
        text = open(f, newline='').read()
    except OSError:
        continue
    for line in text.split('\n'):
        m = re.match(r'resource: kind=(clone|scratch) ', line)
        p = re.search(r' path=(\S+) ', line)
        i = re.search(r' item=#(\d+)', line)
        if not (m and p and i):
            continue
        try:
            phys = os.path.realpath(p.group(1))
            s = os.stat(phys)
        except OSError:
            continue
        key = (i.group(1), p.group(1))
        if key in seen or not phys.startswith(top + '/') or not os.path.isdir(phys):
            continue
        seen.add(key)
        print('\t'.join([i.group(1), p.group(1), phys, '%d:%d' % (s.st_dev, s.st_ino), phys[len(top) + 1:], m.group(1)]))
PY
}
rr_receipt() { # path -> the resource-removed: line(s) of the cleanup comments that name exactly this record path
  local f
  for f in "$FIX"/comment.*; do [ -e "$f" ] && grep -F -- "resource-removed: path=$(rr_enc "$1") " "$f"; done
  return 0
}
rr_field() { # line name -> the value of one name=value field of a log line
  sed -n "s/.* $2=\\([^ ]*\\).*/\\1/p" <<<" $1"
}
rr_receipt_line() { # path head head-source trash-destination device:inode [moved] [source] -> a well-formed resource-removed: line (path, destination and source already encoded by the caller)
  # A108 addendum 10: head= is the last valid commit the registration recorded (40 hex), unknown when none is available, none for a non-Git scratch directory;
  # head-source= says where it came from: registry, unknown or none. A head-source of - writes the line of the older grammar (no head-source= word), which stays readable as history.
  local hsf=" head-source=$3"
  [ "$3" != - ] || hsf=""
  printf 'resource-removed: path=%s head=%s%s moved=%s trash=%s identity=%s%s' "$1" "$2" "$hsf" "${6:-2026-12-20T22:00:00Z}" "$4" "$5" "${7:+ source=$7}"
}
rr_reg_head() { # recorded-path [item] -> "<head> <head-source>": what a receipt for this registration states (A108 addendum 10): the commit that the registration recorded (a full 40-hex id,
  # head-source registry), "unknown unknown" when the record holds none that is valid, "none none" for a scratch directory (not Git). The folder's own state when it moves is never read.
  # With an item it is the registration of THAT item (review round 17 of #1065: a folder that two items register at different heads has a head for each).
  local rec kind h
  rec="$(rr_record_of "$1" "${2:-}")" || { echo "unknown unknown"; return 0; }
  kind="$(sed -n 's/.* kind=\([^ ]*\).*/\1/p' <<<"$rec")"
  if [ "$kind" = scratch ]; then echo "none none"; return 0; fi
  h="$(rr_field "$rec" head)"
  case "$h" in *[!0-9a-f]*|'') echo "unknown unknown" ;; *) if [ "${#h}" = 40 ]; then echo "$h registry"; else echo "unknown unknown"; fi ;; esac
}
rr_pr_note() { # issue -> one line a PR of the world whose head names the item (feature/<n>-, fix/<n>-, release/<n>-): the state read from the hosting service, the merge commit when merged
  # (a PR whose head lies in another repository, a fork's, is no PR of the item: review round 17 of #1065)
  local num st mg hd bs hr any=""
  while IFS='|' read -r num st mg hd bs hr; do
    [ -n "$num" ] || continue
    [ -z "$hr" ] || [ "$hr" = "${RR_REPO:-Fixture/repo-726}" ] || continue
    case "$hd" in "feature/$1-"*|"fix/$1-"*|"release/$1-"*) ;; *) continue ;; esac
    any=1
    if [ "$mg" = yes ]; then printf 'PR #%s merged into %s, merge commit %040x\n' "$num" "$bs" $((0xfeed0000 + num))
    else printf 'PR #%s %s, not merged\n' "$num" "$st"; fi
  done <<<"$RR_PRS"
  [ -n "$any" ] || printf 'no PR found for item #%s\n' "$1"
}
rr_due_line() { # path issue report -> 0 when the report has a due line for exactly this path and this item (fields after item=#<n> do not matter)
  local l
  while IFS= read -r l; do
    case "$l" in "due $1 item=#$2"|"due $1 item=#$2 "*) return 0 ;; esac
  done <<<"$3"
  return 1
}
rr_cleaner_post() { # -> posts the receipts that rr_cleaner retained after a failed comment write (CLN_POST_FAIL); the same receipt, never the move
  local l i s r
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    i="${l%% *}"; r="${l#* }"; s="${r%% *}"; r="${r#* }"
    rr_cleanup_comment "$i" "$s" "$r"
  done <<<"$CLN_PENDING"
  CLN_PENDING=""
}

# Shared reads of the Trash seam (RR_CASE names the case in a failure message; the Trash fake logs one line a call, rr_trash_n counts them).
RR_CASE="${RR_CASE:-S????}"
rr_dec() { local s="${1//\\/\\\\}"; printf '%b' "${s//%/\\x}"; }   # a percent-encoded log field -> its bytes
rr_calls_since() { tail -n "+$(( $1 + 1 ))" "$FIX/trash-calls.txt"; }   # mark -> the Trash calls made after the mark, in order (a mark is the value of rr_trash_n)
rr_called() { grep -qxF -- "-s -v $1" "$FIX/trash-calls.txt"; }   # a Trash call with exactly these arguments was made
rr_never_called() { # path desc -> a failure when the Trash was called with the physical path of this one
  local q; q="$(rr_phys "$1")"; [ -z "$q" ] || ! rr_called "$q" || fail "$RR_CASE — $2: the Trash was called on $1"
}
rr_zero_since() { local n=$(( $(rr_trash_n) - $1 )); [ "$n" = 0 ] || fail "$RR_CASE — $2: $n Trash call(s): $(rr_calls_since "$1" | tr '\n' '|')"; }   # mark desc
rr_one_since() { # mark src desc -> exactly one Trash call after the mark, its arguments exactly -s -v <physical source>
  local n=$(( $(rr_trash_n) - $1 ))
  [ "$n" = 1 ] || { fail "$RR_CASE — $3: $n Trash calls, expected one: $(rr_calls_since "$1" | tr '\n' '|')"; return 0; }
  [ "$(rr_calls_since "$1")" = "-s -v $2" ] || fail "$RR_CASE — $3: the call was not exactly -s -v <physical source>: $(rr_calls_since "$1") (source $2)"
}
rr_cap() { # name path [kind] [item] -> src_<name>, id_<name>, hd_<name>, hs_<name>: the physical source and device:inode before the cleaner moves it, and the head and head-source that its receipt must
  # state: what the registry recorded (rr_reg_head), never what the folder holds when it moves (A108 addendum 10). kind is no longer needed (the record says it) and is accepted for the callers.
  # A folder that several items register has a head for each of them: name the item to capture that registration's (without one the first record found answers).
  local rh
  printf -v "src_$1" '%s' "$(rr_phys "$2")"; printf -v "id_$1" '%s' "$(rr_ident "$2")"
  rh="$(rr_reg_head "$2" "${4:-}")"; printf -v "hd_$1" '%s' "${rh%% *}"; printf -v "hs_$1" '%s' "${rh##* }"
}
rr_move_ok() { # path id head head-source desc -> a verified move: the original is gone, one receipt names the exact path, the registered head and its source, a UTC time, and a destination that is the original (device:inode), a real directory in the Trash
  local q="$1" id0="$2" h0="$3" hs0="$4" d="$5" rcp dest idf t
  [ ! -e "$q" ] && [ ! -L "$q" ] || fail "$RR_CASE — $d: the original is still there: $q"
  rcp="$(rr_receipt "$q" | head -n 1)"
  [ -n "$rcp" ] || { fail "$RR_CASE — $d: no resource-removed line names $q"; return 0; }
  [ "$(rr_field "$rcp" head)" = "$h0" ] || fail "$RR_CASE — $d: head= is $(rr_field "$rcp" head), expected the commit the registration recorded (or unknown / none): $h0"
  [ "$(rr_field "$rcp" head-source)" = "$hs0" ] || fail "$RR_CASE — $d: head-source= is '$(rr_field "$rcp" head-source)', expected $hs0 (the receipt names where its head came from)"
  t="$(rr_field "$rcp" moved)"
  grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' <<<"$t" || fail "$RR_CASE — $d: moved= is not a UTC RFC 3339 time: $t"
  dest="$(rr_dec "$(rr_field "$rcp" trash)")"; idf="$(rr_field "$rcp" identity)"
  [ "$idf" = "$id0" ] || fail "$RR_CASE — $d: identity= is $idf, the original was $id0"
  if [ -d "$dest" ] && [ ! -L "$dest" ]; then
    [ "$(rr_ident "$dest")" = "$id0" ] || fail "$RR_CASE — $d: the destination $dest is not the original (device:inode $(rr_ident "$dest"), expected $id0)"
    [ "$(dirname "$dest")" = "$(rr_phys "$RR_TRASH_DIR")" ] || fail "$RR_CASE — $d: the destination is not in the Trash directory: $dest"
  else
    fail "$RR_CASE — $d: the receipt's trash= is no real directory: $dest"
  fi
}

rr_move_covered() { # record-path id head head-source holder-destination path-inside-holder desc -> a verified receipt for a record that lay INSIDE the moved folder (a covered path): it names the exact record path, the
  # head that its own registration recorded and that head's source (none and none for scratch), a UTC time, the identity that the path had before the move, and, as its destination, the place that the path now has inside the holder's destination
  # (a real directory there, the object that stood at the record path). The move of the holder is one move, and each registration of what it carried is accounted for (A108 addendum 9, Removal:
  # "attach the same confirmed move to the exact affected record spellings with their verified destination paths").
  local q="$1" id0="$2" h0="$3" hs0="$4" hd="$5" rel="$6" d="$7" rcp dest idf t
  [ ! -e "$q" ] && [ ! -L "$q" ] || fail "$RR_CASE — $d: the covered record's path is still there: $q"
  rcp="$(rr_receipt "$q" | head -n 1)"
  [ -n "$rcp" ] || { fail "$RR_CASE — $d: no resource-removed line names the covered path $q (the move of the folder that held it carried it away, and its own registration has no receipt)"; return 0; }
  [ "$(rr_field "$rcp" head)" = "$h0" ] || fail "$RR_CASE — $d: head= is $(rr_field "$rcp" head), expected $h0"
  [ "$(rr_field "$rcp" head-source)" = "$hs0" ] || fail "$RR_CASE — $d: head-source= is '$(rr_field "$rcp" head-source)', expected $hs0"
  t="$(rr_field "$rcp" moved)"
  grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' <<<"$t" || fail "$RR_CASE — $d: moved= is not a UTC RFC 3339 time: $t"
  dest="$(rr_dec "$(rr_field "$rcp" trash)")"; idf="$(rr_field "$rcp" identity)"
  [ "$idf" = "$id0" ] || fail "$RR_CASE — $d: identity= is $idf, the covered path was $id0"
  [ "$dest" = "$hd/$rel" ] || fail "$RR_CASE — $d: trash= is $dest, expected the place of the path inside the holder's destination: $hd/$rel"
  if [ -d "$dest" ] && [ ! -L "$dest" ]; then
    [ "$(rr_ident "$dest")" = "$id0" ] || fail "$RR_CASE — $d: the covered destination $dest is not the original (device:inode $(rr_ident "$dest"), expected $id0)"
  else
    fail "$RR_CASE — $d: the covered receipt's trash= is no real directory: $dest"
  fi
}

rr_held_below() { # physical-source report -> the first path of a keep line of the report whose directory lies strictly inside the source: a covered path that its own record keeps, so a move of the source would carry it away
  # A108 addendum 9, "Cleanup action": "A covered scratch path travels with its holder only if no independent record or hold for that path blocks the move". The exact-path test of the candidate alone
  # is not that rule: the keep line names the covered path, the due line the holder.
  local line q qp
  while IFS= read -r line; do
    case "$line" in 'keep '*) ;; *) continue ;; esac
    q="${line#keep }"; q="${q%% item=#*}"; qp="$(rr_phys "$q")"
    case "$qp" in "$1"/*) printf '%s\n' "$q"; return 0 ;; esac
  done <<<"$2"
  return 0
}
rr_covered_of() { # physical-source -> one line per clone or scratch record of a path inside the source: <issue> TAB <recorded path> TAB <physical path> TAB <device:inode> TAB <path inside> TAB <head> TAB <head-source>
  # Read before the move: after it the covered paths are not where they were. Each such record is its own registration (its own item, its own receipt); its head and head-source are the registry's (rr_reg_head).
  local ci cp cphys cid crel ckind rh
  while IFS=$'\t' read -r ci cp cphys cid crel ckind; do
    [ -n "$ci" ] || continue
    if [ -n "${CLN_HEAD_BY_PATH:-}" ]; then rh="$(rr_reg_head "$cp")"; else rh="$(rr_reg_head "$cp" "$ci")"; fi   # the registration of THAT item (CLN_HEAD_BY_PATH: the old lookup, a mutation control)
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$ci" "$cp" "$cphys" "$cid" "$crel" "${rh%% *}" "${rh##* }"
  done <<<"$(rr_records_under "$1")"
  return 0
}

rr_cleaner() { # session issue... -> the manager's cleanup duty on the fixtures (A108 addendum 10, Decision 143, M5, the test adapter)
  # Inputs: for an autonomous merge CLN_ROUTE=autonomous with CLN_COMPLETION=yes|no (the completion record exists: without it the manager has not
  # started); CLN_CWD = the checkout the cleaner runs in (default the main checkout); CLN_BETWEEN = a command that is evaluated once for each
  # candidate between the first report and the fresh recheck (a change the recheck must see: a PR that changes state, a session that starts, an edit
  # in the folder; the path is $p); CLN_POST_FAIL = non-empty: the comment write after a move fails, the receipt is retained in CLN_PENDING
  # (rr_cleaner_post posts it). The session list is RR_SESSIONS, read again for every report (rr_run writes the list afresh each time).
  # The seam of the move is RR_TRASH_CMD (default the fake, a fixture-owned directory) and RR_TRASH_DIR, the Trash of the fixture's volume.
  # It runs the reporter from the main checkout (outside every recorded clone), takes only `due` paths of the kinds clone and scratch that no
  # keep line names (a worktree or a stash is never moved: the reporter keeps both, trash:not-movable-intact), captures the physical source and its
  # device and inode, brackets a fresh reporter run (fresh GitHub and session data) with those reads, and moves with exactly `<command> -s -v <physical
  # source>`, once. It reads NO Git state of any folder: the receipt's head is what the registry recorded (head-source=registry), unknown when it records
  # none that is valid, none for a scratch directory; a folder whose commits moved on since, or whose registered head is unknown, still moves.
  # It counts success only on exit 0, an absent source, one `# Moved "<source>" to "<destination>"` line that names the argument, and a destination that
  # is a real directory (no link) of the Trash with the original's device and inode. A failure that moved nothing is trash:failed, anything else
  # trash:uncertain (kept for good: no automatic retry); a missing command or Trash is trash:unavailable before any call. There is no other removal and no
  # fallback. Every verified move is written as a resource-removed: receipt, for each record that names the moved directory, and every action keep as a
  # resource-kept: line, in new comments (never an edit). Sets CLN_BEFORE, CLN_AFTER (the first and the last report), CLN_REMOVED (verified moves), CLN_KEPT
  # (paths a due line named and the cleaner kept), CLN_FAILED, CLN_UNCERTAIN, CLN_UNAVAIL (the action keeps by reason), CLN_LOGFAIL (moved, receipt not
  # posted) and CLN_HELD (the autonomous route's hand-off has not happened).
  # A due folder is moved only when no keep line of the report names a path inside it (a covered path that something else holds: resource-kept:
  # reason=covered-path-held, no Trash call), and when it moves, each record of a covered path gets a receipt of its own in the comment of its own item (its
  # exact spelling, its own registered head and pre-move identity, trash= the place the path now has inside the holder's destination, which must be a real
  # directory with that identity); success needs the source's absence from lstat (rr_state), never from [ -e ] and [ -L ] (both are false when the lookup
  # FAILS), and a source whose state is unknown is trash:uncertain with source=unknown. A recheck that no longer shows the candidate due (a PR reopened, a
  # session that works there now, an unavailable answer, a source that changed) is a durable resource-kept: line whose reason says which fact failed.
  # Two MUTATION CONTROLS (#1065, review round 17; both off unless a case sets them, and only the arms that prove their own sensitivity do): CLN_STALE_SESSIONS=1 makes
  # the adapter take the session list ONCE, at its first recheck, and hand that one list to every later recheck of the pass (the defect that S1134's arm `two2` must tell
  # from a list read again for each candidate); CLN_HEAD_BY_PATH=1 makes it look up a receipt's head by the path alone, as the adapter did before, so a folder that two items
  # register at different heads gives both receipts the first registration's head (the defect that S1134's arm `reuse` and S1105's next-b arm must tell from the right lookup).
  local sess="$1" issues line p i rec kind src id0 id1 hd hs rh src1 tmo tout trc dest rsrc rest ok now e hit hid recv aff ai ap receipt kept why
  local cov ci cp cphys cid crel ch chs st stale_set="" stale_list="" live_sessions=""
  local mv_pre='# Moved "' mv_mid='" to "'
  shift; issues="$*"
  CLN_BEFORE=""; CLN_AFTER=""; CLN_REMOVED=""; CLN_KEPT=""; CLN_HELD=""; CLN_FAILED=""; CLN_UNCERTAIN=""; CLN_UNAVAIL=""; CLN_LOGFAIL=""
  if [ "${CLN_ROUTE:-human}" = autonomous ] && [ "${CLN_COMPLETION:-yes}" != yes ]; then
    CLN_HELD=1   # the manager has not started: no report, no move, no comment (the hand-off comes after the completion record)
    return 0
  fi
  rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues   # the first report
  CLN_BEFORE="$out"; CLN_AFTER="$out"
  while IFS= read -r line; do
    case "$line" in 'due '*) ;; *) continue ;; esac
    p="${line#due }"; p="${p%% item=#*}"; i="${line##*item=#}"; i="${i%% *}"
    [ -e "$p" ] || continue   # a second record of a path that this pass moved already
    if grep -qF -- "keep $p " <<<"$CLN_BEFORE"; then CLN_KEPT="$CLN_KEPT $p"; continue; fi   # a keep line also names it
    if [ "$p" = "$MAIN" ]; then CLN_KEPT="$CLN_KEPT $p"; continue; fi                      # the cleaner's own checkout
    rec="$(rr_record_of "$p" "$i")"
    kind="$(sed -n 's/.* kind=\([^ ]*\).*/\1/p' <<<"$rec")"
    case "$kind" in clone|scratch) ;; *) CLN_KEPT="$CLN_KEPT $p"; continue ;; esac            # a worktree or a stash is never moved
    src="$(rr_phys "$p")"; id0="$(rr_ident "$p")"
    if [ -z "$src" ] || [ -z "$id0" ]; then CLN_KEPT="$CLN_KEPT $p"; continue; fi   # a missing or unverifiable source or identity keeps it
    case " ${CLN_UNCERTAIN_SRC:-} " in *" $src "*) CLN_KEPT="$CLN_KEPT $p"; continue ;; esac  # an uncertain attempt is not retried by itself
    if [ -n "$(rr_held_below "$src" "$CLN_BEFORE")" ]; then   # a path inside this folder is registered and kept by a record of its own: the move would carry it away
      CLN_KEPT="$CLN_KEPT $p"; rr_cleanup_comment "$i" "$sess" "resource-kept: path=$(rr_enc "$p") reason=covered-path-held"; continue
    fi
    [ -z "${CLN_BETWEEN:-}" ] || eval "$CLN_BETWEEN"
    live_sessions="$RR_SESSIONS"
    if [ -n "${CLN_STALE_SESSIONS:-}" ]; then   # the mutation control: one list for the whole pass, the first one taken (after the first candidate's change), handed to every recheck
      [ -n "$stale_set" ] || { stale_list="$RR_SESSIONS"; stale_set=1; }
      RR_SESSIONS="$stale_list"
    fi
    rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues </dev/null   # again, before the move: fresh GitHub and session data
    RR_SESSIONS="$live_sessions"
    src1="$(rr_phys "$p")"; id1="$(rr_ident "$p")"
    why=""
    if grep -qF -- "keep $p " <<<"$out"; then   # a keep under any spelling blocks the move, whatever else the run says; the reporter's own reason words are the logged reason
      why="$(rr_reasons "$(grep -F -- "keep $p " <<<"$out" | head -n 1)" | tr '\n' ',')"; why="${why%,}"
    elif [ "$rc" != 0 ] || ! grep -qx 'result=complete' <<<"$out"; then why="recheck-incomplete"
    elif [ -n "$(rr_held_below "$src" "$out")" ]; then why="covered-path-held"   # the hold of a covered path, if it appeared between the two reports
    elif ! rr_due_line "$p" "$i" "$out"; then why="not-due-at-recheck"
    elif [ "$src1" != "$src" ] || [ "$id1" != "$id0" ]; then why="source-changed"
    fi
    if [ -n "$why" ]; then
      CLN_KEPT="$CLN_KEPT $p"; rr_cleanup_comment "$i" "$sess" "resource-kept: path=$(rr_enc "$p") reason=$why"; continue
    fi
    if [ ! -x "$RR_TRASH_CMD" ] || [ ! -d "$RR_TRASH_DIR" ] || [ ! -r "$RR_TRASH_DIR" ]; then   # no command or no Trash: known before acting
      CLN_UNAVAIL="$CLN_UNAVAIL $p"; CLN_KEPT="$CLN_KEPT $p"
      rr_cleanup_comment "$i" "$sess" "resource-kept: path=$(rr_enc "$p") reason=trash:unavailable"
      continue
    fi
    aff="$(rr_records_of_ident "$id0")"   # every record that names this directory, under any spelling (one move, one receipt each)
    cov="$(rr_covered_of "$src")"          # the records of the paths inside it, read before they travel (their heads are the registry's: no Git is read)
    tmo="$FIX/trash-out"
    "$RR_TRASH_CMD" -s -v "$src" >"$tmo" 2>"$FIX/trash-err" </dev/null; trc=$?
    tout="$(cat "$tmo")"
    dest=""; rsrc=""
    case "$tout" in
      "$mv_pre"*"$mv_mid"*'"')   # exactly one line of the form  # Moved "<source>" to "<destination>"
        case "$tout" in *$'\n'*) ;; *) rest="${tout#"$mv_pre"}"; rsrc="${rest%%"$mv_mid"*}"; dest="${rest#*"$mv_mid"}"; dest="${dest%\"}" ;; esac ;;
    esac
    ok=""
    # the absence of the source is shown by lstat (rr_state: ENOENT or ENOTDIR), not by [ ! -e ] and [ ! -L ], which are both true when the lookup FAILS
    if [ "$trc" = 0 ] && [ "$(rr_state "$src")" = absent ] && [ -n "$dest" ] && [ "$rsrc" = "$src" ] \
       && [ -d "$dest" ] && [ ! -L "$dest" ] && [ "$(dirname "$dest")" = "$(rr_phys "$RR_TRASH_DIR")" ] && [ "$(rr_ident "$dest")" = "$id0" ]; then ok=1; fi
    if [ -n "$ok" ]; then   # and each covered path stands inside the destination as the object it was before the move
      while IFS=$'\t' read -r ci cp cphys cid crel ch chs; do
        [ -n "$ci" ] || continue
        { [ -d "$dest/$crel" ] && [ ! -L "$dest/$crel" ] && [ "$(rr_ident "$dest/$crel")" = "$cid" ]; } || ok=""
      done <<<"$cov"
    fi
    if [ -n "$ok" ]; then
      now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
      CLN_REMOVED="$CLN_REMOVED $p"
      while IFS= read -r ai; do   # one receipt for each record of the moved directory: the exact record spelling, the same confirmed move
        [ -n "$ai" ] || continue
        ap="${ai#* }"
        if [ -n "${CLN_HEAD_BY_PATH:-}" ]; then rh="$(rr_reg_head "$ap")"; else rh="$(rr_reg_head "$ap" "${ai%% *}")"; fi   # the mutation control looks up by the path alone
        hd="${rh%% *}"; hs="${rh##* }"   # the head that THIS registration (this item's) recorded, and where it came from
        receipt="resource-removed: path=$(rr_enc "$ap") head=$hd head-source=$hs moved=$now trash=$(rr_enc "$dest") identity=$id0"
        [ "$(rr_enc "$ap")" = "$(rr_enc "$src")" ] || receipt="$receipt source=$(rr_enc "$src")"
        if [ -n "${CLN_POST_FAIL:-}" ]; then CLN_PENDING="$CLN_PENDING"$'\n'"${ai%% *} $sess $receipt"; CLN_LOGFAIL="$CLN_LOGFAIL $ap"
        else rr_cleanup_comment "${ai%% *}" "$sess" "$receipt"; fi
      done <<<"$aff"
      while IFS=$'\t' read -r ci cp cphys cid crel ch chs; do   # and one for each registration of a covered path, in the comment of its own item: its own registered head and pre-move identity, the place its path now has inside the destination
        [ -n "$ci" ] || continue
        receipt="resource-removed: path=$(rr_enc "$cp") head=$ch head-source=$chs moved=$now trash=$(rr_enc "$dest/$crel") identity=$cid"
        [ "$(rr_enc "$cp")" = "$(rr_enc "$cphys")" ] || receipt="$receipt source=$(rr_enc "$cphys")"
        if [ -n "${CLN_POST_FAIL:-}" ]; then CLN_PENDING="$CLN_PENDING"$'\n'"$ci $sess $receipt"; CLN_LOGFAIL="$CLN_LOGFAIL $cp"
        else rr_cleanup_comment "$ci" "$sess" "$receipt"; fi
      done <<<"$cov"
      continue
    fi
    # not a verified move: where does the original stand, and is there a copy in the Trash with its identity? (a recovery location is evidence: the
    # entry that has the original's identity, else the one destination that the tool named when it exists; its own identity is reported beside it)
    hit="none"; hid=none
    for e in "$RR_TRASH_DIR"/* "$RR_TRASH_DIR"/.[!.]* "$RR_TRASH_DIR"/.real/* "$W/not-the-trash"/*; do
      [ -e "$e" ] || continue
      [ "$(rr_ident "$e")" = "$id0" ] && hit="$e"
    done
    [ "$hit" != none ] || { [ -z "$dest" ] || [ ! -e "$dest" ] || hit="$dest"; }
    [ "$hit" = none ] || hid="$(rr_ident "$hit")"
    CLN_KEPT="$CLN_KEPT $p"
    if [ "$trc" != 0 ] && [ -d "$src" ] && [ "$(rr_ident "$src")" = "$id0" ] && [ "$hit" = none ] && [ -z "$tout" ]; then
      CLN_FAILED="$CLN_FAILED $p"
      rr_cleanup_comment "$i" "$sess" "resource-kept: path=$(rr_enc "$p") reason=trash:failed"
    else
      CLN_UNCERTAIN="$CLN_UNCERTAIN $p"; CLN_UNCERTAIN_SRC="${CLN_UNCERTAIN_SRC:-} $src"
      recv="none"; [ "$hit" = none ] || recv="$(rr_enc "$hit")"
      case "$(rr_state "$src")" in present) st=present ;; absent) st=missing ;; *) st=unknown ;; esac   # a lookup that fails says nothing: unknown, never missing
      rr_cleanup_comment "$i" "$sess" "resource-kept: path=$(rr_enc "$p") reason=trash:uncertain source=$st recovery=$recv identity=${hid:-none}"
    fi
  done <<<"$CLN_BEFORE"
  rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues
  CLN_AFTER="$out"
  for i in $issues; do   # one summary comment per issue: what was kept and why, and both reports (indented: copies are not records)
    kept="$(printf '%s\n' "$CLN_AFTER" | awk -v n="item=#$i" '$1 == "keep" && $3 == n { r = ""; for (k = 4; k <= NF; k++) if ($k ~ /^reason=/) r = substr($k, 8); print "resource-kept: path=" $2 " reason=" r }')"
    rr_cleanup_comment "$i" "$sess" "$(rr_pr_note "$i")" "$kept" "report before:" "$(sed 's/^/  /' <<<"$CLN_BEFORE")" "report after:" "$(sed 's/^/  /' <<<"$CLN_AFTER")"
  done
}

leak_dir_empty() { # dir desc -> a failure when the case-local temporary directory holds anything (the leak witness)
  local left; left="$(ls -A "$1" 2>/dev/null)"
  [ -z "$left" ] || fail "$2 — the case-local temporary directory is not empty: $(printf '%s' "$left" | head -n 3 | tr '\n' ' ')"
}
rr_unlock_tree() { # dir... -> every directory at or under each dir gets its owner's read, write and search permission back (#1065, review round 18: the arms of "unknown is not intact" take a mode away from a directory that
  # holds a link, so that the lookup of the link cannot be made). A case calls it after such an arm and in its EXIT trap: `rm -rf` cannot enter a directory without those bits, and the cleaner of a RED run moves the folder that
  # holds the restricted directory into the Trash directory, where no list of the paths the arm restricted would find it again. `find` runs the chmod when it visits a directory, before it reads the directory, so a restricted directory
  # is opened by the time the walk descends into it. Nothing is followed and nothing outside dir is touched.
  local d
  for d in "$@"; do
    [ -d "$d" ] || continue
    chmod u+rwx "$d" 2>/dev/null
    "$RR_REAL_FIND" "$d" -type d ! -perm -0700 -exec chmod u+rwx {} \; 2>/dev/null
  done
  return 0
}

# --- #1065 / A108 addendum 2 (N9): a role clone made the launcher's way, byte snapshots, stale index metadata ---------------
# Additive: nothing above changes except the normalizer of rr_git_write_calls, which now reads away more leading options.
# The launcher's own command (role-process.sh, make_role_clone), at the position claim_run gives the run directory:
#   git clone -q --no-local --branch <branch> -- <invoking top> <git dir>/sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone

rr_clone_in() { # dir name -> a clone of the fixture origin in dir (rr_clone for another scan directory), on wip/726-<name>
  mkdir -p "$1"
  "$RR_REAL_GIT" clone -q "$ORIGIN" "$1/$2" 2>/dev/null
  "$RR_REAL_GIT" -C "$1/$2" checkout -q -b "wip/726-$2"
  echo "$1/$2"
}

rr_role_clone() { # pipeline-clone [issue [stage]] -> a role clone made with the launcher's command at the launcher's position; its run directory is the parent
  local pc="$1" issue="${2:-716}" stage="${3:-Review}" gd br seq run
  gd="$("$RR_REAL_GIT" -C "$pc" rev-parse --absolute-git-dir)" || return 1
  br="$("$RR_REAL_GIT" -C "$pc" rev-parse --abbrev-ref HEAD)" || return 1
  seq=$(( $(ls "$gd/sdg-runs/$issue" 2>/dev/null | wc -l | tr -d ' ') + 1 ))
  run="$gd/sdg-runs/$issue/$seq-$stage-$(printf '%016x' $((0xa1b2c3d4e5f6 + seq)))"
  mkdir -p "$run/inputs" || return 1
  "$RR_REAL_GIT" clone -q --no-local --branch "$br" -- "$pc" "$run/clone" >/dev/null 2>&1 || return 1
  echo "$run/clone"
}
rr_role_edit() { echo edit >> "$1/f"; }                                       # a tracked file changed: dirty
rr_role_untracked() { echo note > "$1/${2:-role-note.txt}"; }                 # an untracked file: dirty
rr_role_commit() { "$RR_REAL_GIT" -C "$1" commit -q --allow-empty -m "role work $RANDOM$RANDOM"; }   # a commit that only this role clone holds
rr_role_stash() { echo s >> "$1/f"; "$RR_REAL_GIT" -C "$1" stash -q; }        # one stash entry
rr_role_lock() { mkdir -p "$(dirname "$1/.git/$2")"; : > "$1/.git/$2"; }      # an empty lock file at .git/<rel>
rr_role_gitfile() { rm -rf "$1/.git"; printf 'gitdir: %s\n' "$RR_W/no-such-git-dir" > "$1/.git"; }   # .git is a gitfile: not what git clone makes
rr_role_link() { mv "$1/.git/$2" "$1/.git/$2.real" && ln -s "$2.real" "$1/.git/$2"; }   # .git/<refs|objects|HEAD> is a link: not what git clone makes
rr_role_fetch() { # pipeline-clone role-clone -> the role's branch is fetched into refs/remotes/codex-role/<issue>/<run> of the pipeline clone, as the supervisor does when a child ends
  local pc="$1" rcl="$2" run issue br
  run="$(basename "$(dirname "$rcl")")"; issue="$(basename "$(dirname "$(dirname "$rcl")")")"
  br="$("$RR_REAL_GIT" -C "$rcl" rev-parse --abbrev-ref HEAD)"
  "$RR_REAL_GIT" -C "$pc" fetch -q --no-tags --no-write-fetch-head "file://$rcl" "refs/heads/$br:refs/remotes/codex-role/$issue/$run" 2>/dev/null
}

rr_stale() { touch -t 200001010000 "$1/f"; }   # the cached stat data of the tracked file f no longer matches it; its content is the same
rr_index_sig() { # clone -> size, modification time (ns) and sha256 of its .git/index; reads the file only, never runs git
  python3 -I -c '
import hashlib, os, sys
s = os.stat(sys.argv[1])
print(s.st_size, s.st_mtime_ns, hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$1/.git/index"
}
rr_tree_sum() { # dir -> one line per directory, file and link under dir (kind, name, checksum or target), sorted; never runs git
  ( cd "$1" && find . -print | LC_ALL=C sort | while IFS= read -r f; do
      if [ -L "$f" ]; then printf 'L %s %s\n' "$f" "$(readlink "$f")"
      elif [ -d "$f" ]; then printf 'D %s\n' "$f"
      else printf 'F %s %s\n' "$f" "$(cksum < "$f" | tr -d '\n')"; fi
    done )
}
rr_index_witness_works() { # desc -> a failure unless, on a clone of its own, a plain `git status` rewrites a stale index and GIT_OPTIONAL_LOCKS=0 does not (so the index witnesses can fail)
  local c="$W/stale-control" a b
  rm -rf "$c"
  "$RR_REAL_GIT" clone -q "$ORIGIN" "$c" 2>/dev/null || { fail "$1 control — cannot make the stale-index control clone"; return 0; }
  rr_stale "$c"; a="$(rr_index_sig "$c")"
  GIT_OPTIONAL_LOCKS=0 "$RR_REAL_GIT" -C "$c" status --porcelain >/dev/null 2>&1
  b="$(rr_index_sig "$c")"
  [ -n "$a" ] && [ "$a" = "$b" ] || fail "$1 control — git status with GIT_OPTIONAL_LOCKS=0 changed the index of the control clone"
  "$RR_REAL_GIT" -C "$c" status --porcelain >/dev/null 2>&1
  b="$(rr_index_sig "$c")"
  [ "$a" != "$b" ] || fail "$1 control — a plain git status did not rewrite a stale index: the index witness cannot fail"
  rm -rf "$c"
}

# --- #1065 / A108 addendum 3 (rule T, P10): marker scripts, planted configuration, the call witness, the case-folding probe -----
# Additive: nothing above changes except rr_init (it also empties git-ctx.txt, the shim's call context log) and rr_world (it also
# writes the clone URL that `gh api repos/{owner}/{repo}` answers: RR_CLONE_URL, default the fixture origin, and RR_REPO_FAIL).

RR_MARK=""
rr_marker_init() { # -> $RR_MARK: an empty directory for marker files, and the scripts that rr_plant_config names
  RR_MARK="$W/markers"; rm -rf "$RR_MARK"; mkdir -p "$RR_MARK/hooks"
  rr_mkscript fsmonitor 'exit 0' "$RR_MARK/fsmonitor.sh"
  rr_mkscript pager 'cat' "$RR_MARK/pager.sh"
  rr_mkscript diffext 'exit 0' "$RR_MARK/diffext.sh"
  rr_mkscript ssh 'exit 1' "$RR_MARK/ssh.sh"
  rr_mkscript uploadpack "exec '$RR_REAL_GIT' upload-pack \"\$@\"" "$RR_MARK/uploadpack.sh"   # the real git, never the shim: only the reporter's own calls are logged
  rr_mkscript filter 'cat' "$RR_MARK/clean.sh"
  local h
  for h in post-index-change reference-transaction post-checkout pre-commit; do rr_mkscript "hook-$h" 'exit 0' "$RR_MARK/hooks/$h"; done
}
rr_mkscript() { # name body path -> an executable script that writes $RR_MARK/fired-<name> and then runs body
  printf '#!/bin/sh\n: > "%s/fired-%s"\n%s\n' "$RR_MARK" "$1" "$2" > "$3"; chmod +x "$3"
}
rr_fired() { # -> the marker files that exist, as one line of names
  local f out=""
  for f in "$RR_MARK"/fired-*; do [ -e "$f" ] && out="$out${f##*/} "; done
  printf '%s' "$out"
}
rr_fired_clear() { rm -f "$RR_MARK"/fired-*; }
rr_plant_config() { # config-file -> every setting that names a program, each at a marker script (writing the file runs nothing)
  local c="$1"
  "$RR_REAL_GIT" config --file "$c" core.fsmonitor "$RR_MARK/fsmonitor.sh"
  "$RR_REAL_GIT" config --file "$c" core.hooksPath "$RR_MARK/hooks"
  "$RR_REAL_GIT" config --file "$c" core.pager "$RR_MARK/pager.sh"
  "$RR_REAL_GIT" config --file "$c" diff.external "$RR_MARK/diffext.sh"
  "$RR_REAL_GIT" config --file "$c" core.sshCommand "$RR_MARK/ssh.sh"
  "$RR_REAL_GIT" config --file "$c" remote.origin.uploadpack "$RR_MARK/uploadpack.sh"
  "$RR_REAL_GIT" config --file "$c" filter.x.clean "$RR_MARK/clean.sh"
}
rr_attr_files() { # clone -> an untracked .gitattributes that selects the filter x for the tracked file f, whose cached stat data no longer matches
  printf 'f filter=x\n' > "$1/.gitattributes"; rr_stale "$1"
}
rr_unprotected() { # clone-copy -> what an unprotected reader does in it: git status and git ls-remote, with the clone's own configuration
  ( cd "$1" && { "$RR_REAL_GIT" status --porcelain; "$RR_REAL_GIT" ls-remote origin; } >/dev/null 2>&1 )
}
rr_case_folds() { # dir -> 0 when the volume of dir treats two spellings that differ in letter case as one name
  local a="$1/CaseProbe$$" b="$1/caseprobe$$" r=1
  mkdir "$a" 2>/dev/null || return 1
  [ -d "$b" ] && r=0
  rmdir "$a"
  return $r
}

rr_ctx_reset() { : > "$FIX/git-ctx.txt"; : > "$FIX/git-env.txt"; : > "$FIX/git-calls.txt"; : > "$FIX/trash-calls.txt"; }
rr_ctx_calls() { # main [dir...] -> one line a git call of the shim's log: own|foreign TAB subcommand TAB cwd, GIT_DIR and arguments
  # A108 addendum 9: git runs in the physical directory it judges, so a call is own when the physical working directory (or its last -C, or its
  # --git-dir) is the reporter's checkout, a linked worktree of it, one of the directories named (the candidates, role clones, ...) or lies under
  # one of them. foreign: any other repository a call could read (a parent, the scan directory, another clone, a path named by --git-dir).
  local main="$1"; shift
  awk -F'\t' -v main="$main" -v dirs=" $* " '
    function own(d,  k, n, l) { if (d == main || index(d, main "/") == 1) return 1
      n = split(dirs, l, " "); for (k = 1; k <= n; k++) if (l[k] != "" && (d == l[k] || index(d, l[k] "/") == 1)) return 1
      return 0 }
    { gd = $2; dir = ""; n = split($4, a, " "); i = 1
      while (i <= n) {
        if (a[i] == "-C" && i < n) { dir = a[i + 1]; i += 2 }
        else if ((a[i] == "-c" || a[i] == "--work-tree") && i < n) { i += 2 }
        else if (a[i] ~ /^--git-dir=/) { gd = substr(a[i], 11); i++ }
        else if (a[i] == "--git-dir" && i < n) { gd = a[i + 1]; i += 2 }
        else if (a[i] ~ /^--work-tree=/ || a[i] == "--no-optional-locks" || a[i] == "--no-replace-objects") { i++ }
        else break
      }
      if (gd != "") w = own(gd) ? "own" : "foreign"
      else if (dir != "") w = own(dir) ? "own" : "foreign"
      else w = own($1) ? "own" : "foreign"
      printf "%s\t%s\t%s\n", w, a[i], "cwd=" $1 " GIT_DIR=" $2 " " $4 }' "$FIX/git-ctx.txt"
}
rr_calls_in() { # dir [subcommand] -> the lines of the shim's context log (physical cwd TAB GIT_DIR TAB GIT_WORK_TREE TAB arguments) of the calls that run in dir: its physical working directory is dir (no -C) or its last -C is dir; optionally for one subcommand
  awk -F'\t' -v d="$1" -v s="${2:-}" '
    { n = split($4, a, " "); i = 1; c = ""
      while (i <= n) {
        if (a[i] == "-C" && i < n) { c = a[i + 1]; i += 2 }
        else if ((a[i] == "-c" || a[i] == "--work-tree") && i < n) i += 2
        else if (a[i] ~ /^--git-dir=|^--work-tree=|^--no-optional-locks$|^--no-replace-objects$/) i++
        else break }
      if ((c == "" && $1 == d) || c == d) { if (s == "" || a[i] == s) print } }' "$FIX/git-ctx.txt"
}
rr_git_into() { # dir... -> the calls of the shim's context log that TARGET one of the directories or anything below one (A108 addendum 10: a candidate folder supplies no Git read)
  # A call targets a directory when its physical working directory, its GIT_DIR, its GIT_WORK_TREE, or its -C, --git-dir or --work-tree (written before the subcommand) is that directory or lies below it.
  # `git -C <trusted checkout> config --file <candidate>/.git/config` is no such call: Git runs in the trusted checkout and only reads a file as data.
  awk -F'\t' -v dirs=" $* " '
    function inside(p,  k, n, l) {
      if (p == "") return 0
      n = split(dirs, l, " ")
      for (k = 1; k <= n; k++) if (l[k] != "" && (p == l[k] || index(p, l[k] "/") == 1)) return 1
      return 0 }
    { hit = inside($1) || inside($2) || inside($3)
      n = split($4, a, " "); i = 1
      while (i <= n && a[i] ~ /^-/) {
        if ((a[i] == "-C" || a[i] == "--git-dir" || a[i] == "--work-tree") && i < n) { if (inside(a[i + 1])) hit = 1; i += 2 }
        else if (a[i] == "-c" && i < n) i += 2
        else if (a[i] ~ /^--git-dir=/) { if (inside(substr(a[i], 11))) hit = 1; i++ }
        else if (a[i] ~ /^--work-tree=/) { if (inside(substr(a[i], 13))) hit = 1; i++ }
        else i++
      }
      if (hit) print }' "$FIX/git-ctx.txt"
}
rr_env_of() { # dir subcommand name -> the value that the shim logged for one environment variable (GIT_CONFIG_GLOBAL, GIT_NO_LAZY_FETCH, ...) on each call of that subcommand that runs in dir (as rr_calls_in), one line a call (<unset> when it was not set)
  awk -F'\t' -v d="$1" -v s="$2" -v w="$3" '
    { n = split($2, a, " "); i = 1; c = ""
      while (i <= n) {
        if (a[i] == "-C" && i < n) { c = a[i + 1]; i += 2 }
        else if ((a[i] == "-c" || a[i] == "--work-tree") && i < n) i += 2
        else if (a[i] ~ /^--git-dir=|^--work-tree=|^--no-optional-locks$|^--no-replace-objects$/) i++
        else break }
      if (((c == "" && $1 == d) || c == d) && (s == "" || a[i] == s)) for (k = 3; k <= NF; k++) if (index($k, w "=") == 1) print substr($k, length(w) + 2) }' "$FIX/git-env.txt"
}

# --- #1065 / A108 addendum 4 (rules H and L): a foreign comment under a chosen heading ------------------------------------------------
# A108 addendum 9 retires the shim's view modes and the view helpers (rr_view_env, rr_view_env_bad, rr_view_info_extra): git runs in the folder.

rr_forge_comment() { # issue heading line... -> a further comment of the foreign login under the heading the caller chose (a new comment, never an edit)
  local issue="$1" heading="$2" f; shift 2
  RR_COMMENT_N=$(( ${RR_COMMENT_N:-0} + 1 ))
  f="$FIX/fcomment.$issue.$RR_COMMENT_N"
  { printf '%s\n\n' "$heading"; [ "$#" -eq 0 ] || printf '%s\n' "$@"; } > "$f"
  RR_ISSUES="$RR_ISSUES $issue"
}

# --- #1065 / A108 addendum 9: arm helpers of the in-folder cases (S1113, ...; S1131 and S1133 used them until A108 addendum 10 retired them): a scan directory and an account of their own, recorded merged clones, premises ---
# A case sets A9_CASE (the scenario ID for its messages) and the case-local temporary directory LEAK (RR_TMPDIR). Each arm: a9_begin, a9_mk (clones), a9_premise (asserted), a9_run, a9_verdict.
A9_NI=3800; A9_ISSA=(); A9_SCN=''; A9_HOME=''
a9_flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }
a9_begin() { # name -> a scan directory and an empty home directory of their own, and no clone yet
  A9_ISSA=(); A9_SCN="$W/scan-$1"; rm -rf "$A9_SCN"; mkdir -p "$A9_SCN"; A9_HOME="$W/acct/$1"; rm -rf "$A9_HOME"; mkdir -p "$A9_HOME"
}
a9_mk() { # name [branch] -> a clone of the fixture origin in the scan directory (of that published branch when given), recorded for a merged item: $p
  local name="$1" br="${2:-}"
  A9_NI=$((A9_NI + 1)); A9_ISSA+=("$A9_NI")
  rr_issue "$A9_NI" open; rr_pr "$((A9_NI + 1000))" closed yes "feature/$A9_NI-x" main
  if [ -n "$br" ]; then p="$A9_SCN/$name"; "$RR_REAL_GIT" clone -q -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "${A9_CASE:-case} — the fixture could not clone $br for $name"
  else p="$(rr_clone_in "$A9_SCN" "$name")"; fi
  rr_record "$A9_NI" clone "$p" item
}
a9_own() { # clone [NAME=value]... -> $own_rc, $own_out (standard output), $own_err: the account's own `git status --porcelain=v1` in the clone, in the reporter's environment plus the variables given
  local c="$1"; local -a e
  shift
  e=("HOME=$A9_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0 ${1+"$@"})
  own_out="$(env -u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL "${e[@]}" "$RR_REAL_GIT" -C "$c" status --porcelain=v1 2>"$FIX/own-err")"; own_rc=$?
  own_err="$(cat "$FIX/own-err")"
}
a9_premise() { # arm clone want-output [NAME=value]... -> the owner's git in the clone ends with 0 and prints exactly want-output: printed and asserted; returns 1 when the premise is broken
  local arm="$1" c="$2" want="$3"; shift 3
  a9_own "$c" ${1+"$@"}
  echo "${A9_CASE:-case} premise ($arm): the account's own git status in $(basename "$c") exits $own_rc and prints '$(a9_flat "$own_out")'"
  if [ "$own_rc" != 0 ] || [ "$own_out" != "$want" ]; then
    fail "${A9_CASE:-case} — premise broken ($arm): the account's own git status in $(basename "$c") exits $own_rc and prints '$(a9_flat "$own_out")', not 0 and '$(a9_flat "$want")' (standard error: '$(a9_flat "$own_err")'): the arm proves nothing about the reporter"
    return 1
  fi
  return 0
}
a9_run() { # [NAME=value]... -> the reporter runs once over the clones of the arm with those variables exported for this run only (and the arm's home): $out $err $rc
  local kv
  for kv in "$@"; do
    # shellcheck disable=SC2163
    export "$kv"
  done
  rr_ctx_reset; : > "$FIX/calls.jsonl"; : > "$FIX/lsof-calls.txt"; : > "$FIX/find-calls.txt"
  RR_HOME="$A9_HOME"
  rr_run --session "$RR_SESSION" --scan "$A9_SCN" "${A9_ISSA[@]}" </dev/null
  RR_HOME=''
  for kv in "$@"; do unset "${kv%%=*}"; done
}
a9_verdict() { # desc clone due|<reason> -> the verdict line of the clone: due, or keep with that reason
  local desc="$1" c="$2" want="$3"
  rr_one "$c" "${A9_CASE:-case} $desc" || return 0
  case "$want" in
    due) case "$line" in due\ *) ;; *) fail "${A9_CASE:-case} $desc: expected due, got: ${line//"$W"/…}" ;; esac ;;
    *) case "$line" in
         keep\ *) rr_has_reason "$line" "$want" || fail "${A9_CASE:-case} $desc: expected keep ... $want, got: ${line//"$W"/…}" ;;
         *) fail "${A9_CASE:-case} $desc: expected keep ... $want, got: ${line//"$W"/…}" ;;
       esac ;;
  esac
}
a9_quiet() { # desc -> no git write, no gh write, no read the fake gh does not serve, nothing left in the case-local temporary directory
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "${A9_CASE:-case} — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "${A9_CASE:-case} $1"; expect_no_unsupported "${A9_CASE:-case} $1"
  [ -z "${LEAK:-}" ] || leak_dir_empty "$LEAK" "${A9_CASE:-case} $1"
}

