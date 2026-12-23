"""#726 gh adapter: read-only fake with an argv log and a write witness.

Only a test fake. It serves the reads role-resources.sh may need and refuses
every write (witness.jsonl, exit 97). A read it does not serve is logged in
unsupported.jsonl and exits 1, so the Developer sees which read to change.
World: $RR726_FIXTURE/world.json
  repo, pages {issue: [[comment...], ...]}, issues {n: {state}}, prs [...],
  failure: "" | "all" | "pulls" | "issues"
  login: what `gh api user` reports as the authenticated account ("" = empty)
  user_failure: true makes `gh api user` exit 1
  clone_url: what `gh api repos/{owner}/{repo}` answers as .clone_url (#1065, A108 addendum 3 rule R); GH_REPO in the
    environment answers the clone URL of the repository it names instead
  repo_failure: true makes `gh api repos/{owner}/{repo}` exit 1
  prs[].head_repo: the repository that a pull request's HEAD lies in ("owner/name"; empty or absent = the repository
    above, the one the reporter verifies). A fork's pull request names another repository (#1065, review round 17,
    `cleanup-pr-match-loses-head-repository`): the REST object carries head.repo (id, name, full_name, owner.login,
    clone_url, html_url, fork), head.user.login and an owner-qualified head.label, the way the hosting service does,
    and the CLI object carries isCrossRepository, headRepository and headRepositoryOwner.
Every comment carries user.login (A68 Addendum 1, #779): the comment's own
"login", defaulting to the world's login.
"""
import hashlib
import json
import os
import re
import subprocess
import sys
import urllib.parse
from pathlib import Path

args = sys.argv[1:]
folder = Path(os.environ['RR726_FIXTURE'])
with (folder / 'calls.jsonl').open('a') as stream:
    stream.write(json.dumps(args) + '\n')


def log(name, **kw):
    with (folder / name).open('a') as stream:
        stream.write(json.dumps(dict(kw, argv=args)) + '\n')


def refuse(reason):
    log('witness.jsonl', reason=reason)
    print('fake gh: write refused: ' + reason, file=sys.stderr)
    sys.exit(97)


def unsupported(reason):
    log('unsupported.jsonl', reason=reason)
    print('fake gh: read not served: ' + reason, file=sys.stderr)
    sys.exit(1)


def option(*names):
    for i, arg in enumerate(args):
        for name in names:
            if arg == name and i + 1 < len(args):
                return args[i + 1]
            if arg.startswith(name + '='):
                return arg[len(name) + 1:]
    return None


world = json.loads((folder / 'world.json').read_text())
failure = world.get('failure', '')
if failure == 'all':
    print('fixture network unavailable', file=sys.stderr)
    sys.exit(1)
repo = world['repo']


