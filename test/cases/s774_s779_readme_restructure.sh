#!/usr/bin/env bash
# S774-S779 — the README restructure (#791): section order, the merged audience section, the flow diagram, the moved tables, folded text with its token inventory, and anchors/links.
# Covers: F16
#
# Seam: README.md as text, plus two fixtures copied from base
# 0a4af1e477d45f9e62b4a0e7ed44a1b62592f51f: test/fixtures/readme-791-tables.md
# (the practice table, base lines 77-96, then the mechanism table, base lines
# 282-289) and test/fixtures/readme-791-inventory.txt (the token inventory of
# the folded base text). The checker runs on the real README (expect no
# diagnostic) and then on scratch mutations of it, one per falsifier, each of
# which must produce its own named diagnostic (teeth).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

py="$(mktemp "${TMPDIR:-/tmp}/s774.XXXXXX")"
trap 'rm -f "$py"' EXIT
cat > "$py" <<'PY'
import re, sys
from pathlib import Path

ROOT = Path(sys.argv[1])
README = (ROOT / 'README.md').read_text()
TABLES = (ROOT / 'test/fixtures/readme-791-tables.md').read_text().splitlines()
INVENTORY = [t for t in (ROOT / 'test/fixtures/readme-791-inventory.txt').read_text().splitlines() if t]
split = next(i for i, l in enumerate(TABLES) if l.startswith('| Mechanism |'))
PRACTICE, MECHANISM = TABLES[:split], TABLES[split:]

ORDER = ['How work actually moves', 'Getting started', 'How this repo builds itself', 'Reference']
REMOVED = ["## Who it's for", '## The problem, and the shape of the fix',
           '## Codex CLI and desktop setup', '### Completion and the next conversation (#500)',
           '### A release branch between work items and `main`']
AUDIENCE = ['solo', 'BA/PO/PM', 'team', 'USER-CLAUDE.md', '#282', 'prep/claude-code-plugin/', 'forget',
            'PRD.md', 'TEST-SCENARIOS.md', 'gh pr merge', 'temporary-decision panel',
            'stage-selection panel', 'merge-risk panel']
STAGES = ['PRD requirement', 'test scenario', 'approve the scenario', 'approve the issue',
          'failing test first', 'implement', 'open a PR', 'check', 'pre-merge-review', 'Marker',
          'Merge guard', 'Merge blocked', 'own review', 'confirm merge, explicitly', 'Merge to main',
          'tag a release', 'deploy', 'BA/PO/PM']
BACKLOG = "### Keeping this repository's backlog current"


def headings(lines):
    """(index, level, text) for every heading outside fenced code."""
    out, fence = [], False
    for i, line in enumerate(lines):
        if line.startswith('```'):
            fence = not fence
            continue
        m = None if fence else re.match(r'^(#{1,6}) (.*)$', line)
        if m:
            out.append((i, len(m.group(1)), m.group(2)))
    return out


def section(lines, title):
    """Lines of the '## title' section (heading excluded), or None."""
    hs = headings(lines)
    for n, (i, lvl, text) in enumerate(hs):
        if lvl == 2 and text == title:
            end = next((j for j, l2, _ in hs[n + 1:] if l2 == 2), len(lines))
            return i, end
    return None


def paragraphs(lines):
    para = []
    for line in lines + ['']:
        if line.strip():
            para.append(line)
        elif para:
            yield ' '.join(para)
            para = []


def para_has(lines, *eres):
    return any(all(re.search(e, p, re.I) for e in eres) for p in paragraphs(lines))


def slug(text):
    s = re.sub(r'[^\w\- ]', '', text.lower())
    return s.replace(' ', '-')


def block_at(lines, block):
    return [i for i in range(len(lines) - len(block) + 1) if lines[i:i + len(block)] == block]


