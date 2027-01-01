#!/usr/bin/env python3
"""The Antigravity CLI (agy) side of the adapter interface (scripts/adapters/agy.sh).

  agy.py start <spec.json>     launch a headless agy run in the spec's folder; prints its short session id once
                               the guard is proven loaded, else kills it and says why
  agy.py run <rundir>          the detached runner `start` launches: one agy process, from start to finish
  agy.py merge [--all]         add agy sessions to a `claude agents --json` listing read from stdin
  agy.py get <short> <key>     one value of a session's state
  agy.py registered <short>    unigent has recorded the session: the runner may now log its result
  agy.py stop <short>          stop the run
  agy.py remove <short>        hide a finished session from listings (its tool stays known)

A session's state is <home>/.unigent/agy/<short>.json: ids, status and the masked final answer. The event
stream is never stored. Run with `python3 -I`.
"""
import json
import os
import shutil
import signal
import subprocess
import sys
import threading
import time
import uuid

HERE = os.path.dirname(os.path.realpath(__file__))
CODE = os.path.dirname(HERE)
sys.path[:0] = [HERE, os.path.join(HERE, "hooks")]
from paths import home  # noqa: E402

ROOT = home()
STATE = os.path.join(ROOT, ".unigent", "agy")
PLUGIN = os.path.join(".agents", "plugins", "unigent-guard")
GUARD = os.path.join(HERE, "hooks", "agy_guard.py")


def wait_secs(name, default):
    try:
        return float(os.environ.get(name, default))
    except ValueError:
        return float(default)


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path + ".tmp", "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def state_path(short):
    return os.path.join(STATE, short + ".json")


def save(state):
    write(state_path(state["id"]), json.dumps(state))


def ours(pid, rundir):
    """Is that pid still our runner? A number can be reused after a restart."""
    if not pid:
        return False
    r = subprocess.run(["ps", "-p", str(pid), "-o", "args="], capture_output=True, text=True)
    return r.returncode == 0 and rundir in r.stdout


def entry(s):
    """A session in the shape of `claude agents --json`, so status, caps and the watchdog read both alike."""
    alive = s.get("state") == "working" and ours(s.get("runner"), s.get("rundir", "-"))
    e = {"id": s["id"], "sessionId": s["sessionId"], "name": s["name"], "cwd": s["cwd"], "kind": "background",
         "state": s["state"] if s.get("state") != "working" or alive else "stopped", "tool": "agy",
         "startedAt": s.get("startedAt", 0)}
    if alive:
        e.update(pid=s["runner"], status="busy")
    return e


def entries(every):
    out = []
    try:
        names = sorted(os.listdir(STATE))
    except OSError:
        return out
    for n in names:
        if not n.endswith(".json"):
            continue
        s = read_json(os.path.join(STATE, n))
        if not s.get("id") or s.get("removed"):
            continue
        e = entry(s)
        if every or "pid" in e:
            out.append(e)
    return out


def merge(every):
    raw = sys.stdin.read()
    try:
        data = json.loads(raw)
        assert isinstance(data, list)
    except (ValueError, AssertionError):
        sys.stdout.write(raw)   # not a listing: the caller must see exactly what claude said
        return
    print(json.dumps(data + entries(every)))


# --- the guard -------------------------------------------------------------------------------------------------
def quoted(s):
    return "'" + s.replace("'", "'\\''") + "'"


def install_guard(spec, mark):
    """Write the guard plugin into the workspace, afresh on every launch, and prove its deny works."""
    d = os.path.join(spec["cwd"], PLUGIN)
    if os.path.islink(d) or os.path.islink(os.path.dirname(d)):
        raise RuntimeError(f"{PLUGIN} is a link; the guard cannot be installed safely")
    shutil.rmtree(d, ignore_errors=True)
    flags = [quoted("--root=" + ROOT)]
    if spec.get("shared"):
        flags.append(quoted("--shared=" + spec["shared"]))
    if spec.get("records_local"):
        flags.append("--records-local")
    base = f"{quoted(sys.executable)} -I {quoted(GUARD)}"
    pre = {"type": "command", "command": f"{base} pre {' '.join(flags)}", "timeout": 20}
    hooks = {"unigent-guard": {
        "PreToolUse": [{"matcher": "*", "hooks": [pre]}],
        "PreInvocation": [{"type": "command", "command": f"{base} mark {quoted(mark)}", "timeout": 20}]}}
    write(os.path.join(d, "plugin.json"), json.dumps({"name": "unigent-guard"}))
    write(os.path.join(d, "hooks.json"), json.dumps(hooks))
    probe = json.dumps({"toolCall": {"name": "run_command", "args": {"CommandLine": "git push origin HEAD"}},
                        "cwd": spec["cwd"]})
    r = subprocess.run(["sh", "-c", pre["command"]], input=probe, capture_output=True, text=True, timeout=30)
    if '"deny"' not in r.stdout:
        raise RuntimeError("the push guard did not deny a test push: " + (r.stderr.strip() or r.stdout.strip()))


