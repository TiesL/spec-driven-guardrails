#!/usr/bin/env python3
"""Process-group driver for S1336 (#1160 AC8; A143 E3): the two platform properties the design rests on, and the
copied test runner stopped by a signal. One line per problem on stdout; notes go to stderr; exit 0.

    python3 -I test/fixtures/run1160_drive.py pins <workdir>
    python3 -I test/fixtures/run1160_drive.py stop <arm> <harness> <base> <records> <bin>

Every process it signals is one it started, addressed by its own process group or pid, never by name.
"""

import glob
import os
import signal
import subprocess
import sys
import time


def problem(message):
    print(message, flush=True)


def note(message):
    sys.stderr.write("    note: %s\n" % message)


def default_signals():
    # A signal ignored by whoever started the suite would stay ignored in every child, and bash cannot reset it.
    for number in (signal.SIGINT, signal.SIGQUIT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, signal.SIG_DFL)


def wait_until(check, seconds, step=0.05):
    end = time.monotonic() + seconds
    while True:
        if check():
            return True
        if time.monotonic() >= end:
            return False
        time.sleep(step)


def read(path):
    try:
        with open(path) as stream:
            return stream.read().strip()
    except OSError:
        return ""


def lines(path):
    return [x for x in read(path).split("\n") if x]


def group_empty(group):
    try:
        os.killpg(group, 0)
    except ProcessLookupError:
        return True
    except PermissionError:
        return False
    return False


