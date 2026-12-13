#!/usr/bin/env python3
"""notify.py <title> <message>: a desktop notification on macOS, Linux, Windows or WSL; never fails.

macOS: osascript. Linux: notify-send when installed. Windows and WSL: a PowerShell balloon tip.
Anywhere else, or when none works, it prints nothing and exits 0: notifications are a convenience.
Set UNIGENT_NOTIFY=off to silence them.
"""
import os
import platform
import shutil
import subprocess
import sys


def _run(cmd):
    try:
        return subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8).returncode == 0
    except Exception:
        return False


def _ps_quote(s):
    return "'" + s.replace("'", "''") + "'"


def notify(title, message):
    if os.environ.get("UNIGENT_NOTIFY", "").lower() == "off":
        return
    title, message = title[:80], message[:300]
    system = platform.system()
    if system == "Darwin":
        esc = lambda s: s.replace("\\", "\\\\").replace('"', '\\"')
        _run(["osascript", "-e", f'display notification "{esc(message)}" with title "{esc(title)}"'])
        return
    is_wsl = system == "Linux" and "microsoft" in platform.release().lower()
    if system == "Linux" and not is_wsl and shutil.which("notify-send"):
        _run(["notify-send", "-a", "unigent", title, message])
        return
    ps = shutil.which("powershell.exe") or shutil.which("pwsh.exe") or shutil.which("powershell")
    if ps and (system == "Windows" or is_wsl or system.startswith(("MINGW", "MSYS", "CYGWIN"))):
        script = (
            "Add-Type -AssemblyName System.Windows.Forms;"
            "$n=New-Object System.Windows.Forms.NotifyIcon;"
            "$n.Icon=[System.Drawing.SystemIcons]::Information;$n.Visible=$true;"
            f"$n.ShowBalloonTip(8000,{_ps_quote(title)},{_ps_quote(message)},'Info');"
            "Start-Sleep -Seconds 6;$n.Dispose()"
        )
        try:
            subprocess.Popen([ps, "-NoProfile", "-NonInteractive", "-Command", script],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except Exception:
            pass
        return
    if system == "Linux" and shutil.which("notify-send"):
        _run(["notify-send", "-a", "unigent", title, message])


if __name__ == "__main__":
    if len(sys.argv) >= 3:
        notify(sys.argv[1], sys.argv[2])
