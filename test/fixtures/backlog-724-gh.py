"""#724 gh adapter: raw REST/Projects-v2 JSON, argv log and reachable witness.

Only a test fake. No comparison logic and no real gh/network fallback. GET
pagination and GraphQL POST queries are allowed; every write is witnessed.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

args = sys.argv[1:]
folder = Path(os.environ['BACKLOG_724_FIXTURE'])
with (folder / 'calls.jsonl').open('a') as stream:
    stream.write(json.dumps(args) + '\n')


def refuse(reason):
    with (folder / 'witness.jsonl').open('a') as stream:
        stream.write(json.dumps({'reason': reason, 'argv': args}) + '\n')
    sys.exit(97)


def option(*names):
    for i, arg in enumerate(args):
        for name in names:
            if arg == name and i + 1 < len(args):
                return args[i + 1]
            if arg.startswith(name + '='):
                return arg[len(name) + 1:]
    return None


if not args or args[0] != 'api':
    refuse('unexpected-command')
method = (option('--method', '-X') or '').upper()
fields = {}
for i, arg in enumerate(args):
    if arg in ('-f', '-F', '--field', '--raw-field') and i + 1 < len(args):
        key, _, value = args[i + 1].partition('=')
        fields[key] = value
if option('--input'):
    source = option('--input')
    fields.update(json.loads(sys.stdin.read() if source == '-' else Path(source).read_text()))
# Endpoint is the first positional operand after api; tolerate leading flags.
skip = False
endpoint = None
valued = ('--method', '-X', '--header', '-H', '-f', '-F', '--field',
          '--raw-field', '--jq', '-q', '--input', '--hostname', '--template', '-t')
for arg in args[1:]:
    if skip:
        skip = False
    elif arg in valued:
        skip = True
    elif not arg.startswith('-') and endpoint is None:
        endpoint = arg.lstrip('/')
graphql = endpoint == 'graphql'
parent_query = None
tag_query = False
query = fields.get('query', '')
with (folder / 'requests.jsonl').open('a') as stream:
    stream.write(json.dumps({'argv': args, 'endpoint': endpoint, 'method': method, 'fields': fields}) + '\n')
if graphql:
    # Reject a mutation even in JSON --input; allow POST *queries*.
    if re.search(r'\bmutation\b', query) or method not in ('', 'GET', 'POST'):
        refuse('graphql-write')
    if not re.search(r'\bquery\b|^\s*\{', query):
        refuse('unrecognized-graphql-query')
    parent_query = re.search(r'\brepository\s*\(', query)
    tag_query = bool(re.search(r'\brefs\s*\(\s*refPrefix\s*:\s*"refs/tags/"', query))
    if parent_query and not re.search(r'\brepository\s*\(\s*owner\s*:\s*"TiesL"\s*,\s*name\s*:\s*"spec-driven-guardrails"\s*\)', query):
        refuse('unexpected-graphql-repository')
    if not parent_query and not tag_query and not re.search(r'\bprojectV2\s*\(|\bnode\s*\(', query):
        refuse('unexpected-graphql-resource')
elif method not in ('', 'GET', 'HEAD') or (fields and method != 'GET'):
    refuse('rest-write')

config = json.loads((folder / 'snapshot.json').read_text())
mode = config.get('failure', '')
if mode == 'network':
    print('fixture network unavailable: token=SECRET_724', file=sys.stderr)
    sys.exit(1)


def emit(value):
    jq = option('--jq', '-q')
    if jq:
        done = subprocess.run(['jq', '-r', jq], input=json.dumps(value), text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        sys.stdout.write(done.stdout)
        sys.exit(done.returncode) if done.returncode else None
    else:
        print(json.dumps(value))


ISSUE_PARENT = re.compile(r'\bissue\s*\(\s*number\s*:\s*(\d+)\s*\)')
if graphql and tag_query:
    if mode == 'tag-exit-1':
        print('tag read failed: token=SECRET_724', file=sys.stderr)
        sys.exit(1)
    response = {'data': {'repository': {'refs': {'nodes': config.get('tags', [])}}}}
    if mode == 'tag-errors':
        response['errors'] = [{'message': 'SERVER_DIAGNOSTIC_724 token=SECRET_724'}]
    if mode == 'tag-malformed':
        response['data']['repository']['refs'] = {'nodes': [{'name': 7, 'target': None}]}
    emit(response)
    sys.exit(0)
if graphql and parent_query:
    # Issue-parent read (A65 addendum 7). Live shape provenance:
    # gh-capture-724-sanitized/11 (top-level parent:null; child parent object
    # with repository.nameWithOwner). Faults touch issue 20 only.
    match = ISSUE_PARENT.search(query)
    if not match or len(ISSUE_PARENT.findall(query)) != 1:
        refuse('unexpected-graphql-issue-query')
    n = int(match[1])
    if mode == 'parent-exit-1' and n == 20:
        print('gh: SERVER_DIAGNOSTIC_724 token=SECRET_724', file=sys.stderr)
        sys.exit(1)
    obj = config['rest'].get('repos/TiesL/spec-driven-guardrails/issues/' + str(n))
    found = isinstance(obj, dict) and str(n) in config['parents']
    issue = {'id': obj['node_id'], 'databaseId': obj['id'], 'number': n, 'url': obj['html_url'],
             'parent': config['parents'][str(n)]} if found else None
    if mode == 'parent-foreign' and n == 20:
        issue['parent'] = dict(issue['parent'], repository={'nameWithOwner': 'Fixture/foreign-724'})
    response = {'data': {'repository': {'issue': issue}}}
    if not found:
        response['errors'] = [{'type': 'NOT_FOUND', 'message': 'SERVER_DIAGNOSTIC_724'}]
    if mode == 'parent-graphql-errors' and n == 20:
        # Exit 0 and data shaped like absence: reading errors as null is unsound.
        issue['parent'] = None
        response['errors'] = [{'message': 'SERVER_DIAGNOSTIC_724 token=SECRET_724'}]
    emit(response)
    sys.exit(0)

if graphql:
    if mode == 'board-denied':
        print('permission denied: token=SECRET_724', file=sys.stderr)
        sys.exit(1)
    if mode == 'graphql-page-two-failure' and 'items-next' in json.dumps(fields):
        sys.exit(1)
    # Nested fieldValues faults: an item's own page 1 or page 2 fails.
    if mode == 'values-page-one-failure' and re.search(r'\bnode\s*\(\s*id\s*:\s*"ITEM_20"', query) \
            and 'values-ITEM_20' not in json.dumps(fields) + query:
        sys.exit(1)
    if mode == 'values-page-two-failure' and 'values-ITEM_20' in json.dumps(fields) + query:
        sys.exit(1)
    project = config['project']
    # Connections deliberately have distinct cursors. A client must finish
    # fields, items AND each item's fieldValues, not merely outer items.
    supplied = json.dumps(fields) + query
    project = json.loads(json.dumps(project))
    for connection, cursor in (('fields', 'fields-next'), ('items', 'items-next')):
        connection_data = project[connection]
        pages = connection_data.pop('_pages')
        second = cursor in supplied
        connection_data['nodes'] = pages[1 if second else 0]
        connection_data['pageInfo'] = {'hasNextPage': not second, 'endCursor': None if second else cursor}
    for item in project['items']['nodes']:
        values = item['fieldValues']
        pages = values.pop('_pages')
        second = 'values-' + item['id'] in supplied
        values['nodes'] = pages[1 if second else 0]
        values['pageInfo'] = {'hasNextPage': not second, 'endCursor': None if second else 'values-' + item['id']}
    if mode == 'cursor-cycle':
        project['items']['pageInfo'] = {'hasNextPage': True, 'endCursor': 'items-next'}
    if mode == 'cursor-truncated':
        project['items']['pageInfo'] = {'hasNextPage': True, 'endCursor': None}
    if mode == 'missing-page-info':
        del project['items']['pageInfo']
    if mode == 'missing-project-field':
        project['fields']['nodes'] = [n for n in project['fields']['nodes'] if n['name'] != 'Horizon']
    node = project
    for page in config['project']['items']['_pages']:
        for item in page:
            if item['id'] in supplied:
                node = json.loads(json.dumps(item))
                pages = node['fieldValues'].pop('_pages')
                second = 'values-' + item['id'] in supplied
                node['fieldValues'].update(nodes=pages[1 if second else 0], pageInfo={
                    'hasNextPage': not second, 'endCursor': None if second else 'values-' + item['id']})
    def selected_values(obj):
        if isinstance(obj, dict):
            typename = obj.get('__typename', '')
            if typename in ('ProjectV2ItemFieldTextValue', 'ProjectV2ItemFieldDateValue', 'ProjectV2ItemFieldIterationValue'):
                # Return the current query's actual typename-only shape when
                # its type fragment is absent, not invented field identities.
                if not re.search(r'\bon\s+' + typename + r'\s*\{', query):
                    return {'__typename': typename}
            return {k: selected_values(v) for k, v in obj.items()}
        if isinstance(obj, list):
            return [selected_values(v) for v in obj]
        return obj
    response = selected_values({'data': {'repositoryOwner': {'projectV2': project}, 'node': node}})
    if mode == 'graphql-errors':
        # Data looks usable: checking only data/null or process exit is unsound.
        response['errors'] = [{'message': 'SERVER_DIAGNOSTIC_724 token=SECRET_724'}]
    emit(response)
    sys.exit(0)

if endpoint is None:
    refuse('missing-endpoint')
repo = 'TiesL/spec-driven-guardrails'
endpoint, _, parameters = endpoint.partition('?')
# No REST /parent fixture exists: live it answers a top-level issue 404
# (gh-capture-724-sanitized/09), so the reporter must not call it at all.
if endpoint not in config['rest']:
    refuse('unexpected-endpoint')
if mode == 'rest-denied' and endpoint == 'repos/' + repo + '/issues/20/dependencies/blocked_by':
    print('403 SERVER_DIAGNOSTIC_724 token=SECRET_724', file=sys.stderr)
    sys.exit(1)
if mode == 'comments-denied' and endpoint == 'repos/' + repo + '/issues/20/comments':
    sys.exit(1)
value = config['rest'][endpoint]
if mode == 'malformed-json' and endpoint == 'repos/' + repo + '/issues':
    print('{bad')
    sys.exit(0)
if mode == 'missing-issue-fields' and endpoint == 'repos/' + repo + '/issues/20':
    emit({'number': 20, 'body': None})
    sys.exit(0)
if isinstance(value, dict) and '_pages' in value:
    if '--paginate' not in args and not re.search(r'(?:^|&)page=\d+', parameters):
        refuse('unpaginated-list')
    pages = value['_pages']
    start = int(re.search(r'(?:^|&)page=(\d+)', parameters)[1]) - 1 if re.search(r'(?:^|&)page=(\d+)', parameters) else 0
    selected = pages[start:] if '--paginate' in args else pages[start:start+1]
    if '--slurp' in args and not (mode == 'page-two-failure' and endpoint == 'repos/' + repo + '/issues'):
        emit(selected)
        sys.exit(0)
    for index, page in enumerate(selected, start):
        if mode == 'page-two-failure' and endpoint == 'repos/' + repo + '/issues' and index == 1:
            print('fixture page two unavailable', file=sys.stderr)
            sys.exit(1)
        emit(page)
else:
    emit(value)
