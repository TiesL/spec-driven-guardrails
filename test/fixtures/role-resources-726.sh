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
  chmod +x "$W/bin/gh" "$W/bin/lsof" "$W/bin/git" "$W/bin/find" "$W/bin/awk" "$W/bin/grep"
  RR_PATH="$W/bin:$PATH"
  : > "$FIX/calls.jsonl"; : > "$FIX/witness.jsonl"; : > "$FIX/unsupported.jsonl"
  : > "$FIX/git-calls.txt"; : > "$FIX/lsof-calls.txt"; : > "$FIX/find-calls.txt"; : > "$FIX/git-ctx.txt"
  : > "$FIX/git-env.txt"; : > "$FIX/git-view.txt"   # #1065, A108 addendum 4: the shim's per-call configuration variables and per-view info entries
  RR_PRS=""; RR_ISSUES=""; RR_FAILURE=""
  RR_LOGIN="orch-maintainer"; RR_USER_FAIL=""; RR_FOREIGN_LOGIN="mallory"  # gh api user: login, failure (A68 Addendum 1)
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

rr_pr() { # number state(open|closed) merged(yes|no) head base
  RR_PRS="$RR_PRS$1|$2|$3|$4|$5
"
}
rr_issue() { RR_ISSUES="$RR_ISSUES $1"; printf '%s %s\n' "$1" "$2" >> "$FIX/issue-states"; } # issue open|closed

rr_world() { # (re)writes world.json from the collected lines, PRs and issue states
  # #1065, A108 addendum 3: the clone URL that `gh api repos/{owner}/{repo}` answers is the fixture origin unless RR_CLONE_URL says
  # otherwise (set and empty: an empty answer); RR_REPO_FAIL makes that one read fail. Both come from the caller's environment.
  RR_PRS_DATA="$RR_PRS" RR_FAILURE_DATA="$RR_FAILURE" RR_LOGIN_DATA="$RR_LOGIN" RR_USER_FAIL_DATA="$RR_USER_FAIL" \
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
        num, st, merged, head, base = line.split('|')
        prs.append({'number': int(num), 'state': st, 'merged': merged == 'yes', 'head': head, 'base': base})
(fix / 'world.json').write_text(json.dumps({
    'repo': 'Fixture/repo-726', 'pages': pages, 'issues': issues, 'prs': prs,
    'failure': os.environ.get('RR_FAILURE_DATA', ''),
    'clone_url': os.environ.get('RR_CLONE_URL_DATA', ''), 'repo_failure': bool(os.environ.get('RR_REPO_FAIL_DATA')),
    'login': os.environ.get('RR_LOGIN_DATA', ''), 'user_failure': bool(os.environ.get('RR_USER_FAIL_DATA'))}))
PY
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

rr_run() { # [--cwd dir] [--path PATH] args... -> $out (stdout) $err (stderr) $rc
  # The reporter runs with TMPDIR=${RR_TMPDIR:-$W} (A68 Addendum 2: clones and scratch directories must lie
  # strictly under the temporary directory or a --scan directory) and HOME=${RR_HOME:-$HOME}.
  local cwd="$MAIN" path="$RR_PATH"
  while [ $# -gt 0 ]; do
    case "$1" in --cwd) cwd="$2"; shift 2 ;; --path) path="$2"; shift 2 ;; *) break ;; esac
  done
  rr_world
  if [ ! -x "$RR_SCRIPT" ]; then
    out=""; err="role-resources.sh is missing or not executable"; rc=127
    return 0
  fi
  if [ -n "${RR_HOME_UNSET:-}" ]; then   # #787 C2: HOME unset in the reporter's environment
    out="$(cd "$cwd" && env -u HOME RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" "$RR_SCRIPT" "$@" 2>"$FIX/stderr")"; rc=$?
  else
    out="$(cd "$cwd" && RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" HOME="${RR_HOME:-$HOME}" "$RR_SCRIPT" "$@" 2>"$FIX/stderr")"; rc=$?
  fi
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

rr_record_of() { # path -> the resource: line of the fixture store that names path= (the record of that resource)
  local f l
  for f in "$FIX"/lines.* "$FIX"/comment.*; do   # a record may sit in the first Pipeline log comment or in a further one
    [ -e "$f" ] || continue
    while IFS= read -r l; do
      case "$l" in "resource: "*" path=$1 "*) printf '%s\n' "$l"; return 0 ;; esac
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

