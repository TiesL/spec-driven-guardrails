# Balancing the macOS shards

The hosted macOS suite runs as three shards. `test/run.sh` assigns the cases that have a row in
`test/macos-case-times.tsv` heaviest first to the least loaded shard, and deals the others out round robin.
The goal is to measure every run and never optimize automatically (#885, A150).

## What each run gives

Each shard job of `CI macOS` keeps its timing file as the artifact `macos-timings-shard-<0|1|2>` for 30 days,
also when the suite fails. After the run, the workflow `CI macOS shard report` reads the three files. Its run
name gives the event, branch and run id of the `CI macOS` run it reports on. Its job summary holds the figures
per shard and the 75 slowest cases. For a complete run it also offers the artifact `macos-case-times-candidate`,
a weights file from that one run.

A drift warning means that the largest shard CPU sum is more than 1.25 times the mean of the three. It shows on
the report run only, not on the pull request or on the `CI macOS` run. No result of the report fails anything.
With a missing, incomplete or unreadable shard, the report gives no verdict and no candidate.

## When to rebalance

- Rebalance by hand only when the drift warning fired on two `main` runs in a row.
- Take the median CPU time per case over the last three complete `main` runs. The candidate of one run is not a
  source for a rebalance.
- Change `test/macos-case-times.tsv` in a reviewed pull request. No CI job writes the file.

## How to rebalance

List the `main` runs, then download the timing files of the last three complete ones, each into its own
directory:

    gh run list --workflow macos.yml --branch main --event push --limit 10
    gh run download <id> --pattern 'macos-timings-shard-*' --dir <dir>/<id>

Write the weights file from the three directories:

    test/shard-report.sh weights test/macos-case-times.tsv <dir>/<id1> <dir>/<id2> <dir>/<id3>

The command refuses a run that is not complete, and the same run given twice, and then leaves the file as it
was. A case's weight is the median of the values the three runs have for it.

The pull request's own `CI macOS` run runs every case in the new assignment. All three shards must be green,
and its report shows the new balance. A case that fails only there has a `test` defect (a wall-clock bound,
A89), and the refresh waits for its fix. One green run is not proof that none is left.

## The report on your own computer

    test/shard-report.sh report <timings-dir> <out-dir>

It reads only the files in `<timings-dir>`, without network access, and writes `<out-dir>/summary.md`. To time
a local run, set `TEST_TIMINGS_OUT` to a file name when you start `test/run.sh`.