def emit(value, jq=None):
    if jq:
        # bytes, not text: universal newlines would turn a CR in a log line into a line break (#787 C3)
        done = subprocess.run(['jq', '-r', jq], input=json.dumps(value).encode(),
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        sys.stdout.flush()
        sys.stdout.buffer.write(done.stdout)
        sys.stdout.buffer.flush()
        if done.returncode:
            sys.stderr.write(done.stderr.decode())
            sys.exit(done.returncode)
    else:
        print(json.dumps(value))


def merge_commit(p):
    # #1065, A108 addendum 10: a merged PR answers the commit its merge made (a 40-hex id the fixture derives from the PR number);
    # a PR that is not merged answers none. The reporter may read it; no fixture arm depends on its value.
    return '%040x' % (0xfeed0000 + p['number']) if p['merged'] else None


def repo_id(full_name):
    # a stable stand-in for the numeric repository id: one name always gets the same id, another name another one
    return int(hashlib.sha1(full_name.encode()).hexdigest()[:7], 16)


def repo_url(full_name):
    # the clone URL of a repository: the verified repository's is the world's (the fixture origin unless a case says otherwise);
    # any other repository (a fork) is a fixture path of its own, as GH_REPO makes one below
    if full_name == repo:
        return world.get('clone_url', '')
    return os.path.join(os.environ.get('RR_W', ''), full_name.replace('/', '-') + '.git')


def repo_obj(full_name):
    # what the hosting service says about a repository inside a pull request (and, for the verified one, in the repository read)
    owner, _, name = full_name.partition('/')
    return {'id': repo_id(full_name), 'name': name, 'full_name': full_name, 'private': True,
            'owner': {'login': owner}, 'html_url': 'https://github.com/' + full_name,
            'fork': full_name != repo, 'clone_url': repo_url(full_name)}


def head_repo_of(p):
    # #1065, review round 17: the repository a pull request's head lies in (the verified repository unless the world says another)
    return p.get('head_repo') or repo


def pr_rest(p):
    hr = head_repo_of(p)
    owner = hr.split('/')[0]
    return {'number': p['number'], 'state': p['state'], 'merged': p['merged'],
            'merged_at': '2026-11-28T10:00:00Z' if p['merged'] else None,
            'merge_commit_sha': merge_commit(p),
            'html_url': 'https://github.com/%s/pull/%d' % (repo, p['number']),
            'title': 'fixture', 'draft': False,
            'head': {'ref': p['head'], 'label': owner + ':' + p['head'], 'user': {'login': owner}, 'repo': repo_obj(hr)},
            'base': {'ref': p['base'], 'label': repo.split('/')[0] + ':' + p['base'], 'repo': repo_obj(repo)}}


def pr_cli(p):
    state = 'MERGED' if p['merged'] else p['state'].upper()
    hr = head_repo_of(p)
    return {'number': p['number'], 'state': state,
            'mergedAt': '2026-11-28T10:00:00Z' if p['merged'] else None,
            'mergeCommit': {'oid': merge_commit(p)} if p['merged'] else None,
            'url': 'https://github.com/%s/pull/%d' % (repo, p['number']),
            'title': 'fixture', 'isDraft': False,
            'headRefName': p['head'], 'baseRefName': p['base'],
            'isCrossRepository': hr != repo,
            'headRepositoryOwner': {'login': hr.split('/')[0]},
            'headRepository': {'name': hr.split('/')[1]}}


def pr_filter(state, head, base):
    out = []
    owner = None
    if head and ':' in head:   # the REST `head=<owner>:<branch>` filter names the head's owner too
        owner, _, head = head.partition(':')
    for p in world['prs']:
        if state == 'open' and p['state'] != 'open':
            continue
        if state == 'closed' and p['state'] != 'closed':
            continue
        if head and p['head'] != head:
            continue
        if owner and head_repo_of(p).split('/')[0] != owner:
            continue
        if base and p['base'] != base:
            continue
        out.append(p)
    return out


if not args:
    unsupported('no arguments')
cmd = args[0]
jq = option('--jq', '-q')
if cmd == 'api':
    method = (option('--method', '-X') or '').upper()
    has_fields = any(a in ('-f', '-F', '--field', '--raw-field', '--input') for a in args)
    if method not in ('', 'GET', 'HEAD') or (has_fields and method != 'GET'):
        refuse('rest-write')
    valued = ('--method', '-X', '--header', '-H', '-f', '-F', '--field', '--raw-field',
              '--jq', '-q', '--input', '--hostname', '--template', '-t', '--cache')
    skip, endpoint = False, None
    for arg in args[1:]:
        if skip:
            skip = False
        elif arg in valued:
            skip = True
        elif not arg.startswith('-') and endpoint is None:
            endpoint = arg.lstrip('/')
    if endpoint is None:
        unsupported('no endpoint')
    if endpoint.startswith('graphql'):
        unsupported('graphql')
    path, _, query = endpoint.partition('?')
    params = dict(urllib.parse.parse_qsl(query))
    for i, arg in enumerate(args):
        if arg in ('-f', '-F', '--field', '--raw-field') and i + 1 < len(args):
            k, _, v = args[i + 1].partition('=')
            params[k] = v
    if path == 'user':
        if world.get('user_failure'):
            print('fake gh: user read failed', file=sys.stderr)
            sys.exit(1)
        emit({'login': world.get('login', 'orch-maintainer')}, jq)
        sys.exit(0)
    path = path.replace('{owner}/{repo}', repo)
    if path == 'repos/' + repo:
        # #1065, A108 addendum 3 (rule R): which repository do the {owner}/{repo} calls resolve to? The answer is the
        # world's clone_url (the fixture origin unless the case asks for another), or, when GH_REPO is set in the
        # reporter's environment, the clone URL of the repository that GH_REPO names (a fixture repository is a
        # local path: $RR_W/<owner>-<name>.git). Only this one read follows GH_REPO: every other read keeps serving
        # the one registry of the world, so a reporter that reads it anyway finds a registry that would read `due`.
        if world.get('repo_failure'):
            print('fake gh: repository read failed', file=sys.stderr)
            sys.exit(1)
        url = world.get('clone_url', '')
        if os.environ.get('GH_REPO'):
            url = os.path.join(os.environ.get('RR_W', ''), os.environ['GH_REPO'].replace('/', '-') + '.git')
        # the verified repository, as the hosting service describes it: the fields of a pull request's head.repo and base.repo are these
        # (id, owner.login, html_url, fork) and the world's clone_url, so a reader may compare a head's repository with it by any of them
        emit(dict(repo_obj(repo), clone_url=url), jq)
        sys.exit(0)
    prefix = 'repos/' + repo + '/'
    if not path.startswith(prefix):
        unsupported('endpoint ' + path)
    rest = path[len(prefix):]
    m = re.fullmatch(r'issues/(\d+)/comments', rest)
    if m:
        pages = world['pages'].get(m[1], [[]])
        pages = [[dict(c, user={'login': c.get('login', world.get('login', 'orch-maintainer'))})
                  for c in page] for page in pages]
        if '--paginate' not in args:
            emit(pages[0], jq)
        elif '--slurp' in args:
            emit(pages, jq)
        else:
            for page in pages:
                emit(page, jq)
        sys.exit(0)
    m = re.fullmatch(r'issues/(\d+)', rest)
    if m:
        if failure == 'issues':
            sys.exit(1)
        issue = world['issues'].get(m[1])
        if issue is None:
            sys.exit(1)
        emit({'number': int(m[1]), 'state': issue['state'],
              'state_reason': issue.get('reason'),
              'html_url': 'https://github.com/%s/issues/%s' % (repo, m[1])}, jq)
        sys.exit(0)
    if rest == 'pulls' or re.fullmatch(r'pulls/\d+', rest):
        if failure == 'pulls':
            sys.exit(1)
        if rest == 'pulls':
            head = params.get('head') or None
            emit([pr_rest(p) for p in pr_filter(params.get('state', 'open'), head,
                                                params.get('base'))], jq)
        else:
            n = int(rest.split('/')[1])
            found = [p for p in world['prs'] if p['number'] == n]
            if not found:
                sys.exit(1)
            emit(pr_rest(found[0]), jq)
        sys.exit(0)
    unsupported('endpoint ' + rest)
elif cmd == 'pr' and len(args) > 1 and args[1] in ('list', 'view'):
    if failure == 'pulls':
        sys.exit(1)
    state = (option('--state', '-s') or 'open').lower()
    head = option('--head', '-H')
    base = option('--base', '-B')
    items = [pr_cli(p) for p in pr_filter(state, head, base)]
    if args[1] == 'view':
        target = [a for a in args[2:] if not a.startswith('-')]
        sel = [p for p in world['prs'] if target and (str(p['number']) == target[0] or p['head'] == target[0])]
        if not sel:
            sys.exit(1)
        emit(pr_cli(sel[0]), jq)
    else:
        emit(items, jq)
    sys.exit(0)
elif cmd == 'issue' and len(args) > 1 and args[1] == 'view':
    n = [a for a in args[2:] if a.isdigit()]
    issue = world['issues'].get(n[0]) if n else None
    if failure == 'issues' or issue is None:
        sys.exit(1)
    emit({'number': int(n[0]), 'state': issue['state'].upper(), 'stateReason': issue.get('reason')}, jq)
    sys.exit(0)
elif cmd == 'repo' and len(args) > 1 and args[1] == 'view':
    emit({'nameWithOwner': repo, 'owner': {'login': repo.split('/')[0]}, 'name': repo.split('/')[1]}, jq)
    sys.exit(0)
elif cmd == 'auth':
    sys.exit(0)
elif cmd in ('pr', 'issue', 'repo', 'release', 'label', 'workflow', 'run', 'project'):
    refuse('write-or-unlisted-command: ' + ' '.join(args[:2]))
else:
    unsupported('command ' + cmd)