rr_cleaner() { # session issue... -> the manager's cleanup duty on the fixtures (A108 addendum 1, M5, the test adapter)
  # Inputs: CLN_ASSIGNED = paths of the clones the manager assigned a next item; for an autonomous merge CLN_ROUTE=autonomous
  # with CLN_COMPLETION=yes|no (the completion record exists) and CLN_STOP=none|open (an open stop, incident or global-off
  # record names the merge). It runs the reporter from the main checkout (outside every recorded clone), removes only
  # `due` paths that no keep line names, with typed commands (rm -r, git worktree remove; never a force flag), runs the
  # reporter again before each removal, and writes every removal as a new comment (resource-removed:, or head=unknown
  # report=missing for a path removed by hand). It never edits a comment. Sets CLN_BEFORE, CLN_AFTER (the first and the last
  # report), CLN_REMOVED, CLN_KEPT (paths a due line named and the cleaner kept) and CLN_HELD (the merge hold).
  local sess="$1" issues line p i rec kind head hand kept
  shift; issues="$*"
  CLN_BEFORE=""; CLN_AFTER=""; CLN_REMOVED=""; CLN_KEPT=""; CLN_HELD=""
  if [ "${CLN_ROUTE:-human}" = autonomous ] && { [ "${CLN_COMPLETION:-yes}" != yes ] || [ "${CLN_STOP:-none}" != none ]; }; then
    CLN_HELD=1   # the manager has not started: no report, no removal, no comment (M6 item 2)
    return 0
  fi
  rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues   # CLN_CWD: the checkout the cleaner runs in (default the main checkout)
  CLN_BEFORE="$out"; CLN_AFTER="$out"
  hand=""
  while IFS= read -r line; do   # a recorded path that a person removed by hand: the report cannot be complete without the line
    case "$line" in 'keep '*) ;; *) continue ;; esac
    case "$line" in *unverifiable:git*|*unverifiable:missing*) ;; *) continue ;; esac
    p="${line#keep }"; p="${p%% *}"; i="${line#* item=#}"; i="${i%% *}"
    case "$p" in /*) ;; *) continue ;; esac
    [ -d "$p" ] && continue
    rr_cleanup_comment "$i" "$sess" "resource-removed: path=$p head=unknown report=missing"
    hand=1
  done <<<"$CLN_BEFORE"
  if [ -n "$hand" ]; then rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues; CLN_BEFORE="$out"; fi
  while IFS= read -r line; do
    case "$line" in 'due '*) ;; *) continue ;; esac
    p="${line#due }"; p="${p%% item=#*}"; i="${line##*item=#}"
    [ -e "$p" ] || continue   # a second record of a path that this pass removed already
    if grep -qF -- "keep $p " <<<"$CLN_BEFORE"; then CLN_KEPT="$CLN_KEPT $p"; continue; fi   # a keep line also names it
    case " ${CLN_ASSIGNED:-} " in *" $p "*) CLN_KEPT="$CLN_KEPT $p"; continue ;; esac     # assigned a next item
    if [ "$p" = "$MAIN" ]; then CLN_KEPT="$CLN_KEPT $p"; continue; fi                      # the cleaner's own checkout
    rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues </dev/null   # again, before each removal
    if ! grep -qxF -- "due $p item=#$i" <<<"$out" || grep -qF -- "keep $p " <<<"$out"; then CLN_KEPT="$CLN_KEPT $p"; continue; fi
    rec="$(rr_record_of "$p")"
    kind="$(sed -n 's/.* kind=\([^ ]*\).*/\1/p' <<<"$rec")"
    head="$(sed -n 's/.* head=\([^ ]*\).*/\1/p' <<<"$rec")"
    case "$kind" in
      clone|scratch) rm -r "$p" </dev/null ;;
      worktree) "$RR_REAL_GIT" -C "$MAIN" worktree remove "$p" ;;
      *) CLN_KEPT="$CLN_KEPT $p"; continue ;;
    esac
    CLN_REMOVED="$CLN_REMOVED $p"
    rr_cleanup_comment "$i" "$sess" "resource-removed: path=$p head=$head report=due"
  done <<<"$CLN_BEFORE"
  rr_run ${CLN_CWD:+--cwd "$CLN_CWD"} --session "$sess" --scan "$SCRATCH" $issues
  CLN_AFTER="$out"
  for i in $issues; do   # one summary comment per issue: what was kept and why, and both reports (indented: copies are not records)
    kept="$(printf '%s\n' "$CLN_AFTER" | awk -v n="item=#$i" '$1 == "keep" && $3 == n { r = ""; for (k = 4; k <= NF; k++) if ($k ~ /^reason=/) r = substr($k, 8); print "resource-kept: path=" $2 " reason=" r }')"
    rr_cleanup_comment "$i" "$sess" "merged PR and merge commit: read from the hosting service" "$kept" "report before:" "$(sed 's/^/  /' <<<"$CLN_BEFORE")" "report after:" "$(sed 's/^/  /' <<<"$CLN_AFTER")"
  done
}

