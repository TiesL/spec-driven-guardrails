"""Read question blocks from the live Markdown register for S42 and S1078.

Synthetic inputs have literal expected answers and do not use this oracle.
"""

import re
import sys
from pathlib import Path


document = Path(sys.argv[1]).read_text(encoding="utf-8")
sections = re.split(r"^## ([a-z0-9-]+)\n", document, flags=re.MULTILINE)
label = "- **Question:**"

for entry_id, section in zip(sections[1::2], sections[2::2]):
    # Split the section into Markdown blocks before looking for the label.
    # Blank lines, unindented text, and field bullets start new blocks.
    blocks = re.split(r"\n(?=[^ \t]|[ \t]*(?:\n|-[ \t]*\*\*|\Z))", section)
    try:
        block = next(block for block in blocks if block.startswith(label))
    except StopIteration:
        sys.exit(f"CHANGES.md — missing Question field for {entry_id}")
    first, *continuations = block.removeprefix(label).lstrip(" \t").split("\n")
    if continuations:
        question = " ".join(part for line in (first, *continuations) if (part := line.strip()))
    else:
        question = first
    print(f"{entry_id}\t{question}")
