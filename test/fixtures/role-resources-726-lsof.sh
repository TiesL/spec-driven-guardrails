#!/usr/bin/env bash
# #726 fake lsof. RR_LSOF_MODE: other (only unrelated cwds), hit (also $RR_LSOF_HIT), fail (no output, exit 2),
# partial (#787: prints a listing, then exits 1 as lsof does on a permission error).
# Real lsof -a -d cwd -Fn lists every process; so does this one.
echo "$*" >> "$RR726_FIXTURE/lsof-calls.txt"
case "${RR_LSOF_MODE:-other}" in
  fail) echo "lsof: fixture failure" >&2; exit 2 ;;
  partial) printf 'p1\nfcwd\nn/\n'; echo "lsof: WARNING: can't stat() fixture file system" >&2; exit 1 ;;
esac
printf 'p1\nfcwd\nn/\n'
[ -n "${RR_LSOF_DECOY:-}" ] && printf 'p2\nfcwd\nn%s\n' "$RR_LSOF_DECOY"
[ "${RR_LSOF_MODE:-other}" = hit ] && printf 'p4242\nfcwd\nn%s\n' "$RR_LSOF_HIT"
exit 0
