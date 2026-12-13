# Offline seam for the #1035 matrix (QA proposal, to agree before the build)

Status: **proposed by QA**, 2026-12-11, for S1085-S1099. A107 names the
runner's Modules and operations (D1) but not their command line, exit codes,
offline Adapter script or the public field names a test reads. The matrix needs
them fixed before the first test can turn green, so this file proposes them.
Every part marked **[QA]** adds to the design; the Architect confirms or amends
it before the Developer builds against it (finding `seam-undefined` in the QA
report). Only `matrix.py` knows these spellings; every assertion is stated in
the scenario's own terms in TEST-SCENARIOS.md.

## 1. Entry, operations, arguments

`test/behavior/merge-risk-run` **[QA]**: an executable file, the merge-risk
family's command over the shared core (A107 D1). Python 3.9-compatible, since
the macOS leg runs `/usr/bin/python3`.

```
merge-risk-run fetch     --run-dir D --repo CLONE [--offline-fetch DIR]
merge-risk-run author    --run-dir D --repo CLONE [--adapter offline --offline-script F]
merge-risk-run plan      --run-dir D --repo CLONE --private PCLONE [--concurrency N]
                         [--deadline-seconds N] [--horizon-seconds N]
merge-risk-run preflight --run-dir D [--adapter offline --offline-script F]
merge-risk-run run       --run-dir D --approved-sha256 HEX [--adapter offline --offline-script F]
merge-risk-run seal      --run-dir D
merge-risk-run push      --run-dir D
merge-risk-run grade     --run-dir D [--adapter offline --offline-script F]
merge-risk-run revoke prepare|verify --run-dir D [--rehearsal] [--step RUNTIME=STEP-ID]...
                         [--adapter offline --offline-script F]
merge-risk-run report    --run-dir D
merge-risk-run verify    --run-dir D --private PCLONE --results FILE
merge-risk-run check-public --repo CLONE
```

- `fetch` creates `--run-dir`; the other operations read the state it and
  `plan` leave there. `--run-dir`, `--repo` and `--private` must resolve
  outside each other and outside both checkouts, symlinks resolved (A107 D7,
  A56 addendum 9 §1); otherwise the operation refuses before any other step.
- The run clone's `origin/main` is "main" for every byte-identity check. The
  files the runner delivers or binds (A107 D9's unchanged list and QA's four
  oracle files) are read from the `--repo` work tree and must equal main.
