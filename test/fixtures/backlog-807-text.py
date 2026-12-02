"""#807 exact placement of adopter-neutral deferred-lows contract paragraphs."""
from pathlib import Path
import re
import sys

root = Path(sys.argv[1])
roles = (root / 'skills/role-contracts/SKILL.md').read_text()
release = (root / 'skills/release-branch-workflow/SKILL.md').read_text()
filing = ('**Filing deferred lows.** The bundle issue OR40 files carries the label `deferred-lows` and is\n'
          'a sub-issue of the open epic for its theme. With no fitting theme it goes under the open epic\n'
          'labelled both `epic` and `deferred-lows`, which holds about 10 open issues at most. A bundle that\n'
          'sweeps deferred lows starts with a triage pass that closes lows made stale by later changes.')
archive = ('4. **After the tag, archive closed items from the project board.** Once the maintainer has\n'
           '   merged the release into `main`, the release is tagged and the release items\' Status is\n'
           '   set, archive every board item closed before the tag; an item closed after the tag waits\n'
           '   for the next release. A project without a board skips this step.')
errors = []
if roles.count(filing) != 1:
    errors.append('filing paragraph absent or duplicated')
if not (roles.find('**Disposition**') < roles.find(filing) < roles.find('A finding names the defect')):
    errors.append('filing paragraph not after Disposition')
if release.count(archive) != 1:
    errors.append('archive step absent or duplicated')
section = release.split('## Completing a release branch', 1)[-1].split('\n## ', 1)[0]
if section.count(archive) != 1 or section.find(archive) < section.find('3.'):
    errors.append('archive step not fourth in release completion')
if re.search(r'#[0-9]+|project 1|backlog-drift', filing + archive):
    errors.append('contract text contains SDG-specific identifier')
for error in errors:
    print('FAIL S864: ' + error)
sys.exit(bool(errors))
