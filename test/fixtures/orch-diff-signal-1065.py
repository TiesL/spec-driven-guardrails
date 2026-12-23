"""#1065 S1108 seam (test code only): run a command, wait until the model call it makes has recorded its pid,
send one signal to the command, and report how it ended.

    orch-diff-signal-1065.py SIGNAL PIDFILE RESULT -- COMMAND...

RESULT receives one line, `state=<running|exited-early|timeout> rc=<return code|hung>`:
  running       the pid file appeared while the command was alive, and the signal was sent
  exited-early  the command ended before it made a model call (the case is then not a signal case)
  timeout       the pid file never appeared within 30 seconds
  rc            the command's return code (negative: killed by that signal); `hung` when it was still alive
                20 seconds after the signal and had to be killed
The recorded model-call process is killed at the end when it is still alive (a command killed by SIGTERM does not
wait for it). The command's own output is discarded.
"""
import os
import signal
import subprocess
import sys
import time

sys.dont_write_bytecode = True


def main(argv):
    sig_name, pidfile, result = argv[0], argv[1], argv[2]
    command = argv[4:]
    sig = getattr(signal, sig_name)
    proc = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL)
    state = 'timeout'
    deadline = time.time() + 30
    while time.time() < deadline:
        if os.path.exists(pidfile) and os.path.getsize(pidfile) > 0:
            state = 'running'
            break
        if proc.poll() is not None:
            state = 'exited-early'
            break
        time.sleep(0.05)
    if state == 'running':
        proc.send_signal(sig)
    try:
        rc = proc.wait(timeout=20)
    except subprocess.TimeoutExpired:
        proc.kill()
        proc.wait()
        rc = 'hung'
    try:
        with open(pidfile) as f:
            os.kill(int(f.read().strip()), signal.SIGKILL)
    except (OSError, ValueError):
        pass
    with open(result, 'w') as f:
        f.write('state=%s rc=%s\n' % (state, rc))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