def check(text):
    d = []
    lines = text.split('\n')
    hs = headings(lines)
    h2 = [(i, t) for i, lvl, t in hs if lvl == 2]
    titles = [t for _, t in h2]
    flat = re.sub(r'\s+', ' ', text)

    # ---- S774: order and removed headings --------------------------------
    if not titles or titles[0] != 'Releases and their themes':
        d.append('S774/first-heading')
    if len(titles) < 2 or titles[1] in ORDER + ['Releases and their themes']:
        d.append('S774/audience-second')
    pos = []
    for t in ORDER:
        c = titles.count(t)
        if c != 1:
            d.append('S774/count/' + t)
        pos.append(titles.index(t) if t in titles else -1)
    if -1 not in pos and (pos != sorted(pos) or pos[0] < 2):
        d.append('S774/order')
    if titles and titles[-1] != 'Reference':
        d.append('S774/reference-last')
    for h in REMOVED:
        if h in lines:
            d.append('S774/removed-heading/' + h)
    gs = section(lines, 'Getting started')
    if gs and not any(lvl == 3 and 'Codex' in t for i, lvl, t in hs if gs[0] < i < gs[1]):
        d.append('S774/getting-started-codex-heading')
    hb = section(lines, 'How this repo builds itself')
    if hb:
        h3 = ['### ' + t for i, lvl, t in hs if hb[0] < i < hb[1] and lvl == 3]
        if h3 != [BACKLOG]:
            d.append('S774/builds-itself-subsections')

    # ---- S775: one audience/problem/solution section ---------------------
    if len(h2) >= 2:
        a0 = h2[1][0]
        a1 = h2[2][0] if len(h2) > 2 else len(lines)
        sec = re.sub(r'\s+', ' ', '\n'.join(lines[a0 + 1:a1])).lower()
        for tok in AUDIENCE:
            if tok.lower() not in sec:
                d.append('S775/token/' + tok)
        if all(t in sec for t in ('solo', 'forget', 'prd.md')):
            if not sec.index('solo') < sec.index('forget') < sec.index('prd.md'):
                d.append('S775/order')

    # ---- S776: the flow diagram ------------------------------------------
    hw = section(lines, 'How work actually moves')
    mer = []
    if hw:
        body = lines[hw[0] + 1:hw[1]]
        starts = [i for i, l in enumerate(body) if l.strip() == '```mermaid']
        if len(starts) != 1:
            d.append('S776/mermaid-count')
        else:
            s = starts[0] + 1
            e = next((j for j in range(s, len(body)) if body[j].startswith('```')), len(body))
            mer = body[s:e]
    else:
        d.append('S776/no-section')
    if mer:
        if not mer[0].strip().startswith('flowchart'):
            d.append('S776/flowchart')
        for n, l in enumerate(mer):
            if l.count('"') % 2:
                d.append('S776/odd-quotes/%d' % n)
            # raw check: no text between a pair of quotes holds < or > (GitHub's renderer
            # may strip a raw <word> from a label as an HTML tag)
            for seg in re.findall(r'"([^"]*)"', l):
                if '<' in seg or '>' in seg:
                    d.append('S776/raw-angle/%d' % (n + 1))
                    break
        # token matching runs on a copy with the Mermaid entity codes decoded
        mer = [l.replace('#lt;', '<').replace('#gt;', '>') for l in mer]
        node_re = re.compile(r'(\w+)\s*[\[\(\{>]+"([^"]*)"[\]\)\}]+')
        labels = {}
        edges = []
        for l in mer[1:]:
            for nid, lab in node_re.findall(l):
                labels[nid] = lab
            bare = node_re.sub(lambda m: m.group(1), l)
            for m in re.finditer(r'(\w+)\s*(?:-->|-\.->|==>)\s*(?:\|"?([^|"]*)"?\|)?\s*(?=(\w+))', bare):
                edges.append((m.group(1), m.group(3), m.group(2) or ''))
        for a, b, _ in edges:
            for nid in (a, b):
                if nid not in labels:
                    d.append('S776/undefined-node/' + nid)
        alltext = ' '.join(labels.values())
        for tok in STAGES:
            if tok not in alltext:
                d.append('S776/stage/' + tok)
        wip = [k for k, v in labels.items() if 'wip/<issue' in v]
        if len(wip) != 1 or 'branch' not in labels[wip[0]] or \
                'feature/' in labels[wip[0]] or 'fix/' in labels[wip[0]]:
            d.append('S776/wip-branch-node')
        if any(re.search('create', v, re.I) and ('feature/' in v or 'fix/' in v) for v in labels.values()):
            d.append('S776/creates-feature-fix')
        if not any('checkpoint' in v and 'push' in v for v in labels.values()):
            d.append('S776/checkpoint-push')
        pr = [v for v in labels.values() if 'open a PR' in v]
        if not pr or not all('feature/' in v and 'fix/' in v for v in pr):
            d.append('S776/pr-publication-branch')
        rel = [k for k, v in labels.items() if 'release/<epic' in v]
        if len(rel) != 1:
            d.append('S776/release-node')
        elif 'optional' not in labels[rel[0]].lower() and \
                not any(b == rel[0] and 'optional' in lab.lower() for a, b, lab in edges):
            d.append('S776/release-optional')
    prac = block_at(lines, PRACTICE)
    skip = set(range(prac[0], prac[0] + len(PRACTICE))) if prac else set()
    for n, l in enumerate(lines):
        if n not in skip and re.search('commit', l, re.I) and ('feature/' in l or 'fix/' in l) and 'wip/' not in l:
            d.append('S776/commit-on-feature-fix/%d' % (n + 1))

    # ---- S777: the two tables in Reference, with pointers ----------------
    ref = section(lines, 'Reference')
    for name, block in (('practice', PRACTICE), ('mechanism', MECHANISM)):
        at = block_at(lines, block)
        if len(at) != 1:
            d.append('S777/%s-once' % name)
        elif not ref or at[0] < ref[0]:
            d.append('S777/%s-after-reference' % name)
    mat = block_at(lines, MECHANISM)
    if ref and len(mat) == 1:
        closes = [i for i in range(ref[0], mat[0]) if lines[i].strip() == '</details>']
        if not closes:
            d.append('S777/mechanism-after-details')
        else:
            between = lines[closes[0] + 1:mat[0]]
            if any(l.startswith('## ') or re.match(r'^\|[ :|-]*---', l) for l in between):
                d.append('S777/mechanism-directly-after-details')
    if hw:
        body = lines[hw[0] + 1:hw[1]]
        if any(l.startswith('| Stage |') for l in body):
            d.append('S777/practice-table-in-how-work')
        if any(re.search('practice', l, re.I) and re.search(r'\b(below|above)\b', l, re.I) for l in body):
            d.append('S777/below-above-pointer')
    if gs:
        after_ref = {slug(t) for i, lvl, t in hs if ref and i > ref[0]}
        ok = False
        for l in lines[gs[0] + 1:gs[1]]:
            if re.search('mechanism', l, re.I):
                if re.search(r'\bReference\b', l) or any(a in after_ref for a in re.findall(r'\]\(#([^)]+)\)', l)):
                    ok = True
        if not ok:
            d.append('S777/getting-started-pointer')

    # ---- S778: inventory and placement -----------------------------------
    for tok in INVENTORY:
        if tok not in flat:
            d.append('S778/inventory/' + tok)
    def sec_flat(bounds):
        return re.sub(r'\s+', ' ', '\n'.join(lines[bounds[0] + 1:bounds[1]])) if bounds else ''
    hwf = sec_flat(hw)
    for tok in ('Product', 'Architect', 'QA', 'Developer', 'Reviewer', 'role-contracts', '#500', '/clear',
                '/new', 'New chat', 'docs/completion-runtime-evidence.md', 'release/<epic',
                'release-branch-workflow', 'holistic'):
        if tok not in hwf:
            d.append('S778/how-work/' + tok)
    hwl = lines[hw[0] + 1:hw[1]] if hw else []
    if not para_has(hwl, 'release', 'reminder', r'\b(no|not|without)\b'):
        d.append('S778/how-work/completion-paragraph')
    if not para_has(hwl, 'release', 'main', 'maintainer', 'confirm'):
        d.append('S778/how-work/release-confirm-paragraph')
    gsf = sec_flat(gs)
    codex_lines = [t for t in INVENTORY if 'adopt.sh"' in t and '--runtime codex' in t]
    if len(codex_lines) != 2:
        d.append('S778/inventory-codex-lines')
    for tok in codex_lines + ['merge-preflight.sh', 'process-multi-agent-roles', 'compliance-evidence.sh',
                              'gh repo set-default', 'role:<name>']:
        if tok not in gsf:
            d.append('S778/getting-started/' + tok)
    if gs:
        gsl = lines[gs[0] + 1:gs[1]]
        paras, para = [], []
        for l in gsl + ['']:
            if l.strip():
                para.append(l)
            elif para:
                paras.append(re.sub(r'\s+', ' ', ' '.join(para)).lower()); para = []
        st = [p for p in paras if 'runtime-hooks: not-installed' in p]
        if not st or not all(('opt-in' in p or '--hooks' in p) and 'without' in p for p in st):
            d.append('S778/status-needs-no-opt-in')
    if hb:
        hbl = lines[hb[0] + 1:hb[1]]
        cut = next((n for n, l in enumerate(hbl) if l == BACKLOG), len(hbl))
        if not para_has(hbl[:cut], r'this repo\b|this repository', 'workflow|dogfood'):
            d.append('S778/dogfooding-paragraph')

    # ---- S779: anchors and relative links --------------------------------
    seen, slugs = {}, set()
    for i, lvl, t in hs:
        s = slug(t)
        if s in seen:
            seen[s] += 1
            s = '%s-%d' % (s, seen[s])
        else:
            seen[s] = 0
        slugs.add(s)
    fence = False
    for line in lines:
        if line.startswith('```'):
            fence = not fence
            continue
        if fence:
            continue
        for target in re.findall(r'\]\(([^)\s]+)\)', line):
            if re.match(r'^[a-z][a-z0-9+.-]*:', target, re.I):
                continue
            if target.startswith('#'):
                if target[1:] not in slugs:
                    d.append('S779/anchor/' + target)
            else:
                path = target.split('#', 1)[0]
                if path and not (ROOT / path).exists():
                    d.append('S779/path/' + target)
    return d


