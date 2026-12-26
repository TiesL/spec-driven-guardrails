# Freeze resets

Append-only ledger of the freeze restarts (A141, A142, #1028). No test case reads it
and no digest pins it: it is the one place that names the retired freeze identities in
full and lists what each restart dropped. A restart adds a section at the end; an
earlier section is never edited.

A restart replaces every freeze base by the full SHA of the commit that carries the
release tag on `main`, empties the chain of links merged before that commit, and
re-pins the four frozen digests to `git show <that commit>:<path>`. The freeze record
and its loader hold the one base; the S1326 probes keep every retired identity out of
the readers of the freeze.

## Reset 1: v0.14.0 (#1028, A141 D1-D8, A142 D1-D8)

- New base (R): `bf05422a82c5b402f196a1e4062581be15ab570c`, the commit that carries
  tag `v0.14.0`, committed 2026-12-25 (UTC).
- Retired identities:
  - table base (the #706 shared table's base): `255040eb0802798a2f81ff408be4008826873b61`
  - protected base A (the merge-risk fixture's base before the restart): `51178851a1f6fba76e87d046788339c02f874f03`
  - S593 recorded preservation base: `b22b4760fa3dcfd79a1c2557899bd735c6fafefc`
- Kept identity: `16ad3aa0b7f5417c875c25a1ed583c25a4f781c8`, the commit S764's gate,
  guard and session arms run their behavior against. It is a behavior fixture, not a
  freeze base, and S764 keeps it.
- Chain after the restart: two links, #1022 and #1169 (both merged after R), which stay.
- Pair-only invariant: `hooks/git-guardrails` keeps the one pair
  (`feature/*|fix/*) ;;` to `feature/*|fix/*|wip/*) ;;`) as `pair_only` in the record.
  The bytes at R already carry the new text, so S725 asserts the chain holds no pair
  for that path and the record's pair is non-empty.
- Every dropped link and file below was merged at or before R (the commits after R
  that touch the freeze files are #1022's and #1169's, so no link merged after R was dropped).

### Dropped links (one pair file each; 21 links, 88 pairs counting the one folded in from S626's fixture)

| Issue | Pairs | Decision record |
|---|---|---|
| #724 | 7 | A65 |
| #726 | 2 | A68 |
| #782 | 1 | decision D2 on issue 779 (A68 area) |
| #787 | 2 | A68 addendum 2 |
| #684 | 21 (20 in the pair file, 1 folded in from the S626 fixture) | A72 |
| #698 | 4 | A78 |
| #807 | 1 | A80 |
| #832 | 4 | A82 |
| #695 | 2 | A77 D4, addendum 2 D8 |
| #735 | 8 | A95, A97 |
| #699 | 5 | A96, A97 addendum 6 section 8 |
| #953 | 5 | A97 addendum 7 |
| #988 | 1 | D988-1 |
| #762 | 1 | A92 D3, D4, D5' |
| #1010 (with #1108) | 4 | A128 D2, D5 item 5, D205 |
| #1047 | 2 | A96 addendum 1 decisions 6-7 |
| #1131 | 1 | A127 D1 |
| #1076 | 4 | A119 addendum 1 |
| #1065 | 1 | A108 addendum 10, decisions 149 and 156 |
| #1052 | 5 | A113 D11 |
| #981 | 7 | A93 addendum 1 |

The pair files were `test/fixtures/backlog-<issue>-substitutions.json`, one per row
above. Two more pair files went with them: #979 (3 pairs on `hooks/pre-commit`, A104
decision 3) and #762's merge-risk file (2 pairs, A92 D5 and addendum 3). #1022's and
#1169's pair files stay.

### Dropped base table

The #706 table (A64) held 20 pairs over 7 paths:
`hooks/rules.sh` 3, `hooks/git-guardrails` 1 (kept as the pair-only invariant above),
`hooks/pre-commit` 1, `skills/role-contracts/SKILL.md` 6,
`skills/role-contracts/ORCHESTRATOR.md` 2,
`skills/role-contracts/orchestrator-rules.tsv` 5, `test/behavior/orchestrator-scenarios.md` 2.
The record now holds eight paths with empty lists, plus the pair-only entry.

### Dropped inline groups of S593's fixture

S593 held its own pairs beside the chain: the gate group of #828 (7, A89 addendum 2),
the #759 groups (6 + 7 + 2, A90 addenda 1 and 2), the #762 skill group (2), the #735
groups (5 skill, 4 gate, 7 emitter; A97), the #1047 pairs it folded in (2, A96 addendum
1), the agent-dispatch pairs (3; A59 and #685, then #953, A97 addendum 7), the pre-push
pairs (5, A107 addendum 4, #1035), the emitter pairs (2, #1023, A132 D3), the first two
pre-merge-review skill pairs (A62 addendum 1, #713, and A71 addendum 1, #767) and the
#695 and #979 hook pairs it read from the pair files above. S593 now compares every
pinned path with its bytes at R; `SUBSTITUTIONS` is empty, and a link merged after R
registers its group there.

### Dropped from other cases

- S626's fixture held four role-contracts substitution pairs (A71 addendum 1, #767,
  including the #684 fold) and two role-name rename pins (A59). They are gone: its
  expected bytes are the record's bytes for that path, and its mutants are the extra
  byte and the one flipped byte.
- S725's after-table (`AFTER_TABLE`) and its per-link loops are gone; it asserts the
  record, the chain (#1022 and #1169 only), the pair-only entry and the duty controls.
- S855 keeps the QA-scope sentence count and the `qa-scope` pin; its table arms went.
- Retired scenarios (C2): S849, S1015, S1050, S1111, S1189, S1215.
- S849's copies of the kept links' pairs: #1022 (A134 D9 and D10) 2 pairs and #1169 (A146
  decision 1, addendum 1) 1 pair, all on `skills/role-contracts/SKILL.md`, written out a
  second time in `test/fixtures/backlog-698-exact.py` with their place, omission, reverse and
  extra-byte controls. They went with S849 (A142 D7, addendum 4) although the links stay. The
  copies were not at R; the fixture is named at the PR base
  `6c9ad154fdf9745213abaaae700076c1bdd2c139`, where `git cat-file -e` finds it. The shared
  consumers (S725, S626, S659) hold the links' bytes through the chain. Known limit: a change
  to the checklist text in `SKILL.md` together with `new` in the pair file is accepted, as for
  every link after a restart; the pair file's diff and S1352's fenced block are what Review reads.

### Re-pinned digests (S548's snapshots)

SHA-256 of `git show bf05422a82c5b402f196a1e4062581be15ab570c:<path>`:

| Path | Digest | Replaced |
|---|---|---|
| `skills/role-contracts/ORCHESTRATOR.md` | `852e58030cd1cdaaa30b1758ce56656e5dc8169a261503430ea179f6a601af7f` | `7f9e938a251c1c8f67dc57d4bb65d6dfff14873c7fa5b7e17fdab0231cadd56e` |
| `skills/role-contracts/orchestrator-rules.tsv` | `f18817b978caa1e1cb443d2226ba56dfe257aeece15320e92d5d69fed5d7642e` | `a41764d85b4392adcf557389d5d69d84fb8445750cff7bcfe8a1ad4771cd3f99` |
| `test/behavior/orchestrator-scenarios.md` | `0c18ab51ec69e3ac3eb90718ac5f5b073dcec7f1470bdfef1b879549698ecfbd` | `35c9f032e3344764c2a919d25beb68c8169f3076a46a54d49368c6c7237eb638` |
| `test/fixtures/orchestrator-core-pins.tsv` | `95327f050e64412cb917cbf7fd5f946ad22f68b288f0683386c160bec46bfa7e` | `2e1a30b503bd1c294db97e50111fc2759777592b8fffb8597b1cda3a514228d7` |