leak_dir_empty() { # dir desc -> a failure when the case-local temporary directory holds anything (the leak witness)
  local left; left="$(ls -A "$1" 2>/dev/null)"
  [ -z "$left" ] || fail "$2 — the case-local temporary directory is not empty: $(printf '%s' "$left" | head -n 3 | tr '\n' ' ')"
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

rr_ctx_reset() { : > "$FIX/git-ctx.txt"; : > "$FIX/git-env.txt"; : > "$FIX/git-view.txt"; }
rr_ctx_calls() { # main leak [worktree...] -> one line a git call of the shim's log: own|view|foreign TAB subcommand TAB cwd, GIT_DIR and arguments
  # own: the working directory or -C names the reporter's checkout or a linked worktree of it. view: --git-dir (or GIT_DIR) lies under
  # the reporter's box (leak = the temporary directory it makes its box in). foreign: any other repository a call could read.
  local main="$1" leak="$2"; shift 2
  awk -F'\t' -v main="$main" -v leak="$leak" -v wts=" $* " '
    function own(d) { return d == main || index(wts, " " d " ") > 0 }
    { gd = $2; dir = ""; n = split($4, a, " "); i = 1
      while (i <= n) {
        if (a[i] == "-C" && i < n) { dir = a[i + 1]; i += 2 }
        else if ((a[i] == "-c" || a[i] == "--work-tree") && i < n) { i += 2 }
        else if (a[i] ~ /^--git-dir=/) { gd = substr(a[i], 11); i++ }
        else if (a[i] == "--git-dir" && i < n) { gd = a[i + 1]; i += 2 }
        else if (a[i] ~ /^--work-tree=/ || a[i] == "--no-optional-locks" || a[i] == "--no-replace-objects") { i++ }
        else break
      }
      if (gd != "") w = (index(gd, leak "/") == 1) ? "view" : "foreign"
      else if (dir != "") w = own(dir) ? "own" : "foreign"
      else w = own($1) ? "own" : "foreign"
      printf "%s\t%s\t%s\n", w, a[i], "cwd=" $1 " GIT_DIR=" $2 " " $4 }' "$FIX/git-ctx.txt"
}

# --- #1065 / A108 addendum 4 (rules X, H, U and L): the shim's environment and info logs, a foreign comment under a chosen heading ----
# Additive: nothing above changes except rr_init and rr_ctx_reset (they also empty git-env.txt and git-view.txt) and rr_world (it also
# serves the comments that rr_forge_comment writes). The shim modes scopeglobal and scopefail are described in role-resources-726-git.sh.

rr_forge_comment() { # issue heading line... -> a further comment of the foreign login under the heading the caller chose (a new comment, never an edit)
  local issue="$1" heading="$2" f; shift 2
  RR_COMMENT_N=$(( ${RR_COMMENT_N:-0} + 1 ))
  f="$FIX/fcomment.$issue.$RR_COMMENT_N"
  { printf '%s\n\n' "$heading"; [ "$#" -eq 0 ] || printf '%s\n' "$@"; } > "$f"
  RR_ISSUES="$RR_ISSUES $issue"
}

rr_view_env() { # leak -> the lines of the shim's environment log (git-env.txt) of every call that names a git directory under leak: a view in the reporter's box
  awk -F'\t' -v leak="$1" '
    { n = split($1, a, " "); gd = ""
      for (i = 1; i <= n; i++) {
        if (a[i] ~ /^--git-dir=/) gd = substr(a[i], 11)
        else if (a[i] == "--git-dir" && i < n) gd = a[i + 1]
      }
      if (gd != "" && index(gd, leak "/") == 1) print }' "$FIX/git-env.txt"
}
rr_view_env_bad() { # leak -> the lines of rr_view_env that do not carry the closed configuration of rule X; empty output: every call of a view is closed
  # It adds GIT_CONFIG_GLOBAL=/dev/null, GIT_CONFIG_SYSTEM=/dev/null, GIT_CONFIG_NOSYSTEM=1 and GIT_ATTR_NOSYSTEM=1, and clears GIT_CONFIG_COUNT
  # (not set, empty or 0), GIT_CONFIG_PARAMETERS and GIT_CONFIG (not set or empty).
  rr_view_env "$1" | awk -F'\t' '
    { ok = 1
      for (i = 2; i <= NF; i++) v[substr($i, 1, index($i, "=") - 1)] = substr($i, index($i, "=") + 1)
      if (v["GIT_CONFIG_GLOBAL"] != "/dev/null") ok = 0
      if (v["GIT_CONFIG_SYSTEM"] != "/dev/null") ok = 0
      if (v["GIT_CONFIG_NOSYSTEM"] != "1") ok = 0
      if (v["GIT_ATTR_NOSYSTEM"] != "1") ok = 0
      if (!(v["GIT_CONFIG_COUNT"] == "<unset>" || v["GIT_CONFIG_COUNT"] == "" || v["GIT_CONFIG_COUNT"] == "0")) ok = 0
      if (!(v["GIT_CONFIG_PARAMETERS"] == "<unset>" || v["GIT_CONFIG_PARAMETERS"] == "")) ok = 0
      if (!(v["GIT_CONFIG"] == "<unset>" || v["GIT_CONFIG"] == "")) ok = 0
      if (!ok) print }'
}
rr_view_info_extra() { # leak [allowed-name...] -> what a view of the reporter's box held under its info directory besides exclude and the allowed names (A108 addendum 6 Y2a allows attributes), one <git dir>:<name> a line (a link as info: <git dir>:info-is-a-link); empty output: nothing
  local leak="$1"; shift
  awk -F'\t' -v leak="$leak" -v ok=" exclude $* " '
    index($1, leak "/") == 1 {
      if ($2 == "link") print $1 ":info-is-a-link"
      else { n = split($2, a, ":"); for (i = 2; i <= n; i++) if (index(ok, " " a[i] " ") == 0) print $1 ":" a[i] } }' "$FIX/git-view.txt" | sort -u
}