failures = 0
def report(msg):
    global failures
    failures += 1
    print('FAIL: ' + msg)

real = check(README)
for diag in real:
    report('README.md: ' + diag)

# ---- Falsifiers: each scratch mutation must produce its own diagnostic ---
def mutate_section_token(text, tok):
    lines = text.split('\n')
    hs = [(i, t) for i, lvl, t in headings(lines) if lvl == 2]
    if len(hs) < 3:
        return text
    a, b = hs[1][0], hs[2][0]
    sec = '\n'.join(lines[a + 1:b])
    sec = re.sub(re.escape(tok), 'XXXX', sec, flags=re.I)
    return '\n'.join(lines[:a + 1]) + '\n' + sec + '\n' + '\n'.join(lines[b:])

def first_heading_with(text, word):
    return next((l for l in text.split('\n') if l.startswith('### ') and word in l), None)

NEW_BUILD_ROW = ("| Build | Trunk-based branching (GitHub Flow) | short-lived work on `wip/<issue>-<slug>`, "
                 "cut from `main` (or the epic's release branch); `feature/<issue>-<slug>` or "
                 "`fix/<issue>-<slug>` is the PR branch and receives promoted, checked heads; "
                 "issue number required in the name |")
OLD_BUILD_ROW = ("| Build | Trunk-based branching (GitHub Flow) | short-lived `feature/`/`fix/` branches "
                 "off `main`, issue number required in the name |")