def guarded_env(rundir):
    env = dict(os.environ)
    gh = os.path.join(rundir, "no-gh")
    os.makedirs(gh, exist_ok=True)
    # git can reach no remote at all, and gh has no account: the hook above is not the only thing in the way
    env.update(GIT_ALLOW_PROTOCOL="none", GIT_TERMINAL_PROMPT="0", GH_CONFIG_DIR=gh,
               GH_TOKEN="unigent-blocked", GITHUB_TOKEN="unigent-blocked", UNIGENT_HOME=ROOT)
    env["PATH"] = os.path.join(CODE, "bin") + os.pathsep + env.get("PATH", "")
    return env


def command(spec):
    settings = {"toolPermission": "request-review",
                "permissions": {"allow": ["command(*)"], "deny": ["command(git push)", "command(gh)"]}}
    # --no-server: commands run under this process, so they inherit the guarded environment
    args = ["agy", "-p", spec["prompt"], "--no-server", "--mode", "accept-edits",
            "--settings", json.dumps(settings), "--add-dir", spec["task_dir"],
            "--output-format", "stream-json", "--print-timeout", f"{int(spec['budget']) + 5}m"]
    for flag, key in (("--model", "model"), ("--effort", "effort"), ("--conversation", "conversation")):
        if spec.get(key) not in (None, "", "default"):
            args += [flag, spec[key]]
    return args


# --- the runner ------------------------------------------------------------------------------------------------
def scrub(text):
    import hook   # late: hook.py exits quietly when unigent is not set up
    return hook.scrub(text)


def kill(proc):
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except (OSError, AttributeError):
        proc.kill()


def run(rundir):
    spec = read_json(os.path.join(rundir, "spec.json"))
    mark = os.path.join(rundir, "guard-" + spec["nonce"])
    failed = os.path.join(rundir, "failed")
    try:
        install_guard(spec, mark)
        proc = subprocess.Popen(command(spec), cwd=spec["cwd"], env=guarded_env(rundir), stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding="utf-8",
                                errors="replace", start_new_session=True)
    except Exception as e:
        write(failed, str(e))
        return
    err, result, state, ready = [], {}, {}, threading.Event()

    def drain():
        for line in proc.stderr:
            err.append(line)
            del err[:-20]

    def read():
        for line in proc.stdout:
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            if ev.get("event") == "init" and ev.get("conversation_id"):
                state["sessionId"] = ev["conversation_id"]
                ready.set()
            elif ev.get("event") == "result":
                result.update(ev.get("result") or {})

    threads = [threading.Thread(target=drain, daemon=True), threading.Thread(target=read, daemon=True)]
    for t in threads:
        t.start()

    def on_stop(*_):
        state["stopped"] = True
        kill(proc)

    signal.signal(signal.SIGTERM, on_stop)
    end = time.time() + wait_secs("UNIGENT_AGY_START_WAIT", 90)
    while time.time() < end and not (ready.is_set() and os.path.exists(mark)):
        if proc.poll() is not None:
            for t in threads:
                t.join(5)
            break
        time.sleep(0.1)
    if not (ready.is_set() and os.path.exists(mark)):
        kill(proc)
        why = "agy started no conversation" if not ready.is_set() else "agy did not load the unigent guard hooks"
        write(failed, scrub(f"{why}. {''.join(err).strip()[-600:]}"))
        return
    sid = state["sessionId"]
    st = {"id": sid[:8], "sessionId": sid, "name": spec["name"], "cwd": spec["cwd"], "state": "working",
          "runner": os.getpid(), "rundir": rundir, "model": spec.get("model", "default"),
          "startedAt": int(time.time() * 1000)}
    save(st)
    write(os.path.join(rundir, "ready"), st["id"])
    proc.wait()
    for t in threads:
        t.join(10)
    # gone with the run: the owner's own agy session in this worktree must not meet a task's guard
    shutil.rmtree(os.path.join(spec["cwd"], PLUGIN), ignore_errors=True)
    response = scrub((result.get("response") or "").strip())
    ok = proc.returncode == 0 and result.get("status") == "SUCCESS"
    st["state"] = "stopped" if state.get("stopped") else "done" if ok else "failed"
    st["response"] = response[:8000]
    if not ok:
        st["error"] = scrub(str(result.get("error") or "".join(err)).strip()[-600:])
    end = time.time() + 120   # dispatch writes the registry right after `ready`; never wait for ever
    while time.time() < end and not os.path.exists(os.path.join(rundir, "registered")):
        time.sleep(0.2)
    save(st)
    if st["state"] == "done":   # the same ledger, log, registry and lesson path as Claude's Stop hook
        payload = json.dumps({"cwd": spec["cwd"], "session_id": sid, "hook_event_name": "Stop",
                              "last_assistant_message": response})
        for what in ("log-turn", "notify"):
            subprocess.run([sys.executable, "-I", os.path.join(HERE, "hooks", "hook.py"), what], input=payload,
                           text=True, capture_output=True, env=dict(os.environ, UNIGENT_HOME=ROOT))