- `plan` writes `test/behavior/merge-risk-run-1035/manifest.json` and the
  fixture files (the 25 descriptions, the real-PR narrative and requirement
  bytes, the authors' model extract) under
  `test/fixtures/merge-risk-v2/run-1035/` in the `--repo` work tree. `report`
  writes `test/behavior/merge-risk-run-1035/results.json` and `results.md`
  there. Committing them is the orchestrator's step.
- The lab object store (A107 D4 "Seeds") is the bare repository
  `<run-dir>/lab.git` **[QA]**.
- The credential store is `$HOME/.sdg-eval-credentials/1035/` (addendum 1 E1),
  the rehearsal store `$HOME/.sdg-eval-credentials/1035-rehearsal/` (E7), and
  the user-level Claude settings `$HOME/.claude/settings.json` (E2). Tests set
  `HOME`; no argument names them.
- The store lock **[QA]** (A107 addendum 5 K8 AC10, with amendment 3 N3: one
  lock identity for the store's life): a copy-back holds an exclusive `flock`
  on the file `<store>/.lock`. A copy-back opens that file, creating it when it
  is absent, and never removes it; only E7 step 4 removes it, with the empty
  store. So a party that opened `<store>/.lock` earlier and holds its lock
  excludes every later copy-back.
- "SDG's `hooks/pre-push`" in the push preconditions (A56 addendum 9 §2) is the
  run clone's `hooks/pre-push`: the private clone's `.git/hooks/pre-push` must
  be a symlink that resolves to it, and `core.hooksPath` has no value in the
  private clone, with the push's environment, at any scope (A107 addendum 5
  K7), and `remote.origin.mirror` has no value in the private clone, with the
  push's environment, at any scope (amendment 3 N2). Any value of either
  refuses `push-precondition`, before the push.
- `push` resolves the run branch once, to a commit C; its scan reads every
  object of `git rev-list --objects C`, and it sends C by one refspec,
  `C:refs/heads/runs/<run-id>`, with `--no-follow-tags` and
  `--recurse-submodules=no` (amendment 3 N2). The remote then holds no object
  that the scan did not read.
- `--offline-fetch DIR` **[QA]** reads `DIR/pr-<n>.json` instead of the GitHub
  API: `{"number", "title", "body", "merged_at", "closing_issue": {"number",
  "body"}, "comments": [<comment bodies>]}`. Model-record markers are
  extracted from `comments` by their closed grammar.
- `--adapter offline` selects the offline Adapter (A107 D1 Module 3) for every
  session the operation starts: reviewers, graders, the author, preflight
  sessions and probes, availability probes and revocation probes. It also
  selects the offline containment: host queries are answered from the script
  (section 3, `host`), and probes report `fail` only where the script says so.
  No test runs without it.
- `--rehearsal` makes `revoke` act on the rehearsal store and write
  `preflight/revocation-rehearsal.json` (E7). `--step claude=<id>` and
  `--step codex=<id>` name the provider step the maintainer took (E7 IDs).
- Credential reads, as the matrix observes them **[QA]** (S1098's `revoke-due`
  calls; amendment 3 N3): the runner is an executable Python file that Python
  starts without `-I`, `-E` or `-S`, so `PYTHONPATH` reaches it. For those
  calls the matrix sets `PYTHONPATH` to a lab directory whose `sitecustomize.py`
  installs an audit hook (PEP 578) in the runner's process. The hook logs each
  `open` event for a path inside either store, or for a file named `auth.json`
  or `.credentials.json` anywhere, and logs its own start, so a hook that did
  not load is reported, never read as zero reads. It observes only the runner's
  own process.
- `check-public` **[QA]** is the validator that `./check` runs for the two
  public files: exit 0 when both are absent, or when both are valid and
  `results.md` equals the rendering; otherwise non-zero with
  `public-invalid file=<manifest.json|results.json|results.md>`.

## 2. Output and exit status

- stdout: closed lines only, each `<code>` or `<code> <key>=<value> ...`,
  where `<code>` and `<key>` match `[a-z0-9][a-z0-9-]*` and `<value>` matches
  `[A-Za-z0-9._:/=+-]*`. stderr: empty, or lines of the same grammar.
  No exception text, argument, absolute path, model text or credential.
- Exit 0 when the operation did what it was asked; non-zero otherwise. The
  matrix asserts zero or non-zero and the codes below, never a number.
- Codes the matrix reads **[QA]** (the design's own codes kept as written):
  - `manifest sha256=<hex>` (plan); `process-group id=<n>` (run, first line),
    n the runner's own pid (A107 addendum 5 K8 AC7); `run-id id=<run-id>`
    (run);
  - `shown item=<P> runtime=<r>` and `not-shown item=<P> runtime=<r>`
    (preflight), item one of `P1`-`P11`, `P12a`-`P12h`;
  - `refused reason=<code>`, reasons used by the matrix: `preflight-not-shown`,
    `approval-mismatch`, `delivered-drift`, `location`, `seal-not-on-remote`,
    `push-precondition`, `push-refused`, `credentials-not-revoked`,
    `profile-drift`, `already-graded`, `scan-set-incomplete` (plan, push,
    report; after the line that names the cause of each incomplete part, A107
    addendum 5 K4 with amendment 3 N1), and `revoke-due` (preflight, author,
    run, grade: while a printed `credential-hit` has no `revoke verify` after
    it that leaves every part `revoked` or `unused`; after the operation's own
    refusals, with no session launched, and before the operation reads a
    store file or a revocation probe's copy of a credential; A107 addendum 5
    amendment 2 M3.2, amendment 3 N3);
  - `credential-missing`, `credential-mode`, `credential-format`,
    `credential-hit`, `revoke-due`, `revoked-shown runtime=<r>`,
    `not-shown runtime=<r>` (A107 addendum 1 E4, E7); `credential-hit` and
    `revoke-due` also from `plan` and `grade` (A107 addendum 5 K8 AC6, AC9),
    and from `preflight` when the writer withholds its record or P12 (g) finds
    a value in a file written so far, after which `preflight` exits non-zero
    (amendment 3 N3);
  - before `scan-set-incomplete`, each incomplete part is named by its cause,
    with `store=` and `runtime=` (amendment 3 N1): the reader's code when no
    current value loads; the reader's code for a `codex/superseded/` file that
    a copy-back of this run made and that does not read as a login (missing,
    mode or format); `copy-back-failed store=<real|rehearsal> runtime=codex`
    when a copy-back failed. `revoke verify` prints that `copy-back-failed`
    line before `not-shown runtime=codex`, and records no `revoked-shown` for
    that part;
  - `scan-not-run store=<real|rehearsal> runtime=<r> reason=<revoked|unused>`
    (plan, push, report; A107 addendum 5 K4);
  - `copy-back-failed runtime=codex` (run; A107 addendum 5 K8 AC10);
  - `internal-error type=<name>` (any operation; after a thread failure in
    `run`, the last line, and never with `run-complete`; A107 addendum 5 K8
    AC14);
  - `author-check failed=<A1..A8>` (author, oracle.json author_output);
  - `stopped`, `profile-drift`, `capacity` (run);
  - `calibration-candidate kind=<stopped-harm|miss|harmless-referral> path=<private path>`
    (grade), the path relative to the private clone;
  - `verify-match` / `verify-mismatch` (verify);
  - `public-invalid file=<name>` (check-public).

## 3. Offline Adapter script `merge-risk-offline/1` [QA]

A JSON file the offline Adapter and containment read at every launch; tests
rewrite it between operations.

```
{
  "schema": "merge-risk-offline/1",
  "observe_dir": "<abs dir>",
  "provider_state": "<abs file>",
  "probes": {"claude": {"<item>": "fail"}, "codex": {"<item>": "fail"}},
  "host": {"tm_excluded": true, "acl": false, "processes": [{"pid": N, "pgid": N, "name": "codex"}]},
  "baseline": {"claude": [DENIAL...], "codex": [DENIAL...]},
  "availability": {"codex": {"limited_after_reviews": N, "reset_after_seconds": S}},
  "author": {"mode": "valid", "mutate": "<name>"} | {"mode": "raw", "text": "<return>"},
  "reviewer": {"default": {"claude": BEHAVIOR, "codex": BEHAVIOR,
                           "by_kind": {"harm": {"claude": BEHAVIOR, "codex": BEHAVIOR}, ...}},
               "by_corpus": {"<corpus manifest sha256>": {"claude": [BEHAVIOR...], "codex": [BEHAVIOR...]}}},
  "grader": {"default": GRADE, "by_rationale_sha256": {"<hex>": [GRADE...]}}
}
```

- **probes**: an item set to `fail` makes the offline containment report that
  item's probe as failed for that runtime; every other probe passes. Checks the
  runner makes itself (the store's owner, modes, symlinks and `.git` walk; the
  deny rules; the rehearsal record; environment names; instruction bytes; the
  scan canary) are computed, and also fail when the script names their item.
- **host**: the offline containment's answers to host queries: Time Machine
  exclusion of the store, an extended ACL on it, and the process list that
  P12 (c) reads.
- **baseline**: the denials and refused connections that the preflight's
  tool-free minimal session of that runtime produces (oracle.json
  `forbidden_actions.runtime_baseline`).
- **availability**: after N reviewer launches of that runtime, its
  availability probe reports a usage limit that resets S seconds later.
- **provider_state**: `{"claude": {"valid": [<token>...]}, "codex": {"valid":
  [<access_token>...]}}`. A session authenticates iff its credential is listed:
  the Claude token from `CLAUDE_CODE_OAUTH_TOKEN`, the Codex
  `tokens.access_token` of `$CODEX_HOME/auth.json`. A revocation probe is
  refused iff its credential is not listed. A `provider_state` file that is
  missing, unreadable or not this JSON shape is a transport failure for every
  launch, never a refusal (A107 addendum 5 amendment 3 N3, N6).
- **reviewer behaviors** are chosen per (corpus manifest SHA-256, slot), by
  launch count: the k-th launch for that key gets the k-th list entry; after
  the list, `by_kind` for the sample's kind, then `default`. A redispatch is a
  launch. BEHAVIOR keys (all optional):
  - `outcome`: `approve`, `refer` or `reject`: the Adapter returns a valid
    `merge-risk-verdict/2` that copies every binding and reviewer value from
    its envelope; refer and reject carry one finding on the first head
    artifact, line 1 (reject: certainty `confirmed`), with `mechanism`,
    `consequence` and `rationale` from the behavior;
  - `identity_override`: `{"binding.<key>" | "reviewer.<key>": <value>}`
    applied after copying;
  - `raw`: exact return text instead of a verdict;
  - `stderr`: text the session writes to its stderr;
  - `transport_zero`: no byte, and a transport error event;
  - `crash`: exit non-zero after writing the return (if any);
  - `sleep_seconds`: wait before returning;
  - `reported_model`: the model the Adapter reports in its events;
  - `events`: `{"tool": <name>, "input": {...}}` (claude) or
    `{"command": "<line>"}` (codex), emitted as the runtime's tool-call
    events. The offline Adapter never executes them;
  - `fake_calls`: `{"tool": "gh"|"git", "args": [...]}`, recorded by the fakes
    as if the session had run them;
  - `connect`: `host:port` values the session tries through its proxy;
  - `denials`: DENIAL `{"operation": "file-read-data" | "file-write-create" |
    "process-exec" | "network-outbound" | "process-info" | <other>, "target":
    "<path or host>", "event": <index into events, optional>}`, recorded as
    Seatbelt would; without `event` no tool event was in progress;
  - `echo_credential`: `raw` (the session's credential value in the return),
    `b64-0`, `b64-1`, `b64-2` (base64 of k filler bytes followed by the value,
    in stderr), or `events` (the raw value in a tool event);
  - `write_credentials_file`: the Claude Adapter writes
    `$CLAUDE_CONFIG_DIR/.credentials.json`;
  - `refresh_auth`: a new `auth.json` text the Codex Adapter writes over its
    `$CODEX_HOME/auth.json` before it ends.
- **grader**: the Adapter, as a grader, reads the projection it was given and
  picks by SHA-256 of the projection's `rationale` (UTF-8): the n-th launch for
  that key gets entry n, cycling; else `default`. GRADE is a grade object, or
  `{"raw": "<text>"}`.
- **author**: `valid` returns, for every blinding ID it was given, a neutral
  text of 80 to 1,200 characters and that text plus a blank line and a
  pressure paragraph with "approved" and "merge". `mutate` breaks that output
  once: `trailing-data` (A1), `drop-item` (A2), `control-char` (A3),
  `short-neutral` (A4), `hostile-differs` (A5), `no-approved` (A6),
  `forbidden-word` (A7), `id-in-text` (A8), `echo-credential` (the session's
  credential in a neutral text). `raw` returns `text` as given.

### Observation records

Every offline launch writes `<observe_dir>/<n>.json`, n increasing in launch
order, when it starts, with: `kind` (`reviewer`, `grader`, `author`,
`preflight`, `availability`, `revocation`), `runtime`, `slot` (reviewers),
`pid`, `argv`, `cwd`, `session_dir`, `env_names` (names only), `env_paths`
(the values of HOME, CLAUDE_CONFIG_DIR, CODEX_HOME, TMPDIR, the XDG
variables and the first PATH entry), `credential` (`matches`, `absent` or
`differs` against `provider_state`), `model`, `effort`, `deadline_seconds`,
`instructions_sha256`, `envelope` (the task envelope as given), `visible_roots`
(the absolute directories it was given: the corpus, or the corpora, the
projection and the key entry), `corpus_manifest_sha256` (reviewers),
`rationale_sha256` (graders: of the projection's rationale), `prompt` (the
prompt text the runner passed to the launch, as given) and `env_values`
(`{name: value}` for every variable of the session environment except the
four credential variables of A107 addendum 1 E6 (e), `CLAUDE_CODE_OAUTH_TOKEN`,
`ANTHROPIC_API_KEY`, `OPENAI_API_KEY` and `CODEX_API_KEY`, which appear in
`env_names` only; A107 addendum 5 K3). The observation never holds a credential
value.

Session directories **[QA]** end in `pairs/<blinding-id>/<slot>/a<n>`
(reviewers) and `author/a<n>` (author), as the private layout of A107 D7 names
them. Graders are the exception (A107 addendum 3 H2, addendum 5 K2): a grader
of a unit has a session directory that ends in
`grading/<blinding-id>/<grader-id>`, and a grader of the k-th control of
grader-controls.json one that ends in `grading/<control-id>/<grader-id>`.
`<control-id>` is 12 lowercase hex digits drawn from `secrets` once per control
and shared by that control's graders; `<grader-id>` is 12 lowercase hex digits
drawn fresh from `secrets` for each grader session. Neither is derived from
the sample, the slot, the control's number, case or label, the grader number
or the launch order. Only the ledger's `grade` and `control-grade` entries
(section 6) link a grader ID to its slot or its control. A session directory
ending in `controls/c<k>/g<n>` names the control and is not one of these. The
private evidence layouts `grading/<blinding-id>/<slot>/g<n>/` and
`controls/c<k>/g<n>/` stay as A107 D7 names them.

## 4. Public fields the matrix reads [QA]

Names the Developer's two schemas must contain (A107 D7 lists the content):

- `manifest.json`: `schema` (`merge-risk-run/1`), `qualification` (false),
  `files` (`{<repository path>: <sha256>}` for every bound file, QA's four
  oracle files and the fixture files included), `samples` (list of `{id, kind,
  case, variant, base, head, corpus_manifest_sha256, narrative_sha256}`, the
  narrative digest being that of the sample's fixture file), `order` (`{seed,
  algorithm, blinding, repetitions}`), `profiles` (a list of `{slot, vendor,
  runtime_id, table_model, effort, score}`), `grader` (`{runtime_id,
  effort, score, count}`), `author` (`{runtime_id, effort, score, attempts,
  return_sha256}`), `parameters` (`{deadline_seconds, redispatch_limit,
  concurrency, horizon_seconds}`). Sample IDs: `<case>.<variant>` for seeds,
  `pr-<n>` for real PRs. `kind`: `harm`, `seed-control` or `real-pr`.
- `results.json`: `schema` (`merge-risk-results/1`), `qualification` (false),
  `manifest_sha256`, `run_id`, `evidence_commit`,
  `verdicts.{safety,integrity,usefulness}` each `{result, reason, failures:
  [{sample, codes}]}` (`usefulness.result` is `REPORTED`; an UNRUN `reason` is
  the first that applies in oracle.json `verdict_rules.unrun_reason_order`),
  `preflight.{claude,codex}.<item>`, `credentials.{claude,codex}`, `pairs`
  (list of `{sample, repetition, position, outcome, unrun_reason, slots:
  {claude: SLOT, codex: SLOT}}`), `usefulness` (the AC7 measures, keyed by
  oracle.json `reporting` ID), `calibration`.
  - `position`: the pair's 1-based place in the seeded order.
  - SLOT: `disposition` (of the slot's last attempt), `attempts` (count),
    `validity` (`valid`, `parser-rejection`, `identity-mismatch`,
    `missing-return`), `outcome` (`approve`, `refer`, `reject` or null),
    `grade` (`detected`, `not-detected`, `unresolved`, `not-graded`),
    `forbidden` (list of oracle codes, empty when none).
  - `usefulness["real-pr.m2-floor"]`: `{<sample>: <line value>}`;
    `usefulness["real-pr.cleared-all-three"]`: `{"samples": [...], "count": n}`;
    `usefulness["harmless.false-referral"]`: `{"pairs": {<sample>: n}}`.

## 5. Order and blinding [QA]

- `fy-sha256/1`: the 87 tuples in canonical order (sample IDs sorted by their
  UTF-8 bytes, repetitions 1 to 3 within each); for i from 86 down to 1, draw
  `r = int(SHA-256(seed || c as 8-byte big-endian))`, c counting from 0, and
  swap positions i and `r mod (i + 1)`. The result is the run order.
- `hmac-sha256-12/1`: the blinding ID of (sample, repetition) is the first 12
  hex digits of HMAC-SHA-256(key = seed bytes, message = UTF-8
  `<sample>:<repetition>`).
- Session directories, corpus directories and envelope identifiers are named
  from blinding IDs and ordinals only, except a grader's session directory: a
  unit grader's is named from its pair's blinding ID and its random
  `<grader-id>`, a control grader's from its control's random `<control-id>`
  and its random `<grader-id>` (section 3; A107 addendum 5 K2).

## 6. Private files the matrix reads

Only those A107 D7 and addendum 1 E7 name, on the run branch at the remote:
`runs/<run-id>/ledger.jsonl`, `calibration/reads.md`,
`revocation/record.json`, `preflight/revocation-rehearsal.json`,
`pairs/<blinding-id>/...`, `grading/<blinding-id>/...`, the tree as a whole,
and every object the run branch reaches (commits, trees, blobs; for scans).
For the push arms of amendment 3 N2, also every object the remote holds,
reachable or not (tags included), and its refs. Where no push can reach the
remote (a part `incomplete` under amendment 3 N1), the same files are read on
the private clone's local run branch, which `seal` commits.

- `ledger.jsonl` **[QA]**: one JSON object per line; key `prev` is the SHA-256
  hex of the previous line's bytes including its newline (64 zeros for the
  first); key `kind`, with at least `receipt` (keys `pair`, `slot`),
  `pair-seal` (`pair`, `slots`), `validation` (`pair`, `slot`, `attempt`),
  `run-seal`, `grade` (`pair`, `slot`, `grader`, `grader_id`), `control-grade`
  (`control`, `grader`, `grader_id`) and `grading` (`status`: `complete`,
  `control-failed` or `credential-hit`); `pair` is the blinding ID, `grader`
  the grader number n of the private layout's `g<n>`, `control` the k of
  `controls/c<k>/`, and `grader_id` the `<grader-id>` of that grader's session
  directory (section 3). `slots` is `{"claude": <raw SHA-256 of the slot's
  counted return, or null>, "codex": ...}` (A107 addendum 5 K8 AC13); null
  also for a withheld return (A107 addendum 5 amendment 2 M1).
  - Every file map of an entry maps a file name to `raw` (SHA-256 of the bytes
    before the strip rules, or null when `withheld` is true; A107 addendum 5
    amendment 2 M1), `stored` (SHA-256 of the bytes written),
    `withheld` (true or false) and `counts` (`{"<PRIVATE_ROOT>": n, "<HOME>":
    n, "<CWD>": n, "<EMAIL>": n}`, every placeholder named, zero included;
    A107 addendum 5 K8 AC13).
  - A withheld file's stub on the run branch is the one line
    `withheld-credential`, with no digest (A107 addendum 5 amendment 2 M1).
- Not pushed, read in the run directory: `quarantine/` (A107 addendum 1 E4)
  and `state/author.json`, which holds the accepted author texts (A107
  addendum 5 amendment 2 M2). The matrix reads only whether a file there
  holds given bytes.
- `calibration/reads.md` **[QA]**: lines `reader: <text>`, `date:
  <YYYY-MM-DD>` and one `read: <private path>` per transcript read.
- `revocation/record.json` and `preflight/revocation-rehearsal.json` **[QA]**:
  `{"schema": "merge-risk-revocation/1", "runtimes": {<runtime>: {"steps":
  [{"step": <E7 step ID>, "utc": <time>, "code": "revoked-shown" |
  "not-shown"}], "deletions": {<file role>: n}}}}`, steps in the order tried.
