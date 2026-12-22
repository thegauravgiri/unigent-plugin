#!/usr/bin/env python3
"""Run a command with a time limit (stdlib only; macOS has no `timeout`).

  limit.py <seconds> <command> [args...]    exit code of the command, 124 when the limit passed

The whole process group is killed, so a helper the command started (ssh, git-remote-https) cannot keep it, or a
caller reading its output, waiting. As a module: run(args, seconds, **popen) -> (exit code or None, stdout).
"""
import os
import signal
import subprocess
import sys


def run(args, seconds, **popen):
    group = os.name == "posix"
    p = subprocess.Popen(args, start_new_session=group, **popen)
    try:
        out, _ = p.communicate(timeout=seconds)
        return p.returncode, out
    except subprocess.TimeoutExpired:
        if group:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except OSError:
                pass
        else:  # Windows: taskkill takes the child processes with it
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(p.pid)], capture_output=True)
        p.kill()
        try:
            p.communicate(timeout=2)
        except subprocess.TimeoutExpired:
            pass
        return None, ""


if __name__ == "__main__":
    code, _ = run(sys.argv[2:], float(sys.argv[1]), stdin=subprocess.DEVNULL)
    sys.exit(124 if code is None else code)