falsifiers = [
    # #793: the Build row is pinned to the corrected text; old text and any one-character drift fail.
    ('S777/practice-once', README.replace(NEW_BUILD_ROW, OLD_BUILD_ROW)),
    ('S777/practice-once', README.replace(NEW_BUILD_ROW, NEW_BUILD_ROW.replace('PR branch', 'PR Branch'))),
    ('S774/removed-heading/## Who it\'s for', README + "\n## Who it's for\n"),
    ('S774/first-heading', '## Above\n\n' + README),
    ('S774/reference-last', README + '\n## After reference\n'),
    ('S774/getting-started-codex-heading',
     README.replace(first_heading_with(README, 'Codex') or '\0', '### Runtime setup')),
    ('S774/builds-itself-subsections',
     README.replace(BACKLOG, '### Five roles instead of one session\n\n' + BACKLOG)),
    ('S775/order', None),
    ('S776/release-optional', None),
    ('S776/wip-branch-node', None),
    ('S776/raw-angle', None),
    ('S776/odd-quotes', None),
    ('S776/undefined-node/ZZ', None),
    ('S777/practice-after-reference', None),
    ('S777/mechanism-once', None),
    ('S777/mechanism-directly-after-details', None),
    ('S777/getting-started-pointer', None),
    ('S777/below-above-pointer', None),
    ('S778/how-work/#500', None),
    ('S778/status-needs-no-opt-in', README.replace('without\nopt-in', 'after\nopt-in')),
    ('S778/getting-started/gh repo set-default', None),
    ('S779/anchor/#a-release-branch-between-work-items-and-main',
     README + '\nSee [gone](#a-release-branch-between-work-items-and-main).\n'),
    ('S779/path/docs/missing.md', README + '\nSee [missing](docs/missing.md).\n'),
]