def kill_group(group):
    try:
        os.killpg(group, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass


def alive(pid):
    state = subprocess.run(["ps", "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE).stdout.decode().strip()
    return bool(state) and not state.startswith("Z")


# ---------------------------------------------------------------- the two platform properties

GROUP_PROBE = r'''dir="$1"
mkfifo "$dir/alive" || exit 1
exec 8<>"$dir/alive"
[ "$2" = on ] && set -m
{ trap '' INT TERM HUP; cat; echo ran > "$dir/watcher-ran"; } <"$dir/alive" 8>&- >/dev/null 2>&1 &
watcher=$!
[ "$2" = on ] && set +m
ps -o pgid= -p "$watcher" | tr -d ' ' > "$dir/watcher-pgid"
ps -o pgid= -p "$$" | tr -d ' ' > "$dir/script-pgid"
: > "$dir/ready"
sleep 30
'''

EXIT_PROBE = r'''dir="$1"
trap 'echo ran > "$dir/exit-trap"' EXIT
: > "$dir/ready"
if [ "$2" = pipeline ]; then sleep 30 | cat; else sleep 30; fi
echo continued > "$dir/continued"
'''


def bashes():
    found = {}
    candidates = ["/bin/bash", "/opt/homebrew/bin/bash", "/usr/local/bin/bash"]
    for path in candidates + sorted(glob.glob("/opt/homebrew/Cellar/bash/*/bin/bash")):
        if os.access(path, os.X_OK):
            found.setdefault(os.path.realpath(path), path)
    return list(found.values())


def start_probe(bash, text, directory, argument):
    os.makedirs(directory)
    script = os.path.join(directory, "probe.sh")
    with open(script, "w") as stream:
        stream.write(text)
    log = open(os.path.join(directory, "log"), "w")
    process = subprocess.Popen([bash, script, directory, argument], stdin=subprocess.DEVNULL, stdout=log,
                               stderr=log, start_new_session=True, preexec_fn=default_signals)
    log.close()
    return process


def pin_group(bash, label, work, job_control):
    """With set -m the background function survives a KILL of the script's group and sees end of file; without it
    (the control: the KILL reaches it) it does not."""
    directory = os.path.join(work, "group-%s-%s" % (label, job_control))
    at = lambda name: os.path.join(directory, name)
    what = "pin set -m (%s, job control %s)" % (label, job_control)
    process = start_probe(bash, GROUP_PROBE, directory, job_control)
    watcher_group = ""
    try:
        if not wait_until(lambda: os.path.exists(at("ready")), 20):
            problem("%s: the probe never became ready: %s" % (what, read(at("log"))))
            return
        script_group, watcher_group = read(at("script-pgid")), read(at("watcher-pgid"))
        if script_group != str(process.pid) or not watcher_group:
            problem("%s: the groups were not read (script %r, function %r)" % (what, script_group, watcher_group))
            return
        if os.path.exists(at("watcher-ran")):
            problem("%s: the background function ran before the signal, so it was not waiting" % what)
            return
        os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=10)
        survived = wait_until(lambda: os.path.exists(at("watcher-ran")), 10 if job_control == "on" else 3)
        if job_control == "on" and (watcher_group == script_group or not survived):
            problem("DESIGN CONFLICT %s: the background function has group %s, the script %s, and after KILL of the "
                    "script's group it %s" % (what, watcher_group, script_group, "ran" if survived else "did not run"))
        if job_control == "off" and (watcher_group != script_group or survived):
            problem("%s: control: without set -m the function has group %s, the script %s, and it %s the KILL, so "
                    "the arm above shows nothing" % (what, watcher_group, script_group,
                                                     "survived" if survived else "did not survive"))
    finally:
        kill_group(process.pid)
        process.wait()
        if watcher_group and watcher_group != str(process.pid) and not os.path.exists(at("watcher-ran")):
            kill_group(int(watcher_group))


def pin_exit(bash, label, work, shape, number):
    """The EXIT trap runs when a signal reaches the shell's process group, and the script does not go on."""
    name = signal.Signals(number).name
    directory = os.path.join(work, "exit-%s-%s-%s" % (label, shape, name))
    at = lambda item: os.path.join(directory, item)
    what = "pin EXIT trap (%s, foreground %s, %s)" % (label, shape, name)
    process = start_probe(bash, EXIT_PROBE, directory, shape)
    try:
        if not wait_until(lambda: os.path.exists(at("ready")), 20):
            problem("%s: the probe never became ready: %s" % (what, read(at("log"))))
            return
        time.sleep(0.5)
        os.killpg(process.pid, number)
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            problem("DESIGN CONFLICT %s: the script had not ended 10 s after the signal" % what)
            return
        if not os.path.exists(at("exit-trap")) or os.path.exists(at("continued")):
            problem("DESIGN CONFLICT %s: EXIT trap ran: %s; the script went on: %s; status %s"
                    % (what, os.path.exists(at("exit-trap")), os.path.exists(at("continued")), process.returncode))
    finally:
        kill_group(process.pid)
        process.wait()


def pins(work):
    newer = []
    for index, bash in enumerate(bashes()):
        version = subprocess.run([bash, "-c", 'printf %s "$BASH_VERSION"'], stdout=subprocess.PIPE).stdout.decode()
        label = "%s %s" % (bash, version)
        note("pinning on %s" % label)
        if not version.startswith(("3.", "4.")):
            newer.append(bash)
        short = "b%d" % index
        for job_control in ("on", "off"):
            pin_group(bash, short, work, job_control)
        for shape in ("command", "pipeline"):
            for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
                pin_exit(bash, short, work, shape, number)
    note("bash 5 or later: %s" % (", ".join(newer) if newer else "none installed at the paths looked at"))


# ---------------------------------------------------------------- the copied runner, stopped

CASE = r'''#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$R1160_H/probe.sh"
probe_make LABEL
BEFORE
echo "$$" > "$R1160_REC/LABEL.pid"
: > "$R1160_REC/LABEL.ready"
i=0
while [ ! -e "$R1160_REC/release" ] && [ "$i" -lt 900 ]; do sleep 0.2; i=$((i + 1)); done
exit 0
'''

NO_TRAP = ("a_notrap", "")
OWN_TRAP = ("b_owntrap", "trap sandbox_destroy EXIT")
IGNORES_TERM = ("a_ignore", "trap '' TERM")

ARMS = {
    "int": (signal.SIGINT, (NO_TRAP, OWN_TRAP)),
    "term": (signal.SIGTERM, (NO_TRAP, OWN_TRAP)),
    "hup": (signal.SIGHUP, (NO_TRAP, OWN_TRAP)),
    "kill": (signal.SIGKILL, (NO_TRAP, OWN_TRAP)),
    "ignore": (signal.SIGTERM, (IGNORES_TERM, OWN_TRAP)),
    "alone-term": (signal.SIGTERM, (NO_TRAP,)),
    "alone-hup": (signal.SIGHUP, (NO_TRAP,)),
}


def stop(arm, harness, base, records, bin_dir):
    number, cases = ARMS[arm]
    labels = [label for label, _before in cases]
    at = lambda name: os.path.join(records, name)
    for label, before in cases:
        with open(os.path.join(harness, "test", "cases", label + ".sh"), "w") as stream:
            stream.write(CASE.replace("LABEL", label).replace("BEFORE", before))
    env = dict(os.environ)
    for name in ("TEST_KEEP_SANDBOX", "MRR_KEEP", "TEST_SHARD", "TEST_TMP_BASE"):
        env.pop(name, None)
    env.update(TMPDIR=base, PATH=bin_dir + os.pathsep + env["PATH"], R1160_H=harness, R1160_REC=records,
               R1160_GIVEN=base, TEST_JOBS="2")
    output = open(at("run.out"), "w")
    process = subprocess.Popen(["/bin/bash", os.path.join(harness, "test", "run.sh")], env=env,
                               stdin=subprocess.DEVNULL, stdout=output, stderr=output, start_new_session=True,
                               preexec_fn=default_signals)
    output.close()
    group = process.pid
    try:
        if not wait_until(lambda: all(os.path.exists(at(x + ".ready")) for x in labels), 60):
            problem("fixture: the probe cases never became ready; the runner printed: %s" % read(at("run.out"))[-800:])
            return
        made = []
        for label in labels:
            made += lines(at(label + ".paths")) + lines(at(label + ".sandbox"))
        missing = [x for x in made if not os.path.exists(x)]
        if missing or len(made) < 4 * len(labels):  # per case: HOME, a file, a directory, a sandbox (and TMPDIR)
            problem("fixture: not everything the cases made is there at the signal (noted %d, missing %s)"
                    % (len(made), missing[:4]))
            return
        run_dirs = [x for x in os.listdir(base) if x.startswith("sdg-test.")]
        holder = os.path.realpath(os.path.join(base, run_dirs[0])) + os.sep if len(run_dirs) == 1 else None
        outside = [x for x in made if holder is None or not os.path.realpath(x).startswith(holder)]
        if outside:
            problem("the files of the run do not all lie in one sdg-test.* directory of TMPDIR (found %s; %d of %d "
                    "noted paths outside, the first %s)" % (run_dirs or "none", len(outside), len(made), outside[0]))

        if arm.startswith("alone"):
            case_pid = int(read(at(labels[0] + ".pid")))
            os.kill(process.pid, number)
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                problem("the runner had not ended 10 s after %s to it alone" % number.name)
            else:
                if not alive(case_pid):
                    problem("fixture: the case had ended, so the runner was not stopped during it")
            open(at("release"), "w").close()
        elif arm == "ignore":
            os.killpg(group, number)
            time.sleep(5)
            if not alive(int(read(at("a_ignore.pid")))):
                problem("fixture: the case that ignores TERM ended on TERM")
            os.killpg(group, signal.SIGKILL)
        else:
            os.killpg(group, number)

        try:
            process.wait(timeout=60)
        except subprocess.TimeoutExpired:
            problem("the runner had not ended 60 s after the signal")
            return
        if not wait_until(lambda: group_empty(group), 60, 0.2):
            problem("processes of the run's group were still there 60 s after the signal")
            return
        # AC8: within 60 seconds after those processes exit.
        wait_until(lambda: not any(os.path.exists(x) for x in made) and not os.listdir(base), 60, 0.5)
        left = [x for x in made if os.path.exists(x)]
        if left:
            problem("60 s after its processes exited, %d of %d paths of the run are still there, the first %s"
                    % (len(left), len(made), left[0]))
        rest = sorted(os.listdir(base))
        if rest:
            problem("TMPDIR is not empty after the stop: %s" % rest[:6])
    finally:
        if not group_empty(group):
            kill_group(group)
        process.wait()


def main(argv):
    if len(argv) == 3 and argv[1] == "pins":
        pins(argv[2])
        return 0
    if len(argv) == 7 and argv[1] == "stop" and argv[2] in ARMS:
        stop(*argv[2:])
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
