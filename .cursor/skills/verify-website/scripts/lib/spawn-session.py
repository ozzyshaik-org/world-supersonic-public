#!/usr/bin/env python3
"""Start a command in its own session and print the leader pid.

Usage: spawn-session.py LOG_PATH CWD COMMAND...
The leader's process group and session id equal the printed pid.
"""
import os
import sys

if len(sys.argv) < 4:
    sys.stderr.write("usage: spawn-session.py LOG_PATH CWD COMMAND...\n")
    raise SystemExit(2)

log_path, cwd = sys.argv[1], sys.argv[2]
command = sys.argv[3:]
pid = os.fork()
if pid == 0:
    os.setsid()
    log_fd = os.open(log_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644)
    os.dup2(log_fd, 1)
    os.dup2(log_fd, 2)
    os.close(log_fd)
    null_fd = os.open("/dev/null", os.O_RDONLY)
    os.dup2(null_fd, 0)
    os.close(null_fd)
    os.chdir(cwd)
    os.execvp(command[0], command)
    raise SystemExit(127)
print(pid)