lines = README.split('\n')
hw = section(lines, 'How work actually moves')
gs = section(lines, 'Getting started')
ref = section(lines, 'Reference')
hb = section(lines, 'How this repo builds itself')

def mer_mutation(fn):
    out = []
    for n, l in enumerate(lines):
        out.append(fn(l) if hw and hw[0] < n < hw[1] else l)
    return '\n'.join(out)

def move_block(block, dest_after_line):
    at = block_at(lines, block)
    if len(at) != 1:
        return README
    rest = lines[:at[0]] + lines[at[0] + len(block):]
    k = rest.index(dest_after_line) + 1
    return '\n'.join(rest[:k] + [''] + block + [''] + rest[k:])

def relocate_paragraph(token, title):
    """Move every paragraph of How work actually moves that holds token to the end of section title."""
    if not hw:
        return README
    out = list(lines)
    body = out[hw[0] + 1:hw[1]]
    keep, moved, para = [], [], []
    for l in body + ['']:
        if l.strip():
            para.append(l)
            continue
        if para:
            (moved if token in ' '.join(para) else keep).extend(para + [''])
            para = []
    if not moved:
        return README
    new = out[:hw[0] + 1] + keep + out[hw[1]:]
    return '\n'.join(new) + '\n\n' + '\n'.join(moved) if title == 'end' else '\n'.join(new)

def relocate_from_getting_started(token):
    if not gs:
        return README
    out = list(lines)
    body = out[gs[0] + 1:gs[1]]
    keep, moved, para = [], [], []
    for l in body + ['']:
        if l.strip():
            para.append(l)
            continue
        if para:
            (moved if token in ' '.join(para) else keep).extend(para + [''])
            para = []
    hbi = out.index(BACKLOG)
    new = out[:gs[0] + 1] + keep + out[gs[1]:hbi] + moved + out[hbi:]
    return '\n'.join(new)

