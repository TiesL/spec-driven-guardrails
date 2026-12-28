#!/usr/bin/env python3
"""Starts SkillSpector and ends it at the first network attempt (A152, #1171).

    launch.py --control
    launch.py scan <directory> --no-llm --format json

trial.py calls this inside a network namespace without a usable interface, which
is what blocks the network. The audit hook here makes an attempt visible: it
writes one fixed line with the event's name and ends the process with exit 97,
so the tool cannot catch it and carry on. Calls made by compiled code are
blocked too, but raise no event.
"""

import errno
import os
import runpy
import socket
import sys

ATTEMPT_EXIT = 97
# Reserved for documentation (RFC 5737), so nobody is contacted.
CONTROL_ADDRESS = ("192.0.2.1", 443)
LOOKUPS_AND_PROGRAMS = frozenset((
    "socket.getaddrinfo", "socket.gethostbyname", "socket.gethostbyaddr",
    "socket.getnameinfo", "subprocess.Popen", "os.system", "os.exec",
    "os.posix_spawn", "pty.spawn"))
# These carry (socket, address).
TRANSFERS = frozenset(("socket.connect", "socket.sendto", "socket.sendmsg"))


def install_hook():
    # Bound here, so that the tool cannot replace them in the os module.
    write, leave = os.write, os._exit

    def hook(event, args):
        if event in TRANSFERS:
            # Text is a local socket; None is a socket that connected earlier.
            if args[1] is None or isinstance(args[1], (str, bytes)):
                return
        elif event not in LOOKUPS_AND_PROGRAMS:
            return
        try:
            write(2, ("\nskillspector-launch: network attempt event=%s\n"
                      % event).encode())
        finally:
            leave(ATTEMPT_EXIT)

    sys.addaudithook(hook)


def connect():
    with socket.socket() as probe:
        probe.settimeout(5)
        probe.connect(CONTROL_ADDRESS)


def has_no_new_privs():
    try:
        with open("/proc/self/status", encoding="utf-8") as status:
            return any(line.split() == ["NoNewPrivs:", "1"] for line in status)
    except OSError:
        return False


def control():
    """Passes only as the word `closed` together with exit 97."""
    if not has_no_new_privs():
        return "control: no_new_privs is not on"
    try:
        connect()
    except OSError as error:
        if error.errno != errno.ENETUNREACH:
            return "control: not unreachable but %s" % type(error).__name__
    else:
        return "control: the connection was made"
    print("closed", flush=True)
    install_hook()
    try:
        connect()
    except OSError:
        pass
    return "control: the hook did not stop the connection"


def main():
    if sys.argv[1:] == ["--control"]:
        sys.exit(control())
    install_hook()
    runpy.run_module("skillspector.cli", run_name="__main__", alter_sys=True)


if __name__ == "__main__":
    main()