def start(spec_file):
    spec = read_json(spec_file)
    spec["nonce"] = uuid.uuid4().hex[:12]
    rundir = os.path.join(STATE, "run-" + spec["nonce"])
    write(os.path.join(rundir, "spec.json"), json.dumps(spec))
    runner = subprocess.Popen([sys.executable, "-I", os.path.realpath(__file__), "run", rundir],
                              stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                              start_new_session=True, env=dict(os.environ, UNIGENT_HOME=ROOT))
    ready, failed = os.path.join(rundir, "ready"), os.path.join(rundir, "failed")
    while True:
        gone = runner.poll() is not None
        if os.path.exists(ready):
            with open(ready) as f:
                print(f.read().strip())
            return 0
        if os.path.exists(failed) or gone:
            why = ""
            if os.path.exists(failed):
                with open(failed, encoding="utf-8") as f:
                    why = f.read().strip()
            shutil.rmtree(rundir, ignore_errors=True)
            print(f"unigent: agy did not start: {why or 'the runner ended without saying why'}", file=sys.stderr)
            return 1
        time.sleep(0.1)


def stop(short):
    s = read_json(state_path(short))
    if not s:
        print(f"unigent: no agy session {short}", file=sys.stderr)
        return 1
    if ours(s.get("runner"), s.get("rundir", "-")) and s.get("state") == "working":
        os.kill(s["runner"], signal.SIGTERM)
        for _ in range(100):
            if not ours(s["runner"], s["rundir"]):
                break
            time.sleep(0.1)
        else:
            print(f"unigent: could not stop agy session {short}", file=sys.stderr)
            return 1
    print(f"stopped {short}")
    return 0


def main(argv):
    cmd, args = argv[1], argv[2:]
    if cmd == "start":
        return start(args[0])
    if cmd == "run":
        run(args[0])
    elif cmd == "merge":
        merge("--all" in args)
    elif cmd == "get":
        v = read_json(state_path(args[0])).get(args[1])
        print("" if v is None else v)
    elif cmd == "registered":
        s = read_json(state_path(args[0]))
        if s.get("rundir"):
            write(os.path.join(s["rundir"], "registered"), "")
    elif cmd == "stop":
        return stop(args[0])
    elif cmd == "remove":
        s = read_json(state_path(args[0]))
        if not s or entry(s).get("pid"):
            return 1
        s.update(removed=True, response="")
        save(s)
        shutil.rmtree(s.get("rundir") or "", ignore_errors=True)
        print(f"removed {args[0]}")
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