ordered = []
for diag, text in falsifiers:
    if diag == 'S775/order':
        hs2 = [(i, t) for i, lvl, t in headings(lines) if lvl == 2]
        a, b = hs2[1][0], hs2[2][0]
        body = lines[a + 1:b]
        paras, para = [], []
        for l in body + ['']:
            if l.strip():
                para.append(l)
            elif para:
                paras.append(para); para = []
        solo = [p for p in paras if 'solo' in ' '.join(p).lower()]
        others = [p for p in paras if p not in solo]
        newbody = []
        for p in others + solo:
            newbody += p + ['']
        text = '\n'.join(lines[:a + 1] + [''] + newbody + lines[b:])
    elif diag == 'S776/release-optional':
        text = mer_mutation(lambda l: re.sub('optional', 'possible', l, flags=re.I) if ('release/<epic' in l or '|' in l) else l)
    elif diag == 'S776/wip-branch-node':
        text = mer_mutation(lambda l: l.replace('wip/#lt;issue#gt;-#lt;slug#gt;', 'feature/#lt;issue#gt;-...'))
    elif diag == 'S776/raw-angle':
        text = mer_mutation(lambda l: l.replace('#lt;epic#gt;', '<epic>'))
    elif diag == 'S776/odd-quotes':
        text = mer_mutation(lambda l: l.replace('flowchart TD', 'flowchart TD\n    ZQ["unmatched]', 1))
    elif diag == 'S776/undefined-node/ZZ':
        text = mer_mutation(lambda l: l.replace('flowchart TD', 'flowchart TD\n    A --> ZZ', 1))
    elif diag == 'S777/practice-after-reference':
        text = move_block(PRACTICE, '## How work actually moves')
    elif diag == 'S777/mechanism-once':
        text = README + '\n' + '\n'.join(MECHANISM) + '\n'
    elif diag == 'S777/mechanism-directly-after-details':
        at = block_at(lines, MECHANISM)
        text = '\n'.join(lines[:at[0]] + ['| a | b |', '|---|---|', '| 1 | 2 |', ''] + lines[at[0]:]) if at else README
    elif diag == 'S777/getting-started-pointer':
        text = '\n'.join(l if not (gs and gs[0] < n < gs[1] and re.search('mechanism', l, re.I)) else 'pointer removed'
                         for n, l in enumerate(lines))
    elif diag == 'S777/below-above-pointer':
        text = README.replace('## How work actually moves\n', '## How work actually moves\n\nSee the practice table below.\n', 1)
    elif diag == 'S778/how-work/#500':
        text = relocate_paragraph('#500', 'end')
    elif diag == 'S778/getting-started/gh repo set-default':
        text = relocate_from_getting_started('gh repo set-default')
    ordered.append((diag, text))

# Teeth for S775 tokens and S778 inventory: delete each, one at a time.
for tok in AUDIENCE:
    ordered.append(('S775/token/' + tok, mutate_section_token(README, tok)))
for tok in ('PRD requirement', 'Merge blocked', 'confirm merge, explicitly', 'BA/PO/PM'):
    ordered.append(('S776/stage/' + tok, mer_mutation(lambda l, t=tok: l.replace(t, 'XXXX'))))
for tok in ('`gh repo set-default`', '#701', 'docs/codex-dry-runs.md',
            '"$SPEC_DRIVEN_GUARDRAILS_DIR/adopt.sh" --status --runtime codex /path/to/project'):
    ordered.append(('S778/inventory/' + tok.strip('`'), README.replace(tok, 'XXXX')))

for diag, text in ordered:
    if text is None or text == README:
        report('falsifier %s: mutation did not apply to the current README' % diag)
        continue
    got = check(text)
    if not any(g == diag or g.startswith(diag + '/') for g in got):
        report('falsifier %s: not detected (got: %s)' % (diag, ', '.join(got[:5]) or 'nothing'))

print('checked: %d diagnostics on README.md, %d falsifiers' % (len(real), len(ordered)))
sys.exit(1 if failures else 0)
PY
out="$(python3 -I "$py" "$TEST_REPO_ROOT" 2>&1)"
rc=$?
printf '%s\n' "$out" | grep -v '^checked:' | sed 's/^/    /' >&2
[ "$rc" -eq 0 ] || fail "S774-S779 — README restructure checks failed (see above)"

test_done
