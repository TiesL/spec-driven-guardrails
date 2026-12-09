# Wall-clock bound audit #874

This report records QA's static audit and the [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) scope split. The inventory and classifications below are QA's evidence at the recorded revisions; loaded outcomes remain open. The inventory and protocol reproduce QA's audit evidence; the occurrence ledger and case map are embedded below. An unavailable workspace artifact is historical workspace material whose original file is unavailable from the checked-in report and cited durable records. Scenario citations refer to the numbered sections of [TEST-SCENARIOS.md](../TEST-SCENARIOS.md) at the recorded integration SHA.

[D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) completes the static inventory, classification and report-only scope for #874; loaded measurement, confirmed-fragile issue routing and measurement-dependent applicability decisions continue in [#970](https://github.com/TiesL/spec-driven-guardrails/issues/970). [D874-1](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7522413413) records no QA test commits and [D874-3](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7543339822) waives Covers. No W01 attempt is a valid trial, and unmeasured rows remain open; the fragile set has not been shown empty.

The separate findings are [F1 / #961](https://github.com/TiesL/spec-driven-guardrails/issues/961), [F2 / #962](https://github.com/TiesL/spec-driven-guardrails/issues/962), [F3 / #963](https://github.com/TiesL/spec-driven-guardrails/issues/963), [F4 / #964](https://github.com/TiesL/spec-driven-guardrails/issues/964), [F5 / #965](https://github.com/TiesL/spec-driven-guardrails/issues/965), and [F6 / #966](https://github.com/TiesL/spec-driven-guardrails/issues/966).

## QA audit evidence

The static audit pins integration (I) at `9a669a3955f4d3be1155b726e2c8897ff189e285` on release/899, cached main (M) at `fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c`, and the Discovery table at `871c8758ebf51392ec4d7fc0e2114b96bdf18a55`. I is the preservation base, and M is also the local merge base of I and cached main. The table below preserves the pass 1 source judgments and historical crosswalk. Under [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) those judgments stand as static classifications at the recorded revisions. All loaded outcomes remain open.

## AC1 search evidence

```sh
LC_ALL=C git grep -n -i -E 'timeout[[:space:]]*=|deadline|elapsed|time\.(sleep|monotonic)|SECONDS|sleep[[:space:]]+[0-9]|date[[:space:]]+.*%s' "$audit_sha" -- test/fixtures/ test/cases/
LC_ALL=C git grep -n -i -E 'communicate\(|\.wait\(|wait_for|await_file|time\.time\(|perf_counter|(^|[^[:alnum:]_])(sleep|timeout|alarm|watchdog|poll|retry|retries)([^[:alnum:]_]|$)|\$\{?EPOCH(SECONDS|REALTIME)' "$audit_sha" -- test/fixtures/ test/cases/
```

| SHA | First expression exit, matching lines | Second expression exit, matching lines |
|---|---:|---:|
| I | 0, 330 | 0, 379 |
| M | 0, 330 | 0, 381 |

The [hit ledger](#occurrence-ledger) lists 1,732 expression occurrences across both revisions, with one-based column offset and row or explicit exclusion. I has 429 G1 and 436 G2 occurrences. M has 429 G1 and 438 G2 occurrences. Counts in the search table are matching lines. QA saved the four raw grep outputs in its historical workspace under `out/harness/<SHA>.g1` (unavailable workspace artifact) and `out/harness/<SHA>.g2` (unavailable workspace artifact). Each location below is relative to `test/cases/` or `test/fixtures/` at I. The ledger supplies both revisions' line numbers. Across the four changed files between I and M, grep differences are confined to `role-stage-599.py`. The retained timing moved with the removal of reconciliation matrix code, and M has two additional keyword hits in literal copied-gate text. The ownership and classification of the retained bounds agree at both heads.

## AC1 crosswalk and AC2 inventory

Scenario citations below refer to the correspondingly numbered section of [TEST-SCENARIOS.md](../TEST-SCENARIOS.md) at I. Scenario names also identify the exact cases through the [case map](#case-map), including rows excluded from this pass's load work. `Sensitive` is a static slowness mechanism. `Unknown` means the passing path can reach the limit and the margin under A89 cannot be settled by reading. `Not sensitive` marks a lower/witness wait that scheduling delay alone does not shorten or a hang detector with a structurally short normal path, as specified per row. These classifications are provisional pending the measured revision.

### Historical rows and ownership

| Old | Row | Current site and bound | Scenario and protected property | Basis and classification |
|---|---|---|---|---|
| 1 | H01a | `s850_reader_heredoc_pass_linear.sh:33–54`, elapsed <1 s after rounding to two decimals | S850 linear scan and preserved push segment | Published 1 s scenario contract. **Sensitive**. Child start and descheduling count. See F2. |
| 1 | H01b | same, :36, 10 s subprocess cap | S850 reader must actually complete and emit the segment | Margin. **Not sensitive** as an independent passing-path cap: the same monotonic call interval already has a stricter 1 s oracle. A cap failure can still identify a hang or severe slowdown. |
| 2 | H02a | `dispatch-regressions-618.py:30–44,78–90`, hook subprocess 2 s | S509 current and baseline verdict matrix, including hostile whitespace; deadline mutant | Published scenario cap. **Sensitive**. Child I/O and scheduling count during the subprocess wait. Timeout never validates a normal verdict. |
| 2 | H02b | same, :81–88, elapsed <2 s | S509 baseline when available and current hook must return expected verdict promptly | Published scenario threshold. **Sensitive**. Includes setup of the individual subprocess and post-return scheduling, independently of its timeout. |
| 2 | H02c | same, :20, 5 s git history read | S509 compare exact baseline or use recorded expectations where history unavailable | Fixture margin. **Unknown**. Git reads a local blob, but `TimeoutExpired` aborts setup instead of following the missing-object branch. |
| 3 | H03 | `dispatch-residuals-618.py:27`, 5 s per hook | S505 prefix denial; S506 SHA evidence; S507 PR forms; S508 wrapper handling. Groups prefix/SHA/PR/wrapper each include their own baseline/control, exact verdict or negative arms | Margin. **Unknown**. Interpreter startup plus parsing on each call can time out before its particular oracle returns. |
| 4 | H04a | `codex-594.py:666–671`, 6 s receipt | S431 first writer holds adoption lock before two refusal and unchanged-file checks | Margin. **Sensitive**. Slow refresh before the receipt triggers a false red. |
| 4 | H04b | same, :677–679, 15 s cleanup | S431 terminate the protocol by releasing and collecting the first writer, then verify completion | Margin. **Unknown**. Release is written before wait, but remaining refresh steps and process reaping still run. |
| 5 | O873b | same, :792–798, 60 s receipt-or-exit | S441 invalid descriptor, S442 stale descriptor, S443 unrelated descriptor, all wait on the same paused writer | #873 owns the 6→60 s wait and retained exit witness (#875). Margin. **Unknown** under extreme pre-receipt scheduling. Ownership-only. |
| 5 | H05a | same, :822–826, 10 s competing writer | S441/S442/S443 reject inherited descriptors that cannot authorize a second writer; files unchanged | Margin. **Unknown**. The second call still launches and inspects a real fixture adoption. |
| 5 | H05b | same, :827–832, 15 s first-writer collection | S441/S442/S443 release and collect the held writer, then confirm normal first completion | Margin. **Unknown**. Correct clearing and cleanup still have to complete after release. |
| 6 | H06a | same, :312–317, 12 s hold from receipt | S431 first writer remains paused while two adoption modes refuse; expiry exits 87 | Margin. **Sensitive**. A long correct test body can lose the lock holder before the second refusal. |
| 6 | H06b | same hold | S441/S442/S443 first writer must remain active through the competing writer and snapshot checks | Margin. **Sensitive**. The fixture can exit 87 during contender setup/run or snapshot checking. |
| 7 | H07a | same, :857–883, 20 s each child-side wait for launch or release | S444 valid first writer paused before testing unauthorized descendant | Margin. **Sensitive**. Parent slowdown can prevent either marker before exit 87. |
| 7 | H07b | same, :873–878, 10 s descendant adoption | S444 inherited FD does not let a descendant of the active serializer write | Margin. **Unknown**. Slow process setup and refusal can prevent the result marker. |
| 7 | H07c | same, :892–909, 12 s paused receipt | S444 prove real preparing transition and held lock before launching descendant | Margin. **Sensitive**. A slow correct writer may reach the pause late. |
| 7 | H07d | same, :892–897,915, 12 s result receipt | S444 obtain descendant refusal before release; check lock and unchanged project | Margin. **Sensitive**. The 10 s nested cap leaves less scheduling slack than 12 s suggests. |
| 7 | H07e | same, :923–926, 15 s cleanup | S444 collect first writer after release and keep normal serializer re-execution green | Margin. **Unknown**. First writer performs remaining work after release. |
| 8 | O828a | `epic-651.py:887–898`, prior 14 s removed; real 10 s timer against an 11 s injected delay | S570 delayed timeline returns unchecked with subprocess timeout cause and no stale role lines | Published 10 s per-read contract; old 4 s allowance removed. **Not sensitive** to delay of this stub alone: the stub starts sleeping after the timer's start, and delay reinforces the intended timeout. Outer/default and competing traversal causes accounted for separately. #828. |
| 9 | O828b | same, :991–1014, prior 130 s removed; 30 s copied traversal deadline and 60 s copied per-read limit against 121 s injected scan | S570 scan reached, whole-evaluation cause or watchdog, no read-timeout cause | Published 120 s source pinned; 30/60 s fixture substitution. **Unknown** if scheduling stalls before the scan is reached. #828. |
| 9 | O828c | same, :1016–1037, prior 120 s wall verdict replaced by child CPU <60 s; 300 s copied deadline and 330 s outer cap | S570 checked scale path, reading zero unrelated issues, overlapping reads with peak 2–8 | Published 120 s source pin and S570 CPU criterion; copied limits are test controls/guards. CPU check **not sensitive** to waiting for a core. 300 s internal and 330 s external wall guards **unknown** on a slow checked traversal. #828, observed only incidentally in any independent S570 batch. |
| 10 | O828d | same, :313–343,899–929,960–982, replaces 6.5 s fixed observation with receipt-triggered watchdog and gate-returned survivor event; 60 s child-ready and watchdog-receipt waits, 600/60 s copied deadline/read limit, up to 30 s for PID/PGID disappearance, child self-exit safety fuse at 120 s | S570 live-parent timeline and early-parent-exit epic-detail arms must exercise supervisor SIGTERM and remove exact recorded groups, leaving sentinel and test supervisor intact | Published S570 survivor/cause protocol and its 30 s observation window; other values are copied controls or safety fuses. **Unknown**. A delayed receipt can let a competing timer choose the cause or a delayed reap can leave PID/PGID live at the last observation. #828 owns the replacement guards. |
| 11 | H11a | same, :454–476, default 135 s, ordinary gate arms | S550–S564, S566–S567, S572–S574 and S578 gate positive/negative controls, also S579–S581 release self-event and closing PR/waiver controls | Margin. **Not sensitive** at the individual short arm: fake local responses and small issue graphs, no intentional per-call delay or blocked helper. The cumulative case can still be long. |
| 11 | H11b | same default; S549 :596–603, S568 :823–847, S569 :848–886 | S549 19-child normalized checked/one-missing control; S568 pagination and unlisted-member detection; S569 cap boundaries, high candidates, high call count and 64 MiB response budget | Margin outside published traversal contract. **Unknown**. Dense fake CLI reads, pagination and copying/processing large data make the external margin unclear. |
| 11 | H11c | same default; S565 :757–770 and S582 via `release-663.py:245–246` | Legacy byte-for-byte negative controls for ordinary/manual-override gate | Margin. **Not sensitive** for these short defaulted arms. The historical/current comparison loop uses the independent H11d cap. |
| 11 | H11d | same, :775–803, direct 135 s **per** old/current CLI invocation | S565 and S582, compare each ordinary/manual legacy path including 404, REST failures, and explicit slow-detail injection; skipped combinations are :779–790 | Margin. Fast arms **not sensitive** (finite local legacy reads, no delays). Slow-detail arms **unknown** (both CLIs really wait on the injected read and timing evidence is missing). |
| 11 | H11e | same default, :896–897,929,1008–1009 | S570 delayed timeline, the two hung descendant arms, and blocked shell scan; independent outer cap keeps a gate hang red | Margin (outer cap is named in S570). **Unknown** because both hung descendants depend on receipt, signal and pipe closure. The delayed and shell-scan arms intentionally wait for an inner timer and still need to reach it. Scale overrides this cap. |
| 11 | H11f | same default, :1046–1069,1148–1152 | S571 endpoint 404/500, gone candidate, missing closer, EPERM gate controls/forced variants | Margin. **Unknown**. These share the outer cap after #828 and still require finished calls. EPERM is conditional on runtime/preload and fallback on Ruby. |
| 11 | H11g | same, :1255, direct 135 s | S578 real-hook positive and block paths agree with gate, retaining exact diagnostics | Margin. **Not sensitive**. Each run supplies local canned merge evidence and takes a small fake gate traversal. No deliberate blocking endpoint. |
| 12 | H12a | `release-663.py:130–143`, 14 s `communicate` | S583 helper absent and S584 Python absent, each live-parent and early-exit, return unchecked without leaking a block | 10 s production plus 2 s cleanup grace, with 2 s test scheduling allowance. **Sensitive**. An on-time implementation can exceed the remaining outer margin through launch/return delay. |
| 12 | H12b | same, :130,137,140–141, elapsed >14 s red | Same four S583/S584 arms, total measured from before Popen | Same contract plus margin. **Sensitive**. Includes Popen and resumption beyond the pipe timeout window. |
| 12 | H12c | same, :117,147–167, wait until recorded ready +12.5+0.5 s (timestamp-relative) | Same four arms, absence of survival marker plus no live PIDs/PGIDs, sentinel survives | Scenario publishes witness ≥12.5 s, extra 0.5 s fixture margin. **Unknown**. Parent delay extends the observation, but the prospective marker process can itself be deprived of CPU beyond the 0.5 s slack. Liveness stays a separate assertion. |
| 12 | H12d | same, :64–84 and :296–309, 30 s per `pending-changes.sh` call | S588 approved snapshot, named meaning/format mutations, current CHANGELOG, each with implicit/v1/v2 answer | Margin. **Unknown**. Real script processes full scratch release text per call; no loaded per-arm evidence. Other S579–S587 arms do not call this helper. |
| 13 | H13a | `s144_check_in_pre_commit.sh:113–117`, whole-second <15 s | S144 case 6 allows timed-out commit with budget/CI warning | 2 s configured watchdog, “within a few seconds” scenario; 15 s fixture margin. **Sensitive**. Git, hook, TERM and reaping work count. |
| 13 | H13b | same, :122–128, sleep 1 then three PID probes | S144 case 6 check/child/grandchild gone | Fixture witness delay. **Unknown**. The kill can have been sent yet a process remain visible at the sample under scheduler/reaper lag. |
| 14 | H14a | `s173_commit_check_kill_fallback.sh:40–44`, <15 s | S173 case 1 with TERM-ignoring parent and child returns well before the 25 s fault completes | 2 s scenario budget; 15 s margin. **Sensitive**. Work outside the watchdog consumes observed wall time. |
| 14 | H14b | same, :49–50, sleep 1 | S173 case 1 TERM-ignoring parent gone | Margin. **Unknown**, signal delivery and process disappearance can lag. |
| 14 | H14c | same, :55–59, <15 s | S173 case 2 TERM-ignoring grandchild, independent KILL path | 2 s scenario budget; 15 s margin. **Sensitive**, same source of wall delay in a different process tree. |
| 14 | H14d | same, :60–64, sleep 1 | S173 case 2 no child/grandchild survives | Margin. **Unknown**, same reaper-delay risk for separate witnesses. |
| 15 | H15 | `permission-baseline-cases.py:39`, 30 s per S380 shell invocation | S490 assumed headers, S491 verified headers, S492 installed-gh independence, S493 falsifiers and S494 shellcheck contract. Cap applies only when helper calls scratch S380 (S494 shellcheck itself has no such outer cap) | Margin. **Unknown** for S490–S493, local command pipeline and scratch guard overhead. |
| 16 | H16 | `scenario-comparison-command-cases.py:113`, 10 s per extraction/reconstruction invocation | S468 transport, reapplication and fail-closed unusable evidence matrix | Margin. **Unknown**. Multiple Python/git round trips per invocation, even with stub gh. |
| Owned | O873a | `role-stage-599.py:27–30,217–243,452,518–533`, four 10 s caps, child CPU <3 s on timed checks | S412 exact allow/deny and scaling across normal prompt/adapter invocations, strongest round-7 and million-character probes | 10 s production hook deadline reproduced by fixture, CPU threshold scenario oracle. Wall cap **unknown** in severe contention; CPU measure **not sensitive** to descheduling. #873 replaced four 2.5 s cap sites and two <3 s wall checks. |
| Owned | O873c | `backlog-724-cases.py:162–175`, shared 60 s cap (was 15 except S861) | S860 deferred-low orphans, closed parent and unread-parent unchecked. Shared callers S726–S731, S860–S863 have their own CLI verdicts | Fixture margin. **Unknown** for longer generated report arms, ownership-only for the shared cap changed in #875. |
| Owned | O828e | `epic-651.py:1039–1047`, S571 copied per-read 60 s instead of published 10 s and explicit timeout causes banned | S571 error results come from injected faults, retaining production per-read exercise in S570 | Copied test margin, with published 10 s source pinned. **Unknown** in contention. #828 owns substitution and cause guard. |
| New in #828 | O828f | same, :1120–1147, 30 s direct shell preload probe | S571 macOS explicitly skips an unreached EPERM arm; off macOS probe must load/refuse without leaking | Fixture margin. **Unknown** (slow probe can fail or be reported as not reached). #889 adds this cap. H11f still covers independent retained default gate cap. |

Ownership verified against cached PR #875 diff and PR #889 diff. In particular `#875` changes the shared S441–443 receipt line but keeps their 10 s competing call and 15 s collection. `#889` keeps the default 135 s at the helper and does not change the direct 135 s old/current and real-hook invocations. S575–S577 and S585/S587 are document arms, S586 has no executing case, and the dependency-hang arms do not use `t.run`.

### Additional rows

| Row | Current site and bound | Scenario and protected property | Basis and classification |
|---|---|---|---|
| N01 | `s313_agent_dispatch_fails_open.sh:49–62`, coarse elapsed ≤2 s | S313 all outside-scope/fails-open arms allow with expected output and no network, within 2 s | Published scenario threshold. **Sensitive**. Whole-second timestamps include pipe setup and all scheduling, but truncate both endpoints. See F5. |
| N02 | `s219_s222_macos_ci_leg.sh:120–153`, 30 s watchdog | S219 type and byte-check arms require exact kind/changed-bytes refusals and a green regular control | Margin. **Not sensitive**. Each subcase checks a small local file or checks kind before reading; no timeout serves as a valid refusal. |
| N03 | `s144_check_in_pre_commit.sh:71–76`, 10 s watchdog override with a 1 s delayed genuine failure | S144 case 2b must block and preserve the genuine delayed failure diagnostic | Fixture budget. **Sensitive** if adequate expected blocking work is descheduled until the watchdog wins. |
| N04 | `s170_repo_check_commit_end_to_end.sh:20–24,46–70`, 600 s watchdog override | S170 case with red behavior test commits without running suite; syntax and orphan-heading cases block for correct reason | Fixture margin. **Not sensitive** under the specified load estimate. The real static checks are finite, the case documents about 30 s when run ordinarily, and the only nested suite is a marker stub. Expiry is red on every arm. |
| N05 | `lme-857.py:299–308`, default 180 s subprocess cap for S875–S881, S884–S886, S888–S889, S936–S938 and S940 except overrides and separate heavy paths below | Each scenario's public run/usage, merge identity, environment, record binding or refusal verdict | Margin. **Not sensitive** for the small, fixed-identity and fake lookup arms; bounded canned responses and short scratch suite yield the verdict. The 180 s cap cannot validate a timeout. |
| N06 | same cap, S887 log-chain publication and S939 commit-list arms outside the explicit 3 s fault | S887 complete chained log precedes v1 record; S939 origin checks and paging including 250/251 boundaries | Margin. **Unknown**. Large synthetic log/commit inputs, subprocesses and read-back can consume substantially more than the small fake CLI arms. S939 uses same cap for the explicit 3 s fault. |
| N07 | same, :575–580, 5 s actual run deadline and <90 s elapsed assertion | S882 timeout exits 124 with no record, suite child reaped and lock removed | 5 s scenario test knob, “well within a minute” scenario, 90 s fixture assertion. **Sensitive** for elapsed. The 5 s trigger is intentional but closure could occur before the suite reaches its injected sleep. See F1/F4. |
| N08 | same, :402–409,581–589, 60 s sleeper PID receipt | S882 signal sent after suite child starts | Margin. **Unknown**. Checkout, identity and suite startup precede receipt. |
| N09 | same, :590–597, 60 s communicate after SIGINT | S882 interrupted process group exits 130 without record | Near the scenario's “well within a minute” limit; test cap. **Unknown**. Includes child/group cleanup and pipe closure. |
| N10 | same, :600–610, 10 s child exit observation, both arms | S882 sleeper no longer alive after timeout/SIGINT | Published 10 s scenario threshold. **Unknown**. Child disappearance depends on scheduling and reaping; the timeout arm can fail to prove the child ever ran. See F4. |
| N11 | same, :619–621, 60 s suite-start receipt | S883 first holder actually starts while holding serialization lock | Margin. **Unknown**. Local clone and full eligibility precede the marker. |
| N12 | same, :622–627, busy elapsed <20 s | S883 simultaneous second invocation refuses exit 75 with no side effects | Published 20 s scenario threshold. **Sensitive** to wall delay on the busy call. |
| N13 | same, :268–269, nominal 120 s injected hold | S883 first suite holds lock until explicitly released | Margin. **Unknown**. Expiration can let the holder finish before the busy invocation. |
| N14 | same, :642 and :1162, 60 s stale lock (S883) and held lock (S940) | S883 leave stale owner and state unchanged; S940 lock refused before PR lookup | Margin. **Not sensitive**. Short lock check with no clone, suite or read-back. |
| N15 | same, :1114–1127, S939 injected 3 s read timeout vs 40 s delayed response, measured <30 s | S939 genuine failed lookup exit 2 with no not-runnable lead and commit-list request made | Published 3 s scenario input and 30 s scenario ceiling. **Sensitive**. Setup, read timeout handling and completion count. |
| N16 | `lme-858.py:492–500`, default 120 s | S920–S928, S931, S941/S942 ordinary verify arms. S920 help/interface, S921/S922 job states, S923 lookup/control matrix, S924 fields, S925 chains, S926 selection, S927 switch, S928 direct comparison, S931 stage-specific evidence, S941 hint, S942 read path | Margin. **Not sensitive** as a per-call hang detector for small canned reads, apart from the chain/large fixture paths below. The default 45 s product read budget is upstream; 120 s only bounds the invoking fixture. Repeated calls add total case duration without summing toward one timeout. |
| N17 | same default in S925 chain faults, S926 long selection and S931 evidence-bearing stage combinations | S925 validate log bytes/chain and author, S926 order/staleness across pages, S931 evidence binds to each exact stage | Margin. **Unknown** for longer record/chain reads and Git checks without an observed loaded per-call margin. |
| N18 | same, :766–770 and :2059–2069, 3 s product test deadline and <30 s elapsed | S923 comments lookup and S942 commit-list slow lookup, distinct injected paths, report `lookup.timeout`. S942 also requires and checks <30 s HTTP 502 and HTML outcomes | Published 3 s knob and scenario wall checks. **Sensitive** for elapsed checks. |
| N19 | same, :1235–1262, 240 s per direct caller | S928 hook/preflight/direct-root/binding arms, S929 hook recheck, S933 baseline/current hook and preflight, S943 guard readback and S944 stub/real guard | Margin. **Not sensitive** for bounded canned input and per-invocation fixture traversal; no expected expiry. S933 can be a long case because it repeats the calls across mirror/config combinations. |
| N20 | same, :1264–1267,1858–1860,2182–2184, 60 s waiter outer cap | S930 waiter cadence/rechecks/disabled or absent verifier, S933 old/current waiter, S943 not-runnable and S944 remote rewrite/canonical and stub paths | Margin. **Unknown**. S930 exercises real multi-poll waits, S933 uses interval 0 for byte comparisons, and S943/S944 still traverse fake verifier and shell commands per caller. |
| N21 | same, :1661–1690 cadence lower bound, nominal initial 1 s/poll 2 s | S930 real waiter honors interval until verdict changes | Published test cadence, software test tolerance −0.5 s. **Not sensitive** as a lower-bound check; scheduler delays extend the observed interval. N20 separately limits hangs. |
| N22 | same, :1751–1753, elapsed <20 s with 30 s configured initial wait | S930 missing verifier must exit 1 within 20 s before beginning the wait | Published 20 s scenario threshold. **Sensitive**. A correct immediate refusal can cross the measured ceiling when starts or collection are delayed. |
| N23 | `role-process-helpers.sh:321–339,368–390`, ~90 s poll-count cap | S743–S750, S752/S753, S946–S950 through direct `rp_run`, or through wrappers `rp_launch`/`rp_wait`. Each asserts its case-specific launch/wait/post/evidence verdict | Fixture cap. **Not sensitive** for the short CLI commands or bounded fixture waits with at most 30 s configured wait; background work is covered by N24/N25 or separate result checks. No shell helper treats status 124 as a passing expected result. |
| N24 | same, :501–511, nominal 10 s stub-start wait | S743/S745/S746/S747/S748/S749/S750/S752/S753/S949, marker establishing child started before inspecting launch arguments, overlap or release | Margin. **Sensitive**. Refusal or incorrect child start are distinct from late scratch launch/setup. Callers that subsequently inspect an empty marker can fail even without checking the helper's immediate status. |
| N25 | same, :501–511, nominal 20 s exit receipt | S743/S745/S746/S747/S749/S750/S752/S753/S946/S949 normal/negative exit or receipt checks | Margin. **Sensitive**. Tests use actual asynchronous launch/supervision. Delay before exit can leave incomplete metadata or a missing marker at assertion. |
| N26 | `s745_role_process_wait_states.sh:53–65,114–124`, `s750_role_process_wait_fields.sh:54–56`, 3 s vanished-supervisor wait (S745) and restored shared 30 s normal wait | S745 gone and finished states; S750 completed lines and pipeline-field validation | 3/30 s fixture input. **Unknown**. Correct exit-receipt can lag, or supervisor death may still be unobservable after :120's 0.5 s allowance. |
| N27 | `route-child-helpers.sh:538–543`, nominal 10 s scratch HTTP listener ready | S704 R2 local listener live before verifying proxy-down routes | Margin. **Unknown**. Real Python startup must bind and publish ready, with no scheduler allowance beyond poll count. |
| N28 | `s916_codex_role_launch_integrity_check.sh:182`, child's ~15 s signal window, once per TERM/HUP | S916 child receives signal then modifies clone config before its stand-in exits | Margin. **Sensitive**. A delayed signal sender can miss the live child. |
| N29 | same, :194–199, ~20 s poll count after forwarding TERM/HUP | S916 launcher exits 97 with specific drift before the stated 20 s elapsed window | Published 20 s scenario threshold, implemented as bounded iterations. **Sensitive**. Slow delivery/reaping can fail. The test can also pass beyond the claimed wall limit because loop overhead is unmeasured. See F3. |
| N30 | `lme-857.py:299–308` through `lme-858.py:134–185,571–590`, default 180 s | S920–S931, S933 and S941–S944 evidence-bearing setup callers, where `evidence`/record construction seeds the valid log chain by running the real evidence publisher against 2000 fake suite lines | Margin. **Unknown**. A fixture-local suite, clone and comment publication can consume significant time under load. This cap precedes the assertion arms; a failed setup does not prove a later verify/caller cap was reached. Actual callers are listed in the case map after tracing construction, independently of verify timeouts. |
| N31 | `s474_commit_budget_outcomes.sh:9–15` via `commit-budget.sh:60–70`, 1 s budget in first successful-control arm | S474 immediate successful child starts and allows without elapsed timeout | Published scenario fixture setting. **Sensitive**. Check scheduling, exec and completion must win against the one-second watchdog. |
| N32 | same selector site, separate successful controls at 30 s and 999999 s | S474 accepts ordinary and upper-bound budgets and observes successful completion | Published scenario fixture settings. **Not sensitive** for these specific arms, which touch a local marker and exit without an injected sleep. |
| N33 | same case :16–20 and fixture :50, 10 s budget for child sleeping 2 s before a real failure | S474 preserves actual child failure and its output with no timeout | Published scenario fixture setting. **Sensitive**. The intended elapsed duration leaves 8 s, but delayed launch and resumption can cause a false timeout. |
| N34 | same case :21–25 and fixture :51, 1 s budget for child sleeping 4 s | S474 real timeout fails open, and proves child started | Published scenario fixture setting. **Sensitive** at the start-marker witness: a starved child can be killed before :48. Its intended timeout outcome alone is insensitive to slow child completion. |
| N35 | `commit-budget.sh:28–39`, up to five 1 s polls before the synthetic watchdog sleep failure | S473 injected watchdog sleep fails after the check's start is observed, and still blocks on real failure | Fixture race-prevention margin. **Not sensitive** for verdict alone because the stub records `attempted` and fails both with and without the receipt. That unconditional fallback leaves the required causal ordering unverified. See F6. |
| N36 | `lme-857.py:577`, outer 120 s cap | S882 timeout arm needs a completed exit and output for subsequent checks | Margin. **Not sensitive** independently. The same path enforces the stricter 90 s elapsed check when the subprocess returns. |
| N37 | same, :623, outer 60 s cap on busy invocation | S883 competing run must return to the lock-refusal assertions | Margin. **Not sensitive** independently. The same path enforces the stricter <20 s elapsed check when the subprocess returns. |
| N38 | same, :631–639, outer 120 s post-release collection for first holder | S883 first suite exits 0 with one posted record after release | Margin. **Unknown**. Publication and child reaping happen after release and can be delayed. |
| N39 | `lme-858.py:768,2063`, outer 90 s cap | S923/S942 lookup-deadline and S942 failed/malformed-read arms return a named verdict | Margin. **Not sensitive** independently. Successful collection still faces the stricter <30 s elapsed assertions on these arms. |
| N40 | `s745_role_process_wait_states.sh:47–52` and `s750_role_process_wait_fields.sh:48–52`, intentional one-second held wait | S745/S750 waiter reports running while the test holds the live stub | Published scenario fixture intent. **Not sensitive** for running outcome. The parent releases the stub only after the wait returns. |
| N41 | `s916_codex_role_launch_integrity_check.sh:186–192`, parent's ~10 s ready polls | S916 parent can verify the child is real and ready before sending each signal | Margin. **Sensitive**. A correct launcher may reach its ready marker after the bounded polls. |

Receipt intervals, fault delays and deadlines were traced to their consumer. Discovery S249/S266/S270/S273 are telemetry; S149 is a lower bound and later fake-sleep argv checks; S856's 10 s fault under a 1 s watchdog drives the intended red child and the passing timeout outcome; S219 is an explicit hang detector (N02); S701/S704 curl 3 s is a pinned production argv, while S704's fixture listener wait is N27. Policy deadline text in merge-risk, decision-table, stage-selection and release docs is static data. The epic sleep fault durations drive O828a–d and H11d; ordinary `sleep` intervals are recorded with their enclosing caps or excluded as stimulus. The separate S144 slow-real-failure arm (N03), S313 elapsed ceiling (N01), S170 budget (N04), S930 missing verifier (N22) and the shared role-process arm waits are regressions the historical table did not enumerate.

## Findings routed before affected evidence

| Finding | Summary and failure scenario | Location | Class, category, verdict, severity, cost | Falsifying check |
|---|---|---|---|---|
| F1 | A timeout arm returning the expected 124 at 75 s can pass the case even though both paths must finish well within one minute. | S882, `lme-857.py:575–579` | `test`, oracle coverage, CONFIRMED from source, medium, small | A timeout-path scratch result with correct status/state but elapsed ≥60 s fails the timing oracle. |
| F2 | A successful S850 reader at 0.996 s rounds to `1.00` and fails the <1 s comparison despite satisfying the stated bound. | S850, `s850_reader_heredoc_pass_linear.sh:40–54` | `test`, boundary correctness, CONFIRMED from formatting/comparison, low, small | An unrounded 0.996 s satisfies the ceiling and 1.004 s fails it, with exit and segment checks still exercised. |
| F3 | A launcher can exit after 20 elapsed seconds and before the 200th poll. The signal case then sees the correct status/drift and passes despite missing the scenario limit. | S916, `s916_codex_role_launch_integrity_check.sh:194–199` | `test`, oracle coverage, CONFIRMED from source, medium, small | A scratch launcher with correct response at >20 s fails even when polling-loop overhead keeps the attempt below 200 polls. |
| F4 | S882's timeout arm can accept exit 124 before the injected sleeper starts. `expect_refused` checks status and record absence, and `after_stop` skips the liveness check when no PID file exists. A 5 s run deadline can expire in setup, which also uses `run_bounded`. | S882, `lme-857.py:374–388,575–580,600–610`, `local-macos-evidence.sh:1191–1205` | `test`, injection coverage, CONFIRMED from control flow, medium, small | A timeout before creation of the sleeper must fail this arm even with exit 124, no published record and no residual lock. |
| F5 | A correctly shaped S313 execution lasting 2.8 s can pass its stated 2 s limit. For example, timestamps at second 100.05 and 102.85 become 100 and 102, which pass the integer comparison. | S313, `s313_agent_dispatch_fails_open.sh:49–62` | `test`, boundary correctness, CONFIRMED from timestamp arithmetic, low, small | A scratch run with valid fail-open output at 2.8 elapsed seconds fails the timing oracle independent of fractional start time. |
| F6 | S473 can pass without confirming that the watchdog sleep fault follows the check's start. After five polls the stub fails and writes `sleep-failed` even if `ran` is missing. The final assertions can accept both files if the check starts afterward. | S473, `commit-budget.sh:28–39,60–70` and `s473_commit_budget_sleep_failure.sh:10–14` | `test`, injection coverage, CONFIRMED from control flow, low, small | Delay check startup beyond the five polls. An injected pre-start failure cannot pass the post-start-fault arm. |

These are static contradictions or missing witness checks. The findings route to QA via the orchestrator. S313, S850, S882 and S916 remain in the manifest with their reservations held pending resolution. Their existing scenarios, cases and fixtures are byte-identical to I. No patch was attempted. [D874-1](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7522413413) resolves the zero-test provenance exception for #874. [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) carries measurement to #970.

## Using the checked inventory

The audit uses stable row IDs and repository paths. The [hit ledger](#occurrence-ledger) is the occurrence-level evidence, including exclusions and individual dispositions, and the [case map](#case-map) is the scenario and selector join. Their original TSV sources are marked in the appendix; the saved grep bytes are the marked workspace paths above. The ledger SHA-256 is `284fdb657e05cb6c6a85ba3e7db0d08b8d0c5878288bb42503472e847fbee52a`. The case map SHA-256 is `45a6edf92c5c6c88d2e0a5a3ab5bc5b4ad96eb2eef8e51486fec6fae29a70c7e`. QA reran both greps at I and M. All four outputs matched the saved bytes, every matching line had a disposition and the 1,732 ledger entries matched their recorded substrings and columns. The static finding table records source and arithmetic evidence, and [#874's Pipeline log](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7521233843) records where individual follow-ups were filed.

## Open queue and holds

The 64 exact basename selectors below consist of 60 unheld and open selectors plus four holds. Each selector and both load selectors resolve uniquely under the pinned runner's literal substring filter with `TEST_SHARD` unset. Keep S442 as a carrier only for separate H05a/H05b/H06b residuals. The shared O873b receipt remains #873-owned in S441/S442/S443. S570 and S571 carry only H11e/H11f respectively for this queue, with #828-owned outcomes recorded separately. Keep every independently reached arm and its failure attribution. One valid run can provide evidence for multiple reached arms, and a valid earlier failure can mask a later arm.

The archived window list `harness/windows.tsv` (unavailable workspace artifact) orders the 60 open selectors in W01–W31 and budgets 1,760 exclusive lock minutes before additional replacements or requalification. [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) cancelled those bookings, including the conditional W01 retry. The old times are evidence of the estimate. W01 was S505, release-sensitive S582/S583/S584/S588 were last in W30–W31. Re-sweep and reconcile the actual post-release/800 integration tree before a future run, including scenario locations, fallback behavior, model-record inputs, load case dependencies, and S274's copied tracked tree. Recheck affected inputs again at promotion. The four selector holds cover sibling arms as well. F6 is separate and does not enqueue S473.

Keep a selector in the queue while any in-scope arm is sensitive or unknown. To remove it after re-sweep, justify every arm. For an independent cap, trace successful completion and expiry and show that a credible passing-path budget covers launch, I/O, waiting, reaping and scheduling below the cap. A stricter elapsed oracle can establish redundancy when it encloses the same operation and expiry cannot bypass a witness. Unloaded ratios alone do not establish the loaded budget. [Volume ruling](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7522047454)

| Batch | Exact test/run.sh selector | In-scope rows | Lock minutes | State |
|---|---|---|---:|---|
| Reader and dispatch | `s850_reader_heredoc_pass_linear` | H01a | 8–13 | F2 hold |
| Reader and dispatch | `s509_agent_dispatch_review_regressions` | H02a, H02b, H02c | 8–13 | Open in #970 |
| Reader and dispatch | `s505_dispatch_prefix` | H03 | 8–13 | Open in #970 |
| Reader and dispatch | `s506_dispatch_sha` | H03 | 8–13 | Open in #970 |
| Reader and dispatch | `s507_dispatch_pr` | H03 | 8–13 | Open in #970 |
| Reader and dispatch | `s508_dispatch_wrapper` | H03 | 8–13 | Open in #970 |
| Reader and dispatch | `s313_agent_dispatch_fails_open` | N01 | 8–13 | F5 hold |
| Adoption locks | `s431_bundle_writer_serialization` | H04a, H04b, H06a | 9–15 | Open in #970 |
| Adoption locks | `s441_adoption_invalid_lock` | H05a, H05b, H06b | 9–15 | Open in #970 |
| Adoption locks | `s442_adoption_stale_lock` | H05a, H05b, H06b | 9–15 | Open in #970 |
| Adoption locks | `s443_adoption_unrelated_lock` | H05a, H05b, H06b | 9–15 | Open in #970 |
| Adoption locks | `s444_adoption_descendant_lock` | H07a, H07b, H07c, H07d, H07e | 9–15 | Open in #970 |
| Release dependency hang | `s583_release_review` | H12a, H12b, H12c | 12–20 | Open in #970 |
| Release dependency hang | `s584_release_review` | H12a, H12b, H12c | 12–20 | Open in #970 |
| Release pending | `s588_release_review` | H12d | 10–22 | Open in #970 |
| Commit watchdog | `s144_check_in_pre_commit` | H13a, H13b, N03 | 10–17 | Open in #970 |
| Commit watchdog | `s173_commit_check_kill_fallback` | H14a, H14b, H14c, H14d | 10–17 | Open in #970 |
| Commit watchdog | `s474_commit_budget_outcomes` | N31, N33, N34 | 8–13 | Open in #970 |
| Permission and comparison | `s490_permission_baseline_covering_assumed_header` | H15 | 8–15 | Open in #970 |
| Permission and comparison | `s491_permission_baseline_reject_verified_header` | H15 | 8–15 | Open in #970 |
| Permission and comparison | `s492_permission_baseline_offline_flag_inventory` | H15 | 8–15 | Open in #970 |
| Permission and comparison | `s493_permission_baseline_mark_flag_falsifiers` | H15 | 8–15 | Open in #970 |
| Permission and comparison | `s468_scenario_comparison_command` | H16 | 8–15 | Open in #970 |
| Epic residual caps | `s549_normalized_608` | H11b | 15–35 | Open in #970 |
| Epic residual caps | `s568_pagination` | H11b | 15–35 | Open in #970 |
| Epic residual caps | `s565_legacy_bytes` | H11d | 25–50 | Open in #970 |
| Epic residual caps | `s582_release_review` | H11d | 25–50 | Open in #970 |
| Epic residual caps | `s569_exact_caps` | H11b | 65–140 | Open in #970 |
| Epic residual caps | `s570_timeouts` | H11e | 35–65 | Open in #970 |
| Epic residual caps | `s571_endpoint_failures` | H11f | 15–35 | Open in #970 |
| Scope and signal | `s704_route_proxy_down` | N27 | 10–20 | Open in #970 |
| Scope and signal | `s916_codex_role_launch_integrity_check` | N28, N29, N41 | 10–25 | F3 hold |
| Role process | `s743_role_process_launch` | N24, N25 | 10–20 | Open in #970 |
| Role process | `s747_role_process_post` | N24, N25 | 10–20 | Open in #970 |
| Role process | `s748_role_process_profile` | N24 | 10–20 | Open in #970 |
| Role process | `s749_role_process_codex_inputs` | N24, N25 | 10–20 | Open in #970 |
| Role process | `s750_role_process_wait_fields` | N24, N25, N26 | 10–20 | Open in #970 |
| Role process | `s752_role_process_docs` | N24, N25 | 10–20 | Open in #970 |
| Role process | `s946_role_process_codex_launch_clone` | N25 | 10–20 | Open in #970 |
| Role process | `s949_role_process_codex_never_resumed` | N24, N25 | 10–20 | Open in #970 |
| Role process | `s745_role_process_wait_states` | N24, N25, N26 | 15–30 | Open in #970 |
| Role process | `s746_role_process_resume` | N24, N25 | 15–30 | Open in #970 |
| Role process | `s753_role_process_marker_block` | N24, N25 | 15–30 | Open in #970 |
| macOS evidence run | `s882_lme_timeout_signal` | N07, N08, N09, N10 | 10–25 | F1/F4 hold |
| macOS evidence run | `s883_lme_lock` | N11, N12, N13, N38 | 10–25 | Open in #970 |
| macOS evidence run | `s887_lme_log_chain` | N06 | 15–30 | Open in #970 |
| macOS evidence run | `s939_lme_run_commit_list` | N06, N15 | 15–30 | Open in #970 |
| macOS evidence verify | `s920_lmv_interface` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s921_lmv_capacity_cover` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s922_lmv_never_covered` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s923_lmv_unknown_blocks` | N18, N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s924_lmv_field_mutations` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s927_lmv_switch` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s929_lmv_merge_recheck` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s931_lmv_stages` | N17, N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s941_lmv_not_runnable` | N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s942_lmv_not_runnable_reads` | N18, N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s943_lmv_not_runnable_callers` | N20, N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s944_lmv_waiter_insteadof` | N20, N30 | 10–25 | Open in #970 |
| macOS evidence verify | `s925_lmv_log_chain` | N17, N30 | 20–45 | Open in #970 |
| macOS evidence verify | `s926_lmv_selection` | N17, N30 | 20–45 | Open in #970 |
| macOS evidence verify | `s928_lmv_guard_agree` | N30 | 20–45 | Open in #970 |
| macOS evidence verify | `s930_lmv_waiter` | N20, N22, N30 | 20–40 | Open in #970 |
| macOS evidence verify | `s933_lmv_other_repos` | N20, N30 | 35–70 | Open in #970 |

## W01 invalid evidence

- **Try 1** — `A89-window-v2`, reservation `C-874-W01-20261208T210010Z`. The 59% free-memory preflight passed. The host hid the child environment marker from `ps`; startup failed during the ownership probe, before burners or case starts. Probe PID 37894 was reaped and the window exited 1 with an empty remaining-process record in `load-874/window-4ca7d5e9bbb14b7d9b49f82314367bb2/window.jsonl` (unavailable workspace artifact). The wrapper `pilot/night-W01-try1.record` (unavailable workspace artifact) verified cleanup and released the reservation. [QA W01 pilot judgment](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532836174)
- **Try 2** — Mac14,3, macOS 27.2.1, eight logical CPUs, pinned I, `A89-window-v3`, nominal 250 ms samples, reservation `C-874-W01-20261208T214517Z`. The repaired ownership probe passed and the memory preflights read 47%. The harness SHA-256 is `ead697173acfe1410a5cb2026c40e61d13801e1e425d4091e76c6e3cf00cfa17`. All 197 attempt decisions have series key `2743ed3639b9c763ac4b61bc153fe084ababf0091cfc5369f0bcd8634057e540`. In 196 attempts the runner emitted one passing S505 result and exit 0. All 196 failed both demand and attribution screens. Paired runnable coverage was 0–12.38% against 50% and worst-segment residual was 3.177–6.824 cores against <1.0. Of those attempts, 187 had full observed joint overlap, nine missed the overlap floor and eight of those also exceeded the restart-gap limit. The five burners progressed on completed attempts, and their evidence gaps were 304–478 ms. The record identified zero outside runnable load-tool processes. The residual includes potentially missed short-lived owned work and mixed observer accounting. Window log `load-874/window-8e8e09bc74fe44cca8c814d39d9ebf58/window.jsonl` (unavailable workspace artifact) and full identity (unavailable workspace artifact) · [QA W01 pilot judgment](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532836174)
- **Try 2, attempt 197** — `ps` timed out at 450 ms. The runner was terminated with exit −15, no named result, and no completed exit coverage. This is a separate observer infrastructure failure. The window exited 1, logged no remaining identified processes, persisted matching `cleanup=complete` in `load-874/window-state.json` (unavailable workspace artifact) and released the reservation. The aborted attempt decision `s505_dispatch_prefix-fc8a5f105729409b8985fbe7de164026/decision.json` (unavailable workspace artifact) and wrapper `pilot/night-W01.record` (unavailable workspace artifact) are summarized in the [QA W01 pilot judgment](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532836174). The known process attribution limit was an unseen detached, reparented child without an identifying path. [Ownership limit](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7531224436)
- **Credit** — zero valid trials across both attempts and no qualified pilot. The recalculated single snapshots in the Architect's ruling motivate measuring duration. They do not prove elapsed demand. The observed deficit is confirmed for this collector, cadence and setup. Actual sustained oversubscription on this host remains unresolved. [W01 ruling](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532926278) · [Collector options](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532988741) · [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123)

## #970 qualification and measurement protocol

**Execution and authority.** [D874-2](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7533245123) provides no access and cancels all #874 execution. A fresh #970 series needs an approved, unattended and loss-checked scheduler/lifecycle collector. The current record has no qualified collector. The v3 scratch harness (unavailable workspace artifact) supplies the dispatch, measurement envelope, reservation and teardown mechanics. Its paired-snapshot demand, endpoint CPU attribution and old checkpoint (unavailable workspace artifact) are historical. The Architect's replacement rules below govern #970. Keep diagnostics from samples as diagnostics. Kernel trace, Xcode or DTrace access needs a separate maintainer decision. Substituting sampled demand estimates or CPU occupancy as credit changes the measurement promise and needs Product and maintainer approval. [Collector ruling](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532988741)

**Runner and reservation.** Use a clean, fixed and refreshed audit SHA on Darwin with eight active logical CPUs. Keep the runner Module and literal case-filter Interface. Unset `TEST_SHARD`. Use five continuously alive, CPU-progressing `/usr/bin/yes` burners redirected to `/dev/null` and restart the real `s274_one_definition_lint` and `s400_bundle_guard_parity` concurrently in owned trees with `TEST_JOBS=1 /bin/bash test/run.sh <load-selector>`. After observing both actual cases and all burners, run one exact target at a time with `TEST_JOBS=3 /bin/bash test/run.sh <selector>`. Keep the UTF-8 test locale, UTC timestamps and system-tool precedence accounted for in the fingerprint. The historical workspace harness `out/harness/run-a89.sh` (unavailable workspace artifact) provides this interface, to carry over into a qualified revision:

```sh
caffeinate -i out/harness/run-a89.sh --window-end "$END_UTC" --log "$LOG_ROOT" \
  --sha "$AUDIT_SHA" --lock-dir "$HEAVY_LOCK_DIR" --lock-id "$RESERVATION_ID" \
  "${selectors[@]}"
```

Within 22:00–07:00 Europe/Amsterdam, hold the exclusive shared `heavy.lock` with the matching pipeline and fresh reservation ID from before startup through teardown. The v3 `owner` record (unavailable workspace artifact) names pipeline C, reservation, command and UTC acquisition. Keep the preset UTC cutoff even if acquisition slips. Require at least 25% free memory at startup and again before burners. Reserve at least the existing 45-second teardown allowance inside the window. Keep checkpoints and the local writer interlock; the historical checkpoint (unavailable workspace artifact) and local writer interlock (unavailable workspace artifact) belong to V3. Verify TERM/KILL cleanup, direct-child reaping and two clear scans for owned groups, identified escapees and collector processes. Keep any still-owned reservation while cleanup is unverified. Release only against current cleanup proof and matching ownership. V3 exits 0 for completion, 1 for infrastructure error, 2 for cutoff/interruption or lost ownership, and 3 for unverified teardown. [Reservation procedure](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7528202286) · [Cleanup handling](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7528202286)

**Trial eligibility.**

1. Verify checkout identity around each attempt and preserve the full monotonic target runner interval from launch through exit as the denominator. Establish actual non-zombie joint S274/S400 overlap for at least 90%, at most 2 s unproven restart gap per load case, and the same five continuously alive, CPU-progressing burners. Require proof at launch and exit. Use a 500 ms maximum evidence gap wherever eligibility depends on periodic evidence.
2. On eight active logical CPUs, credit only measured joint-overlap time with at least nine distinct owned processes simultaneously running or scheduler-runnable. Count each process once when any thread qualifies. Include burners and both load trees plus the target tree, excluding the observer and helpers. Require at least 50% of the full runner interval, and report how qualified demand intersects the actual target case lifetime. Use a complete, loss-checked record of initial state, timestamped scheduler transitions and fork/exec/exit, with stable identities across PID reuse and reparenting. A complete transition trace can establish state between transitions beyond 500 ms. Missing data that preclude conservative reconstruction invalidate the attempt. Paired identities, unweighted endpoints, peaks, load averages and saturation are diagnostic.
3. Reconcile aligned host-busy CPU against disjoint CPU buckets for burners, both load trees, target and observer including helpers and attributable tracing workers, including short-lived or boundary-crossing work. Use contiguous approximately two-second segments. Merge a short tail into the preceding segment and use the whole span below two seconds. Check clock and counter error bounds. In each segment the conservative upper bound on outside or unattributed CPU must be strictly <1.0 core. Uncertain CPU stays in residual. Overlapping accounting, unexplained over-subtraction or insufficient coverage invalidate. Identified competing CPU-heavy work or an outside runnable load-tool process independently invalidates. Observer CPU must average ≤0.25 core across the trial and must not materially disturb scheduling. Capture costs, loss and segmentation need evidence.
4. Require the exact single named runner verdict, `Cases run: 1`, compatible exit and timing. Apply identical eligibility gates to passes and assertion failures. Retain every invalid attempt and reason and replace it. Valid named failures count toward the ten even when they mask a later arm. Record masking and avoid assigning an unreached bound the failure. Archive the raw trace and loss diagnostics, decisions, identity/lifecycle and clock evidence, bucket totals, observer cost, load/restart logs, launch and wait times, commands and runner diagnostics. [Replacement eligibility and pilot rules](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532926278) · [Volume ruling](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7522047454)

**Pilot gate and fingerprint.** First dry-verify identity reuse, loss handling, turnover, short-lived CPU attribution and limits on saved or synthetic inputs. Qualify W01 with ten valid sequential S505 attempts inside one reservation and under one fingerprint. A valid named assertion failure counts. QA verifies recomputable demand during actual fixture work, full runner coverage, all load and CPU gates, progress, the recorded lock and memory preflights and complete cleanup. Keep W02 onward held until QA qualifies W01. Repeatable capture, attribution or cleanup failure leaves the protocol unqualified, as does a trace showing that the fixed workload falls short. The workload and thresholds stay fixed absent a Product/maintainer decision.

V3 computes the series key as SHA-256 of UTF-8 `json.dumps(identity, sort_keys=True)`. The identity contains the SHA and absolute checkout path, digests of `git show-ref` and NUL-delimited Git configuration, shallow state, harness bytes (unavailable workspace artifact), protocol version/rules and sample cadence, uname/OS/model/physical CPU, resolved tools and their digests, selected tool versions, Python executable/version, runner environment and platform identity. For #970 retain those dependencies, and fingerprint the qualified collector build, launch configuration and export/decoder, effective workload and trace/loss, timing, ownership, attribution and screening rules. Record the full identity and resulting key alongside raw evidence and decisions. A changed SHA, ref/config, environment, tool/collector, harness or eligibility rule starts a fresh series and requires requalification. Across windows reuse progress only for the identical qualified fingerprint with newly verified warmed load. W01 v2/v3 contribute zero credit. Historical harness identity (unavailable workspace artifact) and checkpoint (unavailable workspace artifact) · [Pilot handoff](https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-7532926278)

**Outcomes and follow-ups.** Take ten valid trials per selector and report per row with arm reachability and diagnostic attribution. A valid failure attributable to a bound makes the row `confirmed fragile`. Ten passing observations support `no failure seen`; the approximately 26% one-sided 95% upper bound requires independent equal-probability trials, an assumption shared load or restart loops may violate. Unreached or unmeasured rows remain open. Record machine and software identity and differences in hardware, scheduler, image and artificial workload versus the hosted three-core macOS VM. Ordinary hosted CI only corroborates, and local trials establish no hosted failure rate. Product routes each confirmed fragile row to the same-bound issue or a new one under #528 or #853, with 10/10 qualifying load passes and the expected red result from a scratch hang, scaling or property-specific mutant. Preserve the original oracle and other assertions. Record per fragile row whether #873 applies as is, applies with a change, or does not apply, with the reason and preserved falsifier. Compare event/exit completion with S442/S860, isolated child CPU plus separate hang detection with S412, and true deadline/cause/survivor witnesses with #828. A published elapsed requirement needs owner agreement before changing the oracle. [A89/#873](../ARCHITECTURE.md#a89--contention-independent-bounds-for-s412-s442-and-s860-873-epic-853-blocks-856--accepted-2026-12-03) · [#970](https://github.com/TiesL/spec-driven-guardrails/issues/970)

The audited tree contains the #873 changes from PR #875 and the #828 precedent from PR #889. Their archived diffs are available for the Reviewer to cross-check ownership, contract pins and the preserved witnesses. [#875](https://github.com/TiesL/spec-driven-guardrails/pull/875) · [#889](https://github.com/TiesL/spec-driven-guardrails/pull/889)


## Embedded QA records

These fenced blocks reproduce the source TSV bytes, including headers and final newlines. Extract the lines between each `tsv` fence without the fences, preserving tabs and LF line endings, and verify the published SHA-256 values below. QA historically compared them with the original workspace source TSVs (unavailable workspace artifact). The occurrence ledger joins each revision, expression, path, line, column and matched text to inventory IDs or an exclusion; the case map joins inventory IDs to scenarios, scenario lines, exact selectors and match counts. Source identity establishes fidelity to QA's evidence, not independent validation of its judgments.

### Occurrence ledger

Source `qa-pass1-hit-ledger.tsv` (unavailable workspace artifact): 1,732 records excluding header; SHA-256 `284fdb657e05cb6c6a85ba3e7db0d08b8d0c5878288bb42503472e847fbee52a`.

```tsv
sha	expression	path	line	column	match	disposition
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s131_finding_carryforward_gate.sh	9	20	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s135_codeless_ci_policy_documented.sh	7	65	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	71	24	sleep 1	N03
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	112	57	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	112	111	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	113	1	SECONDS	H13a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	115	1	elapsed	H13a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	115	10	SECONDS	H13a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	117	5	elapsed	H13a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	117	64	elapsed	H13a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s144_check_in_pre_commit.sh	122	1	sleep 1	H13b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	29	13	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	35	10	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	37	8	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	38	1	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	39	5	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	39	87	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s149_wait_for_ci.sh	39	98	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	39	71	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	40	1	SECONDS	H14a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	42	1	elapsed	H14a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	42	10	SECONDS	H14a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	44	5	elapsed	H14a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	44	64	elapsed	H14a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	49	1	sleep 1	H14b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	54	122	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	54	134	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	55	1	SECONDS	H14c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	57	1	elapsed	H14c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	57	10	SECONDS	H14c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	59	5	elapsed	H14c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	59	64	elapsed	H14c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s173_commit_check_kill_fallback.sh	60	1	sleep 1	H14d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s174_commit_check_budget_validated.sh	26	32	sleep 1	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s219_s222_macos_ci_leg.sh	127	7	sleep 3	N02
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s249_record_reader_property_arm.sh	409	9	date +%s	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s249_record_reader_property_arm.sh	411	9	date +%s	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s266_gate_bounded_framing.sh	73	31	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s266_gate_bounded_framing.sh	73	72	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s266_gate_bounded_framing.sh	75	8	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s266_gate_bounded_framing.sh	76	48	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s266_gate_bounded_framing.sh	76	63	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s270_role_label_v2_counted_bundle.sh	15	15	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s270_role_label_v2_counted_bundle.sh	19	20	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s270_role_label_v2_counted_bundle.sh	36	57	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s270_role_label_v2_counted_bundle.sh	43	128	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s273_collector_v2_counted_hostile.sh	33	28	elapsed	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s273_collector_v2_counted_hostile.sh	62	32	elapsed	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s313_agent_dispatch_fails_open.sh	49	9	date +%s	N01
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s313_agent_dispatch_fails_open.sh	52	9	date +%s	N01
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s3_sandbox_refuses_real_home.sh	45	21	date +%s	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s473_commit_budget_sleep_failure.sh	14	42	elapsed	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s474_commit_budget_outcomes.sh	2	45	elapsed	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s474_commit_budget_outcomes.sh	22	21	elapsed	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s474_commit_budget_outcomes.sh	24	21	elapsed	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s474_commit_budget_outcomes.sh	25	21	elapsed	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s585_release_review.sh	2	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s617_merge_risk_hold_300_seconds.sh	2	24	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s627_merge_risk_core_edit_pointer_headroom.sh	49	53	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s654_merge_risk_binding_time_expiry.sh	2	42	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s704_route_proxy_down.sh	127	10	deadline	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s745_role_process_wait_states.sh	47	26	SECONDS	N40
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s745_role_process_wait_states.sh	53	26	SECONDS	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s745_role_process_wait_states.sh	114	26	SECONDS	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s745_role_process_wait_states.sh	120	1	sleep 0	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s745_role_process_wait_states.sh	124	26	SECONDS	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s750_role_process_wait_fields.sh	48	26	SECONDS	N40
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s750_role_process_wait_fields.sh	54	26	SECONDS	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s838_runner_timing.sh	10	23	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s839_runner_shards.sh	15	24	seconds	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s850_reader_heredoc_pass_linear.sh	33	9	time.monotonic	H01a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s850_reader_heredoc_pass_linear.sh	36	75	timeout=	H01b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s850_reader_heredoc_pass_linear.sh	40	1	elapsed	H01a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s850_reader_heredoc_pass_linear.sh	40	11	time.monotonic	H01a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s850_reader_heredoc_pass_linear.sh	41	15	elapsed	H01a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s856_native_pending_commit.sh	76	1	sleep 1	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s896_check_waits_for_late_validators.sh	18	1	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s896_check_waits_for_late_validators.sh	33	1	sleep 5	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s916_codex_role_launch_integrity_check.sh	182	32	sleep 0	N28
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s916_codex_role_launch_integrity_check.sh	186	65	sleep 0	N41
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/cases/s916_codex_role_launch_integrity_check.sh	194	66	sleep 0	N29
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/backlog-724-cases.py	175	28	timeout=	O873c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/check-differential-854.sh	51	29	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	312	9	deadline	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	312	20	time.monotonic	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	314	16	time.monotonic	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	314	35	deadline	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	316	13	time.sleep	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	666	13	deadline	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	666	24	time.monotonic	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	668	69	time.monotonic	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	668	88	deadline	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	669	17	time.sleep	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	679	31	timeout=	H04b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	792	9	deadline	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	792	20	time.monotonic	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	794	65	time.monotonic	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	794	84	deadline	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	795	13	time.sleep	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	823	84	timeout=	H05a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	829	50	timeout=	H05b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	858	5	deadline	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	858	16	time.monotonic	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	860	12	time.monotonic	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	860	31	deadline	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	862	9	time.sleep	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	875	84	timeout=	H07b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	893	9	deadline	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	893	20	time.monotonic	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	894	74	time.monotonic	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	894	93	deadline	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	895	13	time.sleep	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/codex-594.py	925	50	timeout=	H07e
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/decision-table-415.py	193	62	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/decision-table-415.py	194	96	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/decision-table-415.py	195	96	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/decision-table-415.py	282	101	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/decision-table-415.py	284	151	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	20	56	timeout=	H02c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	34	13	time.monotonic	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	40	54	timeout=	H02a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	44	21	time.monotonic	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	63	7	deadline	H02a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	81	19	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	82	48	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	83	80	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	85	13	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	86	42	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	88	88	elapsed	H02b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	90	14	elapsed	H02a mutant decision, elapsed telemetry
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	93	15	deadline	H02a mutant decision, elapsed telemetry
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-regressions-618.py	93	50	elapsed	H02a mutant decision, elapsed telemetry
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/dispatch-residuals-618.py	27	87	timeout=	H03
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	23	18	SECONDS	O828a/O828b/O828c/O828d/O828e source pins
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	24	1	DEADLINE	O828a/O828b/O828c/O828d/O828e source pins
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	24	36	SECONDS	O828a/O828b/O828c/O828d/O828e source pins
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	29	6	TIMEOUT =	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	30	1	DEADLINE	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	30	21	deadline	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	31	21	deadline	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	32	33	DEADLINE	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	295	9	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	315	5	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	317	5	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	319	7	time.monotonic	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	320	7	time.monotonic	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	323	9	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	325	5	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	331	19	time.monotonic	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	332	64	time.monotonic	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	333	17	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	341	13	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	343	13	time.sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	450	44	DEADLINE	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	450	82	DEADLINE	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	452	36	DEADLINE	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	455	37	timeout=	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	464	80	timeout=	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	488	39	DEADLINE	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	515	18	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	515	38	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	799	83	timeout=	H11d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	895	17	time.monotonic	O828a plus H11e at runner call, elapsed telemetry
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	898	45	time.monotonic	O828a plus H11e at runner call, elapsed telemetry
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	899	52	deadline	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	903	14	DEADLINE	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	903	48	SECONDS	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	904	93	sleep 0	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	906	38	SECONDS	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	923	78	time.sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	960	27	time.monotonic	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	962	78	time.monotonic	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	963	25	time.sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	991	35	deadline	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	992	11	deadline	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	993	37	deadline	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	993	55	DEADLINE	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	993	88	SECONDS	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	994	55	SECONDS	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1001	3	sleep 1	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1007	17	time.monotonic	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1008	76	deadline	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1009	23	DEADLINE	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1010	39	time.monotonic	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1016	17	deadline	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1018	37	deadline	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1018	55	DEADLINE	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1018	89	SECONDS	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1028	17	time.monotonic	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1029	98	timeout=	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1030	9	elapsed	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1030	19	time.monotonic	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1037	34	elapsed	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1044	66	SECONDS	O828e plus H11f at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1122	83	timeout=	O828f
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1129	48	seconds	O828f
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1226	373	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1226	425	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/epic-651.py	1255	75	timeout=	H11g
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857-gh.py	296	17	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	23	44	DEADLINE	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	23	53	SECONDS	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	24	18	deadline	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	266	27	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	269	30	sleep 0	N13 hold
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	299	42	timeout=	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	304	38	timeout=	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	402	20	seconds	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	403	25	seconds	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	407	9	time.sleep	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	577	61	DEADLINE	N07/N36
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	577	70	SECONDS	N07/N36
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	577	86	timeout=	N07/N36
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	578	44	deadline	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	579	60	deadline	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	590	34	timeout=	N09
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	607	13	time.sleep	N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	623	27	timeout=	N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	631	38	timeout=	N38
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	642	30	timeout=	N14
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	701	96	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	1115	20	deadline	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	1116	45	DEADLINE	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	1116	54	SECONDS	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	1126	64	deadline	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-857.py	1162	27	timeout=	N14
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858-gh.py	183	65	deadline	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858-gh.py	188	9	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	14	63	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	15	36	DEADLINE	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	15	45	SECONDS	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	395	74	deadline	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	478	45	elapsed	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	479	55	elapsed	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	479	86	elapsed	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	492	58	timeout=	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	498	72	timeout=	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	766	27	deadline	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	768	60	DEADLINE	N18/N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	768	69	SECONDS	N18/N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	768	85	timeout=	N18/N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	769	47	deadline	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	770	13	elapsed	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	770	36	deadline	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	770	69	elapsed	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1235	53	timeout=	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1245	67	timeout=	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1264	64	timeout=	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1267	23	timeout=	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1424	18	date check: exit %s, %s	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1678	13	elapsed	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1679	110	elapsed	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1752	27	elapsed	N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1753	46	elapsed	N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	1860	36	timeout=	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2059	58	deadline	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2060	49	DEADLINE	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2060	58	SECONDS	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2063	36	timeout=	N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2065	22	deadline	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2068	17	elapsed	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2068	73	elapsed	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/lme-858.py	2183	103	timeout=	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	77	27	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	136	19	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	139	14	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	139	23	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	139	48	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	403	60	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	403	70	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	403	79	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	403	97	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	624	85	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	734	47	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	781	57	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	787	39	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	787	61	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	787	74	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	787	95	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	788	41	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	788	62	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	788	74	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	843	5	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	853	14	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	853	36	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	854	56	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	862	18	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	862	29	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	1615	68	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2116	53	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2118	26	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2119	27	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2120	27	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2120	86	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2123	48	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2123	133	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2131	18	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2131	46	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2135	43	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2965	43	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	2999	73	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	3074	7	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	3074	17	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	3074	46	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	3188	98	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5367	52	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5367	60	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5367	69	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5367	85	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5497	156	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5510	8	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5511	21	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5511	30	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5511	82	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5511	91	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5512	29	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5513	48	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5513	63	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5513	104	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5525	15	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5525	24	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5527	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5527	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5527	91	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	5529	64	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6087	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6087	69	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6088	25	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6088	66	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6089	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6089	69	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6090	25	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6090	66	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6091	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6091	30	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6119	17	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6124	50	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6182	65	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6183	41	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6208	39	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6208	60	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6209	68	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6209	84	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6221	106	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6226	35	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6227	61	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	6242	100	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/merge-risk-646.py	7724	11	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/permission-baseline-cases.py	39	65	timeout=	H15
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	74	76	timeout=	H12d
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	87	5	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	90	35	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	91	112	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	93	133	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	127	70	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	130	13	time.monotonic	H12b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	136	38	timeout=	H12a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	137	13	elapsed	H12b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	137	23	time.monotonic	H12b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	140	16	elapsed	H12b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	141	75	elapsed	H12b
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	152	17	time.sleep	H12c
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	257	75	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	258	78	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	261	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	261	48	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	263	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	265	16	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	265	63	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	265	125	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	266	35	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/release-663.py	266	61	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	70	19	SECONDS	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	106	35	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	166	35	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	322	3	deadline	N23
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	328	5	sleep 0	N23
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	501	13	seconds	N24/N25
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-process-helpers.sh	509	5	sleep 0	N24/N25
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	27	61	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	30	6	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	48	37	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	50	88	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	69	27	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	71	106	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	217	15	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	222	21	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	227	80	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	227	93	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	229	37	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	229	50	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	232	9	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	232	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	234	56	deadline	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	234	100	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	243	79	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	452	35	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	452	48	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	462	45	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	518	60	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	523	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	525	33	timeout=	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	525	46	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	527	13	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	527	23	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	528	69	deadline	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	528	96	DEADLINE	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	528	106	elapsed	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	530	9	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	530	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	531	67	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	631	15	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	638	86	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	784	15	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	825	42	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	1151	19	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/role-stage-599.py	1155	42	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/route-child-helpers.sh	540	5	sleep 0	N27
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/scenario-comparison-command-cases.py	113	75	timeout=	H16
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/stage-selection-647.py	88	36	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/stage-selection-647.py	96	34	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/stage-selection-647.py	97	62	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/temporary-panel-645.py	2163	79	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/temporary-panel-645.py	2257	58	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/temporary-panel-645.py	2265	58	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/wip-706-substitutions.json	42	68	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/wip-promotion-706.py	33	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/wip-promotion-706.py	33	92	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G1	test/fixtures/wip-promotion-706.py	33	162	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	6	65	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	70	6	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	71	24	sleep	N03
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	109	11	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	112	57	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	112	111	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	116	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	121	100	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	122	1	sleep	H13b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s144_check_in_pre_commit.sh	127	56	timeout	H13b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	24	67	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	36	24	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	36	51	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	60	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	60	62	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	74	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	86	36	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	96	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	112	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	118	66	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	126	23	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	126	33	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	129	7	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	131	1	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	132	26	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	162	19	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	162	47	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	162	76	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	178	18	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	179	32	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	185	19	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	188	43	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	205	3	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	207	23	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	222	77	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	223	75	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	239	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	239	62	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	242	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	244	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	246	13	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	256	3	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	257	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s149_wait_for_ci.sh	258	38	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s170_repo_check_commit_end_to_end.sh	21	21	timeout	N04
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s170_repo_check_commit_end_to_end.sh	23	61	timeout	N04
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s172_docs_describe_commit_check_split.sh	19	59	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s172_docs_describe_commit_check_split.sh	20	58	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	2	71	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	5	24	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	38	64	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	39	71	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	43	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	46	100	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	49	1	sleep	H14b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	50	125	timeout	H14b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	54	122	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	54	134	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	58	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	60	1	sleep	H14d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s173_commit_check_kill_fallback.sh	64	90	timeout	H14d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s174_commit_check_budget_validated.sh	2	102	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s174_commit_check_budget_validated.sh	8	53	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s174_commit_check_budget_validated.sh	32	78	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s219_s222_macos_ci_leg.sh	113	36	watchdog	N02
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s219_s222_macos_ci_leg.sh	127	7	sleep	N02
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s273_collector_v2_counted_hostile.sh	29	42	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s273_collector_v2_counted_hostile.sh	33	45	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s273_collector_v2_counted_hostile.sh	58	42	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s273_collector_v2_counted_hostile.sh	62	83	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	42	25	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	57	11	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	58	15	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	58	49	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	192	13	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	192	33	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	194	30	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	194	84	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	195	24	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	18	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	50	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	78	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	201	38	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s411_bundle_interrupted_refresh.sh	5	75	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s426_bundle_retry_changed_source.sh	2	22	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s472_commit_budget_whole_value.sh	21	48	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	2	20	watchdog	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	2	29	sleep	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	11	21	watchdog	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	11	30	sleep	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	14	21	sleep	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s473_commit_budget_sleep_failure.sh	14	50	timeout	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	2	53	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	14	53	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	20	40	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	21	14	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	22	29	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	24	29	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s474_commit_budget_outcomes.sh	25	29	timeout	N31/N32/N33/N34
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s701_route_claude_child.sh	63	63	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s704_route_proxy_down.sh	7	16	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s704_route_proxy_down.sh	25	38	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s704_route_proxy_down.sh	128	10	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s704_route_proxy_down.sh	270	48	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s704_route_proxy_down.sh	299	107	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	2	39	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	7	37	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	50	24	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	50	69	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	92	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	92	16	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	93	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	93	25	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	94	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	99	21	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s711_route_portability.sh	142	10	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s745_role_process_wait_states.sh	120	1	sleep	N26
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s79_broken_symlink_reports_itself.sh	57	24	alarm	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s838_runner_timing.sh	10	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s850_reader_heredoc_pass_linear.sh	10	34	timeout	H01a/H01b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s850_reader_heredoc_pass_linear.sh	36	75	timeout	H01b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	57	15	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	76	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	78	65	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	79	31	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	80	23	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s856_native_pending_commit.sh	81	53	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s882_lme_timeout_signal.sh	2	41	timeout	N07/N08/N09/N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s882_lme_timeout_signal.sh	8	93	timeout	N07/N08/N09/N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s896_check_waits_for_late_validators.sh	18	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s896_check_waits_for_late_validators.sh	33	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s916_codex_role_launch_integrity_check.sh	182	32	sleep	N28
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s916_codex_role_launch_integrity_check.sh	186	65	sleep	N41
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s916_codex_role_launch_integrity_check.sh	194	66	sleep	N29
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	2	65	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	29	29	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	33	33	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	37	83	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	40	31	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	42	51	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/cases/s91_sessionend_push_timeout.sh	43	51	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-698-exact.py	78	65	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-698-exact.py	95	65	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-699-substitutions.json	15	589	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-699-substitutions.json	16	851	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-724-cases.py	175	28	timeout	O873c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/backlog-724-substitutions.json	28	2194	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/baseline/CHANGES.md.snapshot	235	25	poll	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/baseline/LEESMIJ.md	281	46	alarm	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/check-differential-854.sh	51	29	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	206	75	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	316	18	sleep	H06a/H06b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	467	34	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	469	34	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	472	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	603	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	605	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	607	64	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	608	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	668	50	poll	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	669	22	sleep	H04a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	679	19	communicate(	H04b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	679	31	timeout	H04b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	794	46	poll	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	795	18	sleep	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	798	23	poll	O873b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	823	84	timeout	H05a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	829	38	communicate(	H05b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	829	50	timeout	H05b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	862	14	sleep	H07a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	875	84	timeout	H07b
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	892	9	await_file	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	894	55	poll	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	895	18	sleep	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	897	23	poll	H07c/H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	909	9	await_file	H07c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	915	9	await_file	H07d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	925	38	communicate(	H07e
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	925	50	timeout	H07e
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	1136	27	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	1137	87	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/codex-594.py	1139	47	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	4	65	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	11	35	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	22	45	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	28	23	sleep	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	28	33	SLEEP	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	37	30	sleep	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	41	1	SLEEP	N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	42	45	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	43	70	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	44	21	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	51	3	timeout	N34 plus injected duration
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	60	38	sleep	N31/N32/N33/N34/N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	61	34	sleep	N31/N32/N33/N34/N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	68	37	sleep	N31/N32/N33/N34/N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/commit-budget.sh	73	68	timeout	N31/N32/N33/N34/N35
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-regressions-618.py	20	56	timeout	H02c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-regressions-618.py	40	54	timeout	H02a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-regressions-618.py	62	39	timeout	H02a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-regressions-618.py	68	59	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-regressions-618.py	87	15	TIMEOUT	H02a timeout diagnostic
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/dispatch-residuals-618.py	27	87	timeout	H03
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	25	20	sleep	O828a/O828b/O828c/O828d/O828e source pins
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	29	36	timeout	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	31	1	WATCHDOG	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	31	48	watchdog	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	32	43	WATCHDOG	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	32	62	watchdog	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	44	16	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	295	14	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	313	52	time.time(	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	315	10	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	317	10	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	323	14	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	325	10	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	329	39	watchdog	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	330	74	poll	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	333	22	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	341	18	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	343	18	sleep	O828d event protocol and injected faults
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	450	92	WATCHDOG	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	451	48	WATCHDOG	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	452	46	WATCHDOG	O828a/O828b/O828d/O828e causes
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	455	37	timeout	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	456	11	timeout	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	464	80	timeout	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	464	88	timeout	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	475	55	timeout	H11a/H11b/H11c/H11e/H11f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	799	83	timeout	H11d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	900	13	watchdog	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	900	73	sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	904	93	sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	923	83	sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	927	23	watchdog	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	929	71	WATCHDOG	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	963	30	sleep	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	968	33	poll	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	980	29	poll	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	982	25	.wait(	O828d plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1001	3	sleep	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1008	49	watchdog	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1009	33	WATCHDOG	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1012	37	watchdog	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1012	58	timeout	O828b plus H11e at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1029	98	timeout	O828c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1043	16	timeout	O828e plus H11f at runner call
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1122	83	timeout	O828f
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/epic-651.py	1255	75	timeout	H11g
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857-gh.py	39	9	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857-gh.py	295	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857-gh.py	296	22	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857-gh.py	296	31	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	265	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	266	27	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	269	30	sleep	N13 hold
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	299	42	timeout	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	304	26	communicate(	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	304	38	timeout	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	304	46	timeout	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	307	26	communicate(	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	308	52	timeout	N05/N06/N14/N30/N36/N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	402	5	wait_for	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	403	11	time.time(	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	404	11	time.time(	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	407	14	sleep	N08/N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	575	24	timeout	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	575	41	sleep	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	576	10	time.time(	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	577	86	timeout	N07/N36
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	579	11	time.time(	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	580	21	timeout	N07
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	581	40	sleep	N08
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	587	18	wait_for	N08
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	590	22	communicate(	N09
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	590	34	timeout	N09
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	593	22	communicate(	N09
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	605	15	time.time(	N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	606	15	time.time(	N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	607	18	sleep	N10
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	619	37	wait_for	N11
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	622	10	time.time(	N12
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	623	27	timeout	N37
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	625	11	time.time(	N12
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	625	75	time.time(	N12
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	631	26	communicate(	N38
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	631	38	timeout	N38
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	634	26	communicate(	N38
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	642	30	timeout	N14
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	674	87	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	1115	41	sleep	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	1120	14	time.time(	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	1126	19	time.time(	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	1126	96	time.time(	N15
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-857.py	1162	27	timeout	N14
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-gh.py	39	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-gh.py	181	15	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-gh.py	188	14	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-gh.py	188	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	28	29	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	29	3	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	29	32	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	38	13	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	116	12	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	116	54	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	119	17	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	120	18	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	123	1	sleep	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	143	17	poll	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858-prechange/wait-for-ci	168	3	sleep	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	62	84	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	395	45	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	413	20	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	413	48	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	413	77	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	492	58	timeout	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	495	10	time.time(	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	498	72	timeout	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	498	80	timeout	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	500	30	time.time(	N16/N17/N39 and elapsed flow to N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	607	86	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	767	34	sleep	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	768	85	timeout	N18/N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	769	77	timeout	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1235	53	timeout	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1236	41	timeout	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1241	10	time.time(	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1245	22	communicate(	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1245	67	timeout	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1245	75	timeout	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1249	22	communicate(	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1251	76	timeout	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1252	98	time.time(	N19/N20 and elapsed flow to N21/N22
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1264	54	poll	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1264	64	timeout	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1266	31	WAIT_FOR	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1266	68	WAIT_FOR	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1266	96	poll	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1267	23	timeout	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1267	31	timeout	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1661	38	poll	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1690	38	poll	N20/N21
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1859	60	WAIT_FOR	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1859	90	WAIT_FOR	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	1860	36	timeout	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2059	71	sleep	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2060	82	timeout	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2063	36	timeout	N39
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2065	80	sleep	N18
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2183	36	WAIT_FOR	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2183	69	WAIT_FOR	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/lme-858.py	2183	103	timeout	N20
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	996	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	1696	26	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	1727	7	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	1761	94	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	1763	65	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	2757	70	Retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	2946	59	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	5413	118	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	5491	54	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	5493	59	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	5692	11	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/merge-risk-646.py	6211	36	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/permission-baseline-cases.py	39	65	timeout	H15
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	74	76	timeout	H12d
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	115	15	watchdog	H12a/H12b/H12c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	127	75	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	136	26	communicate(	H12a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	136	38	timeout	H12a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	152	22	sleep	H12c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	152	83	time.time(	H12c
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	168	21	poll	Excluded — untimed sentinel and red cleanup after witness
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	174	21	poll	Excluded — untimed sentinel and red cleanup after witness
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	176	17	.wait(	Excluded — untimed sentinel and red cleanup after witness
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/release-663.py	184	11	communicate(	Excluded — untimed sentinel and red cleanup after witness
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	39	18	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	106	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	166	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	328	5	sleep	N23
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	502	26	timeout	N24/N25
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-process-helpers.sh	509	5	sleep	N24/N25
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-resources-726.sh	116	63	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	28	29	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	48	37	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	50	88	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	50	96	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	69	27	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	71	106	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	71	114	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	227	80	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	229	37	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	234	66	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	452	35	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/role-stage-599.py	525	33	timeout	O873a
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/route-child-helpers.sh	18	47	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/route-child-helpers.sh	78	12	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/route-child-helpers.sh	540	5	sleep	N27
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/scenario-comparison-command-cases.py	113	75	timeout	H16
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	46	56	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	62	57	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	177	30	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	473	105	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	517	26	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	518	70	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	520	108	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	748	61	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	752	28	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	787	118	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	788	5	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	789	53	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	789	93	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	790	58	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	805	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	816	54	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	826	44	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	834	103	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	843	101	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	850	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1382	109	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1384	65	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1545	57	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1797	42	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1801	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1808	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1909	82	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1919	52	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1922	64	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	1924	62	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2163	106	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2164	29	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2164	85	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2172	12	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2173	12	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2181	84	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
9a669a3955f4d3be1155b726e2c8897ff189e285	G2	test/fixtures/temporary-panel-645.py	2182	97	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s131_finding_carryforward_gate.sh	9	20	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s135_codeless_ci_policy_documented.sh	7	65	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	71	24	sleep 1	N03
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	112	57	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	112	111	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	113	1	SECONDS	H13a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	115	1	elapsed	H13a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	115	10	SECONDS	H13a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	117	5	elapsed	H13a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	117	64	elapsed	H13a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s144_check_in_pre_commit.sh	122	1	sleep 1	H13b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	29	13	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	35	10	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	37	8	date +%s	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	38	1	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	39	5	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	39	87	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s149_wait_for_ci.sh	39	98	elapsed	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	39	71	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	40	1	SECONDS	H14a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	42	1	elapsed	H14a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	42	10	SECONDS	H14a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	44	5	elapsed	H14a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	44	64	elapsed	H14a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	49	1	sleep 1	H14b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	54	122	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	54	134	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	55	1	SECONDS	H14c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	57	1	elapsed	H14c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	57	10	SECONDS	H14c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	59	5	elapsed	H14c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	59	64	elapsed	H14c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s173_commit_check_kill_fallback.sh	60	1	sleep 1	H14d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s174_commit_check_budget_validated.sh	26	32	sleep 1	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s219_s222_macos_ci_leg.sh	127	7	sleep 3	N02
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s249_record_reader_property_arm.sh	409	9	date +%s	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s249_record_reader_property_arm.sh	411	9	date +%s	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s266_gate_bounded_framing.sh	73	31	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s266_gate_bounded_framing.sh	73	72	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s266_gate_bounded_framing.sh	75	8	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s266_gate_bounded_framing.sh	76	48	seconds	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s266_gate_bounded_framing.sh	76	63	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s270_role_label_v2_counted_bundle.sh	15	15	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s270_role_label_v2_counted_bundle.sh	19	20	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s270_role_label_v2_counted_bundle.sh	36	57	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s270_role_label_v2_counted_bundle.sh	43	128	SECONDS	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s273_collector_v2_counted_hostile.sh	33	28	elapsed	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s273_collector_v2_counted_hostile.sh	62	32	elapsed	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s313_agent_dispatch_fails_open.sh	49	9	date +%s	N01
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s313_agent_dispatch_fails_open.sh	52	9	date +%s	N01
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s3_sandbox_refuses_real_home.sh	45	21	date +%s	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s473_commit_budget_sleep_failure.sh	14	42	elapsed	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s474_commit_budget_outcomes.sh	2	45	elapsed	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s474_commit_budget_outcomes.sh	22	21	elapsed	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s474_commit_budget_outcomes.sh	24	21	elapsed	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s474_commit_budget_outcomes.sh	25	21	elapsed	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s585_release_review.sh	2	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s617_merge_risk_hold_300_seconds.sh	2	24	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s627_merge_risk_core_edit_pointer_headroom.sh	49	53	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s654_merge_risk_binding_time_expiry.sh	2	42	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s704_route_proxy_down.sh	127	10	deadline	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s745_role_process_wait_states.sh	47	26	SECONDS	N40
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s745_role_process_wait_states.sh	53	26	SECONDS	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s745_role_process_wait_states.sh	114	26	SECONDS	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s745_role_process_wait_states.sh	120	1	sleep 0	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s745_role_process_wait_states.sh	124	26	SECONDS	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s750_role_process_wait_fields.sh	48	26	SECONDS	N40
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s750_role_process_wait_fields.sh	54	26	SECONDS	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s838_runner_timing.sh	10	23	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s839_runner_shards.sh	15	24	seconds	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s850_reader_heredoc_pass_linear.sh	33	9	time.monotonic	H01a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s850_reader_heredoc_pass_linear.sh	36	75	timeout=	H01b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s850_reader_heredoc_pass_linear.sh	40	1	elapsed	H01a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s850_reader_heredoc_pass_linear.sh	40	11	time.monotonic	H01a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s850_reader_heredoc_pass_linear.sh	41	15	elapsed	H01a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s856_native_pending_commit.sh	76	1	sleep 1	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s896_check_waits_for_late_validators.sh	18	1	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s896_check_waits_for_late_validators.sh	33	1	sleep 5	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s916_codex_role_launch_integrity_check.sh	182	32	sleep 0	N28
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s916_codex_role_launch_integrity_check.sh	186	65	sleep 0	N41
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/cases/s916_codex_role_launch_integrity_check.sh	194	66	sleep 0	N29
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/backlog-724-cases.py	175	28	timeout=	O873c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/check-differential-854.sh	51	29	sleep 2	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	312	9	deadline	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	312	20	time.monotonic	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	314	16	time.monotonic	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	314	35	deadline	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	316	13	time.sleep	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	666	13	deadline	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	666	24	time.monotonic	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	668	69	time.monotonic	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	668	88	deadline	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	669	17	time.sleep	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	679	31	timeout=	H04b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	792	9	deadline	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	792	20	time.monotonic	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	794	65	time.monotonic	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	794	84	deadline	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	795	13	time.sleep	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	823	84	timeout=	H05a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	829	50	timeout=	H05b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	858	5	deadline	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	858	16	time.monotonic	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	860	12	time.monotonic	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	860	31	deadline	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	862	9	time.sleep	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	875	84	timeout=	H07b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	893	9	deadline	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	893	20	time.monotonic	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	894	74	time.monotonic	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	894	93	deadline	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	895	13	time.sleep	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/codex-594.py	925	50	timeout=	H07e
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/decision-table-415.py	193	62	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/decision-table-415.py	194	96	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/decision-table-415.py	195	96	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/decision-table-415.py	282	101	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/decision-table-415.py	284	151	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	20	56	timeout=	H02c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	34	13	time.monotonic	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	40	54	timeout=	H02a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	44	21	time.monotonic	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	63	7	deadline	H02a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	81	19	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	82	48	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	83	80	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	85	13	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	86	42	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	88	88	elapsed	H02b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	90	14	elapsed	H02a mutant decision, elapsed telemetry
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	93	15	deadline	H02a mutant decision, elapsed telemetry
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-regressions-618.py	93	50	elapsed	H02a mutant decision, elapsed telemetry
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/dispatch-residuals-618.py	27	87	timeout=	H03
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	23	18	SECONDS	O828a/O828b/O828c/O828d/O828e source pins
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	24	1	DEADLINE	O828a/O828b/O828c/O828d/O828e source pins
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	24	36	SECONDS	O828a/O828b/O828c/O828d/O828e source pins
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	29	6	TIMEOUT =	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	30	1	DEADLINE	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	30	21	deadline	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	31	21	deadline	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	32	33	DEADLINE	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	295	9	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	315	5	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	317	5	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	319	7	time.monotonic	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	320	7	time.monotonic	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	323	9	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	325	5	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	331	19	time.monotonic	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	332	64	time.monotonic	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	333	17	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	341	13	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	343	13	time.sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	450	44	DEADLINE	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	450	82	DEADLINE	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	452	36	DEADLINE	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	455	37	timeout=	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	464	80	timeout=	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	488	39	DEADLINE	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	515	18	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	515	38	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	799	83	timeout=	H11d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	895	17	time.monotonic	O828a plus H11e at runner call, elapsed telemetry
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	898	45	time.monotonic	O828a plus H11e at runner call, elapsed telemetry
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	899	52	deadline	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	903	14	DEADLINE	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	903	48	SECONDS	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	904	93	sleep 0	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	906	38	SECONDS	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	923	78	time.sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	960	27	time.monotonic	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	962	78	time.monotonic	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	963	25	time.sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	991	35	deadline	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	992	11	deadline	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	993	37	deadline	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	993	55	DEADLINE	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	993	88	SECONDS	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	994	55	SECONDS	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1001	3	sleep 1	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1007	17	time.monotonic	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1008	76	deadline	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1009	23	DEADLINE	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1010	39	time.monotonic	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1016	17	deadline	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1018	37	deadline	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1018	55	DEADLINE	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1018	89	SECONDS	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1028	17	time.monotonic	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1029	98	timeout=	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1030	9	elapsed	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1030	19	time.monotonic	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1037	34	elapsed	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1044	66	SECONDS	O828e plus H11f at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1122	83	timeout=	O828f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1129	48	seconds	O828f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1226	373	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1226	425	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/epic-651.py	1255	75	timeout=	H11g
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857-gh.py	296	17	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	23	44	DEADLINE	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	23	53	SECONDS	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	24	18	deadline	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	266	27	sleep 3	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	269	30	sleep 0	N13 hold
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	299	42	timeout=	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	304	38	timeout=	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	402	20	seconds	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	403	25	seconds	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	407	9	time.sleep	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	577	61	DEADLINE	N07/N36
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	577	70	SECONDS	N07/N36
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	577	86	timeout=	N07/N36
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	578	44	deadline	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	579	60	deadline	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	590	34	timeout=	N09
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	607	13	time.sleep	N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	623	27	timeout=	N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	631	38	timeout=	N38
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	642	30	timeout=	N14
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	701	96	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	1115	20	deadline	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	1116	45	DEADLINE	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	1116	54	SECONDS	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	1126	64	deadline	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-857.py	1162	27	timeout=	N14
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858-gh.py	183	65	deadline	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858-gh.py	188	9	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	14	63	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	15	36	DEADLINE	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	15	45	SECONDS	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	395	74	deadline	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	478	45	elapsed	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	479	55	elapsed	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	479	86	elapsed	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	492	58	timeout=	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	498	72	timeout=	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	766	27	deadline	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	768	60	DEADLINE	N18/N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	768	69	SECONDS	N18/N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	768	85	timeout=	N18/N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	769	47	deadline	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	770	13	elapsed	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	770	36	deadline	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	770	69	elapsed	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1235	53	timeout=	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1245	67	timeout=	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1264	64	timeout=	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1267	23	timeout=	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1424	18	date check: exit %s, %s	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1678	13	elapsed	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1679	110	elapsed	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1752	27	elapsed	N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1753	46	elapsed	N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	1860	36	timeout=	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2059	58	deadline	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2060	49	DEADLINE	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2060	58	SECONDS	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2063	36	timeout=	N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2065	22	deadline	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2068	17	elapsed	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2068	73	elapsed	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/lme-858.py	2183	103	timeout=	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	77	27	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	136	19	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	139	14	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	139	23	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	139	48	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	403	60	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	403	70	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	403	79	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	403	97	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	624	85	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	734	47	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	781	57	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	787	39	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	787	61	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	787	74	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	787	95	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	788	41	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	788	62	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	788	74	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	843	5	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	853	14	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	853	36	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	854	56	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	862	18	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	862	29	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	1615	68	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2116	53	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2118	26	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2119	27	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2120	27	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2120	86	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2123	48	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2123	133	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2131	18	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2131	46	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2135	43	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2965	43	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	2999	73	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	3074	7	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	3074	17	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	3074	46	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	3188	98	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5367	52	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5367	60	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5367	69	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5367	85	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5497	156	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5510	8	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5511	21	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5511	30	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5511	82	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5511	91	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5512	29	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5513	48	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5513	63	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5513	104	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5525	15	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5525	24	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5527	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5527	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5527	91	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	5529	64	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6087	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6087	69	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6088	25	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6088	66	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6089	28	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6089	69	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6090	25	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6090	66	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6091	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6091	30	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6119	17	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6124	50	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6182	65	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6183	41	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6208	39	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6208	60	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6209	68	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6209	84	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6221	106	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6226	35	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6227	61	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	6242	100	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/merge-risk-646.py	7724	11	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/permission-baseline-cases.py	39	65	timeout=	H15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	74	76	timeout=	H12d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	87	5	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	90	35	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	91	112	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	93	133	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	127	70	time.sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	130	13	time.monotonic	H12b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	136	38	timeout=	H12a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	137	13	elapsed	H12b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	137	23	time.monotonic	H12b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	140	16	elapsed	H12b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	141	75	elapsed	H12b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	152	17	time.sleep	H12c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	257	75	elapsed	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	258	78	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	261	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	261	48	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	263	20	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	265	16	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	265	63	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	265	125	seconds	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	266	35	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/release-663.py	266	61	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	70	19	SECONDS	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	106	35	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	166	35	sleep 0	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	322	3	deadline	N23
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	328	5	sleep 0	N23
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	501	13	seconds	N24/N25
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-process-helpers.sh	509	5	sleep 0	N24/N25
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	27	61	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	30	6	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	48	37	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	50	88	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	69	27	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	71	106	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	230	15	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	235	21	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	240	80	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	240	93	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	242	37	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	242	50	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	245	9	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	245	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	247	56	deadline	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	247	100	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	256	79	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	465	35	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	465	48	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	475	45	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	531	60	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	536	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	538	33	timeout=	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	538	46	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	540	13	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	540	23	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	541	69	deadline	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	541	96	DEADLINE	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	541	106	elapsed	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	543	9	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	543	24	time.monotonic	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	544	67	elapsed	O873a (wall telemetry and CPU/timeout code in owned arms)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	644	15	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	651	86	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	797	15	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	838	42	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	1234	19	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/role-stage-599.py	1238	42	time.monotonic	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/route-child-helpers.sh	540	5	sleep 0	N27
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/scenario-comparison-command-cases.py	113	75	timeout=	H16
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/stage-selection-647.py	88	36	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/stage-selection-647.py	96	34	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/stage-selection-647.py	97	62	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/temporary-panel-645.py	2163	79	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/temporary-panel-645.py	2257	58	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/temporary-panel-645.py	2265	58	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/wip-706-substitutions.json	42	68	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/wip-promotion-706.py	33	12	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/wip-promotion-706.py	33	92	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G1	test/fixtures/wip-promotion-706.py	33	162	deadline	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	6	65	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	70	6	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	71	24	sleep	N03
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	109	11	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	112	57	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	112	111	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	116	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	121	100	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	122	1	sleep	H13b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s144_check_in_pre_commit.sh	127	56	timeout	H13b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	24	67	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	36	24	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	36	51	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	60	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	60	62	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	74	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	86	36	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	96	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	112	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	118	66	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	126	23	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	126	33	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	129	7	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	131	1	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	132	26	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	162	19	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	162	47	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	162	76	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	178	18	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	179	32	sleep	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	185	19	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	188	43	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	205	3	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	207	23	poll	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	222	77	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	223	75	SLEEP	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	239	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	239	62	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	242	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	244	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	246	13	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	256	3	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	257	35	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s149_wait_for_ci.sh	258	38	WAIT_FOR	Excluded — actual 2 s lower-bound oracle and subsequent fake-sleep argv checks without a live upper limit
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s170_repo_check_commit_end_to_end.sh	21	21	timeout	N04
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s170_repo_check_commit_end_to_end.sh	23	61	timeout	N04
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s172_docs_describe_commit_check_split.sh	19	59	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s172_docs_describe_commit_check_split.sh	20	58	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	2	71	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	5	24	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	38	64	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	39	71	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	43	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	46	100	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	49	1	sleep	H14b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	50	125	timeout	H14b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	54	122	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	54	134	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	58	42	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	60	1	sleep	H14d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s173_commit_check_kill_fallback.sh	64	90	timeout	H14d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s174_commit_check_budget_validated.sh	2	102	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s174_commit_check_budget_validated.sh	8	53	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s174_commit_check_budget_validated.sh	32	78	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s219_s222_macos_ci_leg.sh	113	36	watchdog	N02
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s219_s222_macos_ci_leg.sh	127	7	sleep	N02
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s273_collector_v2_counted_hostile.sh	29	42	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s273_collector_v2_counted_hostile.sh	33	45	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s273_collector_v2_counted_hostile.sh	58	42	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s273_collector_v2_counted_hostile.sh	62	83	time.time(	Excluded — elapsed value reported as telemetry without a wall-time verdict
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	42	25	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	57	11	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	58	15	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s314_agent_dispatch_wiring_and_real_input.sh	58	49	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	192	13	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	192	33	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	194	30	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	194	84	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	195	24	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	18	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	50	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	200	78	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s315_behavior_file_and_runner_verdicts.sh	201	38	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s411_bundle_interrupted_refresh.sh	5	75	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s426_bundle_retry_changed_source.sh	2	22	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s472_commit_budget_whole_value.sh	21	48	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	2	20	watchdog	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	2	29	sleep	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	11	21	watchdog	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	11	30	sleep	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	14	21	sleep	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s473_commit_budget_sleep_failure.sh	14	50	timeout	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	2	53	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	14	53	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	20	40	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	21	14	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	22	29	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	24	29	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s474_commit_budget_outcomes.sh	25	29	timeout	N31/N32/N33/N34
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s701_route_claude_child.sh	63	63	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s704_route_proxy_down.sh	7	16	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s704_route_proxy_down.sh	25	38	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s704_route_proxy_down.sh	128	10	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s704_route_proxy_down.sh	270	48	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s704_route_proxy_down.sh	299	107	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	2	39	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	7	37	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	50	24	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	50	69	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	92	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	92	16	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	93	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	93	25	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	94	7	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	99	21	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s711_route_portability.sh	142	10	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s745_role_process_wait_states.sh	120	1	sleep	N26
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s79_broken_symlink_reports_itself.sh	57	24	alarm	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s838_runner_timing.sh	10	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s850_reader_heredoc_pass_linear.sh	10	34	timeout	H01a/H01b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s850_reader_heredoc_pass_linear.sh	36	75	timeout	H01b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	57	15	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	76	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	78	65	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	79	31	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	80	23	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s856_native_pending_commit.sh	81	53	timeout	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s882_lme_timeout_signal.sh	2	41	timeout	N07/N08/N09/N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s882_lme_timeout_signal.sh	8	93	timeout	N07/N08/N09/N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s896_check_waits_for_late_validators.sh	18	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s896_check_waits_for_late_validators.sh	33	1	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s916_codex_role_launch_integrity_check.sh	182	32	sleep	N28
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s916_codex_role_launch_integrity_check.sh	186	65	sleep	N41
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s916_codex_role_launch_integrity_check.sh	194	66	sleep	N29
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	2	65	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	29	29	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	33	33	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	37	83	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	40	31	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	42	51	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/cases/s91_sessionend_push_timeout.sh	43	51	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-698-exact.py	78	65	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-698-exact.py	95	65	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-699-substitutions.json	15	589	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-699-substitutions.json	16	851	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-724-cases.py	175	28	timeout	O873c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/backlog-724-substitutions.json	28	2194	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/baseline/CHANGES.md.snapshot	235	25	poll	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/baseline/LEESMIJ.md	281	46	alarm	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/check-differential-854.sh	51	29	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	206	75	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	316	18	sleep	H06a/H06b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	467	34	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	469	34	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	472	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	603	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	605	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	607	64	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	608	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	668	50	poll	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	669	22	sleep	H04a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	679	19	communicate(	H04b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	679	31	timeout	H04b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	794	46	poll	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	795	18	sleep	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	798	23	poll	O873b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	823	84	timeout	H05a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	829	38	communicate(	H05b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	829	50	timeout	H05b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	862	14	sleep	H07a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	875	84	timeout	H07b
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	892	9	await_file	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	894	55	poll	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	895	18	sleep	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	897	23	poll	H07c/H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	909	9	await_file	H07c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	915	9	await_file	H07d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	925	38	communicate(	H07e
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	925	50	timeout	H07e
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	1136	27	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	1137	87	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/codex-594.py	1139	47	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	4	65	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	11	35	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	22	45	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	28	23	sleep	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	28	33	SLEEP	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	37	30	sleep	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	41	1	SLEEP	N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	42	45	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	43	70	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	44	21	watchdog	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	51	3	timeout	N34 plus injected duration
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	60	38	sleep	N31/N32/N33/N34/N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	61	34	sleep	N31/N32/N33/N34/N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	68	37	sleep	N31/N32/N33/N34/N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/commit-budget.sh	73	68	timeout	N31/N32/N33/N34/N35
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-regressions-618.py	20	56	timeout	H02c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-regressions-618.py	40	54	timeout	H02a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-regressions-618.py	62	39	timeout	H02a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-regressions-618.py	68	59	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-regressions-618.py	87	15	TIMEOUT	H02a timeout diagnostic
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/dispatch-residuals-618.py	27	87	timeout	H03
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	25	20	sleep	O828a/O828b/O828c/O828d/O828e source pins
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	29	36	timeout	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	31	1	WATCHDOG	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	31	48	watchdog	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	32	43	WATCHDOG	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	32	62	watchdog	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	44	16	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	295	14	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	313	52	time.time(	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	315	10	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	317	10	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	323	14	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	325	10	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	329	39	watchdog	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	330	74	poll	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	333	22	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	341	18	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	343	18	sleep	O828d event protocol and injected faults
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	450	92	WATCHDOG	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	451	48	WATCHDOG	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	452	46	WATCHDOG	O828a/O828b/O828d/O828e causes
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	455	37	timeout	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	456	11	timeout	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	464	80	timeout	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	464	88	timeout	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	475	55	timeout	H11a/H11b/H11c/H11e/H11f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	799	83	timeout	H11d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	900	13	watchdog	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	900	73	sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	904	93	sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	923	83	sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	927	23	watchdog	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	929	71	WATCHDOG	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	963	30	sleep	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	968	33	poll	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	980	29	poll	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	982	25	.wait(	O828d plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1001	3	sleep	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1008	49	watchdog	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1009	33	WATCHDOG	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1012	37	watchdog	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1012	58	timeout	O828b plus H11e at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1029	98	timeout	O828c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1043	16	timeout	O828e plus H11f at runner call
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1122	83	timeout	O828f
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/epic-651.py	1255	75	timeout	H11g
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857-gh.py	39	9	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857-gh.py	295	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857-gh.py	296	22	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857-gh.py	296	31	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	265	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	266	27	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	269	30	sleep	N13 hold
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	299	42	timeout	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	304	26	communicate(	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	304	38	timeout	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	304	46	timeout	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	307	26	communicate(	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	308	52	timeout	N05/N06/N14/N30/N36/N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	402	5	wait_for	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	403	11	time.time(	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	404	11	time.time(	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	407	14	sleep	N08/N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	575	24	timeout	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	575	41	sleep	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	576	10	time.time(	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	577	86	timeout	N07/N36
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	579	11	time.time(	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	580	21	timeout	N07
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	581	40	sleep	N08
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	587	18	wait_for	N08
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	590	22	communicate(	N09
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	590	34	timeout	N09
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	593	22	communicate(	N09
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	605	15	time.time(	N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	606	15	time.time(	N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	607	18	sleep	N10
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	619	37	wait_for	N11
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	622	10	time.time(	N12
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	623	27	timeout	N37
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	625	11	time.time(	N12
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	625	75	time.time(	N12
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	631	26	communicate(	N38
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	631	38	timeout	N38
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	634	26	communicate(	N38
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	642	30	timeout	N14
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	674	87	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	1115	41	sleep	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	1120	14	time.time(	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	1126	19	time.time(	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	1126	96	time.time(	N15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-857.py	1162	27	timeout	N14
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-gh.py	39	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-gh.py	181	15	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-gh.py	188	14	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-gh.py	188	23	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	28	29	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	29	3	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	29	32	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	38	13	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	116	12	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	116	54	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	119	17	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	120	18	WAIT_FOR	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	123	1	sleep	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	143	17	poll	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858-prechange/wait-for-ci	168	3	sleep	Excluded — frozen historical product waiter, caller overrides intervals (N20 is the actual fixture cap)
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	62	84	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	395	45	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	413	20	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	413	48	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	413	77	WAIT_FOR	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	492	58	timeout	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	495	10	time.time(	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	498	72	timeout	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	498	80	timeout	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	500	30	time.time(	N16/N17/N39 and elapsed flow to N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	607	86	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	767	34	sleep	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	768	85	timeout	N18/N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	769	77	timeout	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1235	53	timeout	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1236	41	timeout	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1241	10	time.time(	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1245	22	communicate(	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1245	67	timeout	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1245	75	timeout	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1249	22	communicate(	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1251	76	timeout	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1252	98	time.time(	N19/N20 and elapsed flow to N21/N22
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1264	54	poll	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1264	64	timeout	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1266	31	WAIT_FOR	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1266	68	WAIT_FOR	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1266	96	poll	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1267	23	timeout	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1267	31	timeout	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1661	38	poll	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1690	38	poll	N20/N21
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1859	60	WAIT_FOR	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1859	90	WAIT_FOR	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	1860	36	timeout	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2059	71	sleep	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2060	82	timeout	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2063	36	timeout	N39
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2065	80	sleep	N18
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2183	36	WAIT_FOR	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2183	69	WAIT_FOR	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/lme-858.py	2183	103	timeout	N20
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	996	18	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	1696	26	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	1727	7	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	1761	94	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	1763	65	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	2757	70	Retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	2946	59	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	5413	118	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	5491	54	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	5493	59	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	5692	11	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/merge-risk-646.py	6211	36	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/permission-baseline-cases.py	39	65	timeout	H15
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	74	76	timeout	H12d
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	115	15	watchdog	H12a/H12b/H12c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	127	75	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	136	26	communicate(	H12a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	136	38	timeout	H12a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	152	22	sleep	H12c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	152	83	time.time(	H12c
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	168	21	poll	Excluded — untimed sentinel and red cleanup after witness
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	174	21	poll	Excluded — untimed sentinel and red cleanup after witness
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	176	17	.wait(	Excluded — untimed sentinel and red cleanup after witness
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/release-663.py	184	11	communicate(	Excluded — untimed sentinel and red cleanup after witness
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	39	18	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	106	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	166	35	sleep	Excluded — deliberate fault, injected delay, or synthetic watchdog outcome, without another passing-path time bound
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	328	5	sleep	N23
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	502	26	timeout	N24/N25
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-process-helpers.sh	509	5	sleep	N24/N25
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-resources-726.sh	116	63	sleep	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	28	29	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	48	37	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	50	88	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	50	96	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	69	27	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	71	106	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	71	114	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	240	80	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	242	37	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	247	66	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	465	35	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	538	33	timeout	O873a
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	1031	92	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/role-stage-599.py	1033	12	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/route-child-helpers.sh	18	47	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/route-child-helpers.sh	78	12	timeout	Excluded — prose or literal pin, argv, diagnostic, canary, tool name or sentinel, without a separate live timing oracle
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/route-child-helpers.sh	540	5	sleep	N27
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/scenario-comparison-command-cases.py	113	75	timeout	H16
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	46	56	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	62	57	retries	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	177	30	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	473	105	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	517	26	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	518	70	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	520	108	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	748	61	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	752	28	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	787	118	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	788	5	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	789	53	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	789	93	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	790	58	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	805	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	816	54	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	826	44	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	834	103	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	843	101	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	850	99	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1382	109	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1384	65	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1545	57	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1797	42	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1801	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1808	46	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1909	82	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1919	52	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1922	64	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	1924	62	retry	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2163	106	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2164	29	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2164	85	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2172	12	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2173	12	watchdog	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2181	84	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
fbf6eedd1b7fa4ed93bc6fdf023ccc4236bf931c	G2	test/fixtures/temporary-panel-645.py	2182	97	timeout	Excluded — policy/document assertion, copied source/mutant text, or simulated timestamps, with no live fixture timer
```

### Case map

Source `qa-pass1-cases.tsv` (unavailable workspace artifact): 228 records excluding header; SHA-256 `45a6edf92c5c6c88d2e0a5a3ab5bc5b4ad96eb2eef8e51486fec6fae29a70c7e`.

```tsv
row	scenario	scenario_line_at_I	exact_filter	substring_matches
H01a	S850	16642	s850_reader_heredoc_pass_linear	1
H01b	S850	16642	s850_reader_heredoc_pass_linear	1
H02a	S509	8523	s509_agent_dispatch_review_regressions	1
H02b	S509	8523	s509_agent_dispatch_review_regressions	1
H02c	S509	8523	s509_agent_dispatch_review_regressions	1
H03	S505	6504	s505_dispatch_prefix	1
H03	S506	6511	s506_dispatch_sha	1
H03	S507	6518	s507_dispatch_pr	1
H03	S508	8516	s508_dispatch_wrapper	1
H04a	S431	8626	s431_bundle_writer_serialization	1
H04b	S431	8626	s431_bundle_writer_serialization	1
H05a	S441	8669	s441_adoption_invalid_lock	1
H05a	S442	8676	s442_adoption_stale_lock	1
H05a	S443	8683	s443_adoption_unrelated_lock	1
H05b	S441	8669	s441_adoption_invalid_lock	1
H05b	S442	8676	s442_adoption_stale_lock	1
H05b	S443	8683	s443_adoption_unrelated_lock	1
H06a	S431	8626	s431_bundle_writer_serialization	1
H06b	S441	8669	s441_adoption_invalid_lock	1
H06b	S442	8676	s442_adoption_stale_lock	1
H06b	S443	8683	s443_adoption_unrelated_lock	1
H07a	S444	8690	s444_adoption_descendant_lock	1
H07b	S444	8690	s444_adoption_descendant_lock	1
H07c	S444	8690	s444_adoption_descendant_lock	1
H07d	S444	8690	s444_adoption_descendant_lock	1
H07e	S444	8690	s444_adoption_descendant_lock	1
H11a	S550	9145	s550_record_sources	1
H11a	S551	9151	s551_all_waived	1
H11a	S552	9157	s552_universal_stages	1
H11a	S553	9163	s553_ledger_forgery	1
H11a	S554	9169	s554_release_review	1
H11a	S555	9175	s555_disposition	1
H11a	S556	9181	s556_epic_fields	1
H11a	S557	9187	s557_membership_sets	1
H11a	S558	9193	s558_release_pr_membership	1
H11a	S559	9199	s559_child_state	1
H11a	S560	9205	s560_multiple_closing_prs	1
H11a	S561	9211	s561_late_empty_membership	1
H11a	S562	9217	s562_waiver_validation	1
H11a	S563	9223	s563_standing_classes	1
H11a	S564	9229	s564_single_session	1
H11a	S566	9241	s566_multi_closes	1
H11a	S567	9247	s567_recognition	1
H11a	S572	9277	s572_malformed_transport	1
H11a	S573	9283	s573_snapshot_changes	1
H11a	S574	9289	s574_transactional_failure	1
H11a	S578	9313	s578_hook_controls	1
H11a	S579	9321	s579_release_review	1
H11a	S580	9327	s580_release_review	1
H11a	S581	9333	s581_release_review	1
H11b	S549	9139	s549_normalized_608	1
H11b	S568	9253	s568_pagination	1
H11b	S569	9259	s569_exact_caps	1
H11c	S565	9235	s565_legacy_bytes	1
H11c	S582	9339	s582_release_review	1
H11d	S565	9235	s565_legacy_bytes	1
H11d	S582	9339	s582_release_review	1
H11e	S570	9265	s570_timeouts	1
H11f	S571	9271	s571_endpoint_failures	1
H11g	S578	9313	s578_hook_controls	1
H12a	S583	9345	s583_release_review	1
H12a	S584	9351	s584_release_review	1
H12b	S583	9345	s583_release_review	1
H12b	S584	9351	s584_release_review	1
H12c	S583	9345	s583_release_review	1
H12c	S584	9351	s584_release_review	1
H12d	S588	9369	s588_release_review	1
H13a	S144	1741	s144_check_in_pre_commit	1
H13b	S144	1741	s144_check_in_pre_commit	1
H14a	S173	2459	s173_commit_check_kill_fallback	1
H14b	S173	2459	s173_commit_check_kill_fallback	1
H14c	S173	2459	s173_commit_check_kill_fallback	1
H14d	S173	2459	s173_commit_check_kill_fallback	1
H15	S490	8968	s490_permission_baseline_covering_assumed_header	1
H15	S491	8974	s491_permission_baseline_reject_verified_header	1
H15	S492	8980	s492_permission_baseline_offline_flag_inventory	1
H15	S493	8986	s493_permission_baseline_mark_flag_falsifiers	1
H16	S468	8830	s468_scenario_comparison_command	1
N01	S313	6525	s313_agent_dispatch_fails_open	1
N02	S219	3338	s219_s222_macos_ci_leg	1
N03	S144	1741	s144_check_in_pre_commit	1
N04	S170	2423	s170_repo_check_commit_end_to_end	1
N05	S875	16769	s875_lme_merge_tree	1
N05	S876	16776	s876_lme_merge_refusals	1
N05	S877	16783	s877_lme_usage	1
N05	S878	16790	s878_lme_environment	1
N05	S879	16797	s879_lme_identity_failure	1
N05	S880	16804	s880_lme_tree_integrity	1
N05	S881	16811	s881_lme_incomplete_suite	1
N05	S884	16832	s884_lme_test_jobs	1
N05	S885	16839	s885_lme_record	1
N05	S886	16846	s886_lme_runner_blob	1
N05	S888	16860	s888_lme_publication_faults	1
N05	S889	16867	s889_lme_limit_text	1
N05	S936	17098	s936_lme_run_pr_origin	1
N05	S937	17105	s937_lme_run_commit_accounts	1
N05	S938	17112	s938_lme_run_commit_scope	1
N05	S940	17126	s940_lme_run_check_order	1
N06	S887	16853	s887_lme_log_chain	1
N06	S939	17119	s939_lme_run_commit_list	1
N07	S882	16818	s882_lme_timeout_signal	1
N08	S882	16818	s882_lme_timeout_signal	1
N09	S882	16818	s882_lme_timeout_signal	1
N10	S882	16818	s882_lme_timeout_signal	1
N11	S883	16825	s883_lme_lock	1
N12	S883	16825	s883_lme_lock	1
N13	S883	16825	s883_lme_lock	1
N14	S883	16825	s883_lme_lock	1
N14	S940	17126	s940_lme_run_check_order	1
N15	S939	17119	s939_lme_run_commit_list	1
N16	S920	16981	s920_lmv_interface	1
N16	S921	16988	s921_lmv_capacity_cover	1
N16	S922	16995	s922_lmv_never_covered	1
N16	S923	17002	s923_lmv_unknown_blocks	1
N16	S924	17009	s924_lmv_field_mutations	1
N16	S925	17016	s925_lmv_log_chain	1
N16	S926	17023	s926_lmv_selection	1
N16	S927	17030	s927_lmv_switch	1
N16	S928	17038	s928_lmv_guard_agree	1
N16	S931	17059	s931_lmv_stages	1
N16	S941	17133	s941_lmv_not_runnable	1
N16	S942	17140	s942_lmv_not_runnable_reads	1
N17	S925	17016	s925_lmv_log_chain	1
N17	S926	17023	s926_lmv_selection	1
N17	S931	17059	s931_lmv_stages	1
N18	S923	17002	s923_lmv_unknown_blocks	1
N18	S942	17140	s942_lmv_not_runnable_reads	1
N19	S928	17038	s928_lmv_guard_agree	1
N19	S929	17045	s929_lmv_merge_recheck	1
N19	S933	17073	s933_lmv_other_repos	1
N19	S943	17147	s943_lmv_not_runnable_callers	1
N19	S944	17154	s944_lmv_waiter_insteadof	1
N20	S930	17052	s930_lmv_waiter	1
N20	S933	17073	s933_lmv_other_repos	1
N20	S943	17147	s943_lmv_not_runnable_callers	1
N20	S944	17154	s944_lmv_waiter_insteadof	1
N21	S930	17052	s930_lmv_waiter	1
N22	S930	17052	s930_lmv_waiter	1
N23	S743	14159	s743_role_process_launch	1
N23	S744	14170	s744_role_process_brief_check	1
N23	S745	14181	s745_role_process_wait_states	1
N23	S746	14191	s746_role_process_resume	1
N23	S747	14203	s747_role_process_post	1
N23	S748	14215	s748_role_process_profile	1
N23	S749	14227	s749_role_process_codex_inputs	1
N23	S750	14237	s750_role_process_wait_fields	1
N23	S752	14258	s752_role_process_docs	1
N23	S753	14269	s753_role_process_marker_block	1
N23	S946	14280	s946_role_process_codex_launch_clone	1
N23	S947	14291	s947_role_process_codex_fetch_out	1
N23	S948	14301	s948_role_process_codex_drift	1
N23	S949	14311	s949_role_process_codex_never_resumed	1
N23	S950	14321	s950_role_process_codex_reviewer_tree	1
N24	S743	14159	s743_role_process_launch	1
N24	S745	14181	s745_role_process_wait_states	1
N24	S746	14191	s746_role_process_resume	1
N24	S747	14203	s747_role_process_post	1
N24	S748	14215	s748_role_process_profile	1
N24	S749	14227	s749_role_process_codex_inputs	1
N24	S750	14237	s750_role_process_wait_fields	1
N24	S752	14258	s752_role_process_docs	1
N24	S753	14269	s753_role_process_marker_block	1
N24	S949	14311	s949_role_process_codex_never_resumed	1
N25	S743	14159	s743_role_process_launch	1
N25	S745	14181	s745_role_process_wait_states	1
N25	S746	14191	s746_role_process_resume	1
N25	S747	14203	s747_role_process_post	1
N25	S749	14227	s749_role_process_codex_inputs	1
N25	S750	14237	s750_role_process_wait_fields	1
N25	S752	14258	s752_role_process_docs	1
N25	S753	14269	s753_role_process_marker_block	1
N25	S946	14280	s946_role_process_codex_launch_clone	1
N25	S949	14311	s949_role_process_codex_never_resumed	1
N26	S745	14181	s745_role_process_wait_states	1
N26	S750	14237	s750_role_process_wait_fields	1
N27	S704	12856	s704_route_proxy_down	1
N28	S916	16939	s916_codex_role_launch_integrity_check	1
N29	S916	16939	s916_codex_role_launch_integrity_check	1
N30	S920	16981	s920_lmv_interface	1
N30	S921	16988	s921_lmv_capacity_cover	1
N30	S922	16995	s922_lmv_never_covered	1
N30	S923	17002	s923_lmv_unknown_blocks	1
N30	S924	17009	s924_lmv_field_mutations	1
N30	S925	17016	s925_lmv_log_chain	1
N30	S926	17023	s926_lmv_selection	1
N30	S927	17030	s927_lmv_switch	1
N30	S928	17038	s928_lmv_guard_agree	1
N30	S929	17045	s929_lmv_merge_recheck	1
N30	S930	17052	s930_lmv_waiter	1
N30	S931	17059	s931_lmv_stages	1
N30	S933	17073	s933_lmv_other_repos	1
N30	S941	17133	s941_lmv_not_runnable	1
N30	S942	17140	s942_lmv_not_runnable_reads	1
N30	S943	17147	s943_lmv_not_runnable_callers	1
N30	S944	17154	s944_lmv_waiter_insteadof	1
N31	S474	8878	s474_commit_budget_outcomes	1
N32	S474	8878	s474_commit_budget_outcomes	1
N33	S474	8878	s474_commit_budget_outcomes	1
N34	S474	8878	s474_commit_budget_outcomes	1
N35	S473	8871	s473_commit_budget_sleep_failure	1
N36	S882	16818	s882_lme_timeout_signal	1
N37	S883	16825	s883_lme_lock	1
N38	S883	16825	s883_lme_lock	1
N39	S923	17002	s923_lmv_unknown_blocks	1
N39	S942	17140	s942_lmv_not_runnable_reads	1
N40	S745	14181	s745_role_process_wait_states	1
N40	S750	14237	s750_role_process_wait_fields	1
N41	S916	16939	s916_codex_role_launch_integrity_check	1
O873a	S412	8459	s412_role_stage_dispatch	1
O873b	S441	8669	s441_adoption_invalid_lock	1
O873b	S442	8676	s442_adoption_stale_lock	1
O873b	S443	8683	s443_adoption_unrelated_lock	1
O873c	S726	13070	s726_backlog_relations	1
O873c	S727	13078	s727_backlog_ordering	1
O873c	S728	13086	s728_backlog_read_only_report	1
O873c	S729	13094	s729_backlog_incomplete_reads	1
O873c	S730	13102	s730_backlog_verified_closure	1
O873c	S731	13110	s731_backlog_sdg_scope	1
O873c	S860	16693	s860_backlog_orphans	1
O873c	S861	16700	s861_backlog_holding_cap	1
O873c	S862	16707	s862_backlog_archiving	1
O873c	S863	16714	s863_backlog_tag_faults	1
O828a	S570	9265	s570_timeouts	1
O828b	S570	9265	s570_timeouts	1
O828c	S570	9265	s570_timeouts	1
O828d	S570	9265	s570_timeouts	1
O828e	S571	9271	s571_endpoint_failures	1
O828f	S571	9271	s571_endpoint_failures	1
```
