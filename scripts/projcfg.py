#!/usr/bin/env python3
"""Per-project worktree setup and test baselines for unigent (stdlib only; run with `python3 -I`).

  projcfg.py detect <path>                          proposal from what the repo shows (setup/test/runner lines, notes)
  projcfg.py show <project>                         the config dispatch will use, and where it came from
  projcfg.py write <project> [--store home|project] [--setup C]... [--test C] [--runner R]
                                                    save the confirmed config (default: the detected proposal)
  projcfg.py run-setup <project> <worktree> <log> <status-file>
                                                    copy listed files, run setup commands in the worktree; one summary
                                                    line on stdout; always exits 0 (a failed setup is reported, not fatal)
  projcfg.py setup-commands <project>               the setup commands, one per line (for sessions that make their own worktree)
  projcfg.py baseline record [<project>] [--commit SHA] [--force]
  projcfg.py baseline diff   [<project>] [--commit SHA]
  projcfg.py baseline status [<project>] [--commit SHA]
  projcfg.py extract <runner> <file>                failing test ids found in a test output file

Config file (key: value lines, # comments, setup/copy repeatable):
  setup: npm ci          run in order inside each new task worktree
  test: npx vitest run   the baseline test command
  runner: vitest         pytest | vitest | jest | phpunit | pest | go | plain (default plain)
  copy: config/test.json a file copied from the main checkout into the worktree
  copy-secrets: yes      opt in (home file only) to copying .env-style files and keys
Stored in the unigent home (projects/<project>/project.conf, default) or in the repo (.unigent/project.conf, shared;
only read when the home file says `store: project` and its `sha256:` still matches the file the owner confirmed).
Baselines: <home>/baselines/<project>/<commit>.json, newest 20 kept per project.
"""
import datetime
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import threading
import time

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
from paths import home, inside  # noqa: E402
import reg  # noqa: E402

NAME_RE = re.compile(r"^[a-z0-9][a-z0-9-]*$")
KEEP_BASELINES = 20
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
SAFE_COPY = (".env.example", ".env.sample", ".env.template", ".env.dist", ".env.test.example")


def die(msg, code=1):
    print(msg, file=sys.stderr)
    sys.exit(code)


def scrub(text):
    """hook.py's scrub, loaded by path (this script runs with -I, so scripts/hooks is not importable)."""
    global _scrub
    if _scrub is None:
        try:
            spec = importlib.util.spec_from_file_location("unigent_hook", os.path.join(HERE, "hooks", "hook.py"))
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            _scrub = mod.scrub
        except Exception:  # never fail on masking setup: fall back to a blunt mask
            _scrub = lambda t: re.sub(r"(?i)(password|secret|token|api[_-]?key)\s*[:=]\s*\S+", r"\1=[REDACTED]", t or "")
    return _scrub(text)


_scrub = None


# ---- config -------------------------------------------------------------------------------------------------------

def parse(text):
    cfg = {"setup": [], "copy": [], "test": "", "runner": "", "store": "home", "sha256": "", "copy-secrets": False}
    for raw in (text or "").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        k, sep, v = line.partition(":")
        k, v = k.strip().lower(), v.strip()
        if not sep or not v:
            continue
        if k in ("setup", "copy"):
            cfg[k].append(v)
        elif k == "copy-secrets":
            cfg[k] = v.lower() in ("yes", "true", "on")
        elif k in cfg:
            cfg[k] = v
    return cfg


def read_file(p):
    try:
        with open(p, encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def sha(p):
    try:
        with open(p, "rb") as f:
            return hashlib.sha256(f.read()).hexdigest()
    except OSError:
        return ""


def check_name(name):
    if not NAME_RE.match(name or ""):
        die(f"bad project name: {name!r}")
    return name


def project_row(name):
    check_name(name)
    row = reg.find(reg.load()[3], name)
    if not row:
        die(f"unknown project: {name}")
    return row


def resolve_project(arg):
    """The named project, or the one whose path contains the current folder."""
    if arg:
        return project_row(arg)
    cwd = os.getcwd()
    best = None
    for r in reg.load()[3]:
        if inside(cwd, r["Path"]) and (best is None or len(r["Path"]) > len(best["Path"])):
            best = r
    if not best:
        die("not inside a registered project; name it: unigent project baseline <cmd> <project>")
    return best


def home_conf(name):
    return os.path.join(home(), "projects", check_name(name), "project.conf")


def effective(row):
    """(config dict, source text, message). Repo file only counts when the owner confirmed exactly this content."""
    name, repo = row["Project"], row["Path"]
    hc = parse(read_file(home_conf(name)))
    if hc["store"] != "project":
        return hc, "home", ""
    rf = os.path.join(repo, ".unigent", "project.conf")
    if not os.path.isfile(rf):
        return parse(""), "none", f"store is 'project' but {rf} is missing"
    if not hc["sha256"] or sha(rf) != hc["sha256"]:
        return parse(""), "none", (f"project.conf changed since you confirmed it; setup skipped. "
                                   f"Review it, then re-run: unigent onboard --setup {name} --store project --apply")
    pc = parse(read_file(rf))
    pc["copy-secrets"] = hc["copy-secrets"]          # only the owner's home file may opt in
    pc["store"] = "project"
    return pc, "project", ""


# ---- detection ----------------------------------------------------------------------------------------------------

def detect(path):
    has = lambda f: os.path.exists(os.path.join(path, f))
    txt = lambda f: read_file(os.path.join(path, f))
    setup, notes, test, runner = [], [], "", ""
    pkg = {}
    if has("package.json"):
        try:
            pkg = json.loads(txt("package.json"))
        except ValueError:
            pkg = {}
    if has("pnpm-lock.yaml"):
        setup.append("pnpm install --frozen-lockfile")
    elif has("yarn.lock"):
        setup.append("yarn install --frozen-lockfile")
    elif has("package-lock.json"):
        setup.append("npm ci")
    elif has("bun.lockb") or has("bun.lock"):
        setup.append("bun install --frozen-lockfile")
    if has("composer.lock"):
        setup.append("composer install")
    venv = False
    if has("uv.lock"):
        setup.append("uv sync")
    elif has("poetry.lock"):
        setup.append("poetry install")
    elif has("requirements.txt"):
        setup.append("python3 -m venv .venv && .venv/bin/pip install -r requirements.txt")
        venv = True
    reqs = "\n".join(txt(f) for f in os.listdir(path) if re.match(r"requirements.*\.txt$", f)) if os.path.isdir(path) else ""
    if re.search(r"(?m)^\s*(-e\s|--editable)", reqs):
        notes.append("requirements install a package in editable mode (-e): it points at the checkout it was installed from, "
                     "so every worktree needs its own environment (the setup command above builds one inside the worktree)")
    elif (has("uv.lock") or has("poetry.lock")) and has("pyproject.toml"):
        notes.append("an editable install of this project in a shared environment would point at the main checkout; "
                     "the setup command creates the environment per worktree")
    deps = {}
    for k in ("dependencies", "devDependencies"):
        deps.update(pkg.get(k) or {})
    py_all = reqs + txt("pyproject.toml") + txt("uv.lock") + txt("poetry.lock")
    if "vitest" in deps:
        test, runner = "npx vitest run", "vitest"
    elif "jest" in deps:
        test, runner = "npx jest", "jest"
    elif (pkg.get("scripts") or {}).get("test") and "no test specified" not in pkg["scripts"]["test"]:
        test, runner = "npm test", "plain"
    elif has("pytest.ini") or "[tool.pytest" in txt("pyproject.toml") or re.search(r"\[(tool:)?pytest\]", txt("setup.cfg") + txt("tox.ini")) \
            or re.search(r"(?m)^pytest\b", reqs) or (has("conftest.py") and "pytest" in py_all):
        pre = "uv run " if has("uv.lock") else "poetry run " if has("poetry.lock") else ".venv/bin/python -m " if venv else "python3 -m "
        test, runner = pre + "pytest -q -rfE", "pytest"
    elif has("composer.json") and "pestphp/pest" in txt("composer.json"):
        test, runner = "vendor/bin/pest", "pest"
    elif has("phpunit.xml") or has("phpunit.xml.dist") or "phpunit/phpunit" in txt("composer.json"):
        test, runner = "vendor/bin/phpunit", "phpunit"
    elif has("go.mod"):
        test, runner = "go test ./...", "go"
    return {"setup": setup, "test": test, "runner": runner, "notes": notes}


def render(cfg, header=""):
    out = [header] if header else []
    for s in cfg.get("setup", []):
        out.append(f"setup: {s}")
    if cfg.get("test"):
        out.append(f"test: {cfg['test']}")
        out.append(f"runner: {cfg.get('runner') or 'plain'}")
    for c in cfg.get("copy", []):
        out.append(f"copy: {c}")
    return "\n".join(out) + "\n"


# ---- running things -----------------------------------------------------------------------------------------------

def kill_tree(proc):
    try:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        else:
            import signal
            os.killpg(proc.pid, signal.SIGKILL)
    except Exception:
        pass
    try:
        proc.kill()
    except Exception:
        pass


USER_BIN_DIRS = (".local/bin", ".cargo/bin", ".volta/bin", ".pyenv/shims", ".pyenv/bin", ".local/share/pnpm",
                 "Library/pnpm", ".bun/bin", "go/bin", ".nvm/current/bin", ".asdf/shims", ".deno/bin")
LOGIN_PATH_TTL = 24 * 3600


def user_path_enabled():
    """On by default; `off` in the home file setup-path (or UNIGENT_USER_PATH=off) keeps the PATH exactly as it is."""
    v = (os.environ.get("UNIGENT_USER_PATH") or "").strip().lower()
    if not v:
        try:
            v = read_file(os.path.join(home(), "setup-path")).strip().lower()
        except SystemExit:
            v = ""
    return v not in ("off", "no", "false", "0")


def login_path():
    """PATH of the owner's login shell (never interactive, never a project file), cached per home for a day.
    The cache is keyed on the shell so a changed $SHELL is looked up again."""
    sh = os.environ.get("SHELL") or ""
    if not sh or os.name == "nt" or not os.path.isfile(sh):
        return ""
    cache = os.path.join(home(), "cache", "login-path")
    try:
        lines = read_file(cache).split("\n")
        if len(lines) >= 3 and lines[0] == sh and time.time() - float(lines[1]) < LOGIN_PATH_TTL:
            return lines[2]
    except (ValueError, SystemExit):
        pass
    try:
        r = subprocess.run([sh, "-l", "-c", 'printf "%s" "$PATH"'], stdin=subprocess.DEVNULL, capture_output=True,
                           text=True, timeout=10, errors="replace")
        out = r.stdout.strip().splitlines()[-1] if r.returncode == 0 and r.stdout.strip() else ""
    except (OSError, subprocess.SubprocessError):
        out = ""
    if out:
        try:
            os.makedirs(os.path.dirname(cache), exist_ok=True)
            with open(cache, "w", encoding="utf-8", newline="\n") as f:
                f.write(f"{sh}\n{int(time.time())}\n{out}\n")
        except OSError:
            pass
    return out


def build_path(base):
    """The PATH for setup and test commands: the current entries first and unchanged, then the login shell's, then
    common user-local bin dirs that exist. Append-only, so a tool found today is still found in the same place."""
    if not user_path_enabled():
        return base
    seen, out = set(), []
    me = os.path.expanduser("~")
    extra = [d for d in login_path().split(os.pathsep) if d]
    extra += [os.path.join(me, d) for d in USER_BIN_DIRS]
    for d in base.split(os.pathsep) + extra:
        if d and d not in seen and (d in base.split(os.pathsep) or os.path.isdir(d)):
            seen.add(d)
            out.append(d)
    return os.pathsep.join(out)


def missing_tool(text, code):
    """(tool, hint) when output says a command was not found, else None."""
    m = re.search(r"(?m)(?:^|[\s:])([A-Za-z0-9_.+-]+): (?:command )?not found", text or "") \
        or re.search(r"(?m)^(?:env: |sh: \d+: )?'?([A-Za-z0-9_.+-]+)'?: No such file or directory$", text or "")
    if not m and code != 127:
        return None
    tool = m.group(1) if m else "a command (exit 127)"
    if tool in ("pnpm", "yarn"):
        hint = "run `corepack enable` once (it ships with Node), or add the directory holding it to PATH"
    elif tool in ("uv", "poetry", "pipx"):
        hint = "install it for your user, then make sure ~/.local/bin is on PATH"
    else:
        hint = "install it, or add its directory to PATH"
    return tool, hint + ", or put it in the project's setup command, e.g. `setup: PATH=\"$HOME/<dir>:$PATH\" <command>`"


def popen(cmd, cwd, env=None):
    kw = {"start_new_session": True} if os.name != "nt" else {}
    e = dict(os.environ)
    e["PATH"] = build_path(e.get("PATH", ""))
    e.update(env or {})
    return subprocess.Popen(["bash", "-c", cmd], cwd=cwd, env=e, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, errors="replace", **kw)


def run_streaming(cmd, cwd, timeout, sink, env=None):
    """Run through bash -c, feeding every output line to sink(line) as it arrives. Returns (exit code, timed_out)."""
    p = popen(cmd, cwd, env)

    def pump():
        for line in p.stdout:
            sink(line)
    t = threading.Thread(target=pump, daemon=True)
    t.start()
    try:
        p.wait(timeout=max(1, timeout))
        t.join(5)
        return p.returncode, False
    except subprocess.TimeoutExpired:
        kill_tree(p)
        t.join(5)
        return -1, True


def forbidden_copy(rel):
    b = os.path.basename(rel).lower()
    if b in SAFE_COPY:
        return False
    return bool(b.startswith(".env") or b.endswith((".pem", ".key", ".p12", ".pfx", ".keystore", ".jks"))
                or b.startswith(("id_rsa", "id_ed25519", "id_ecdsa", "id_dsa", "credentials", "secrets"))
                or b in (".npmrc", ".netrc", ".pypirc", ".git-credentials"))


def do_copies(cfg, main, wt, say):
    done = 0
    for rel in cfg["copy"]:
        if os.path.isabs(rel) or ".." in rel.replace("\\", "/").split("/"):
            say(f"copy refused (path must be relative and inside the project): {rel}")
            continue
        if forbidden_copy(rel) and not cfg["copy-secrets"]:
            say(f"copy refused (looks like a secret; opt in per project with copy-secrets: yes in the home config): {rel}")
            continue
        src = os.path.join(main, rel)
        if os.path.islink(src) or not os.path.isfile(src) or not inside(os.path.realpath(src), main):
            say(f"copy skipped (not a plain file inside the project): {rel}")
            continue
        dst = os.path.join(wt, rel)
        os.makedirs(os.path.dirname(dst) or wt, exist_ok=True)
        with open(src, "rb") as a, open(dst, "wb") as b:
            b.write(a.read())
        if forbidden_copy(rel):
            say(f"warning: copied {rel}, which may hold secrets (copy-secrets is on for this project)")
        done += 1
    return done


def run_setup(row, wt, log, status):
    cfg, _src, msg = effective(row)
    lines = []
    total = float(os.environ.get("UNIGENT_SETUP_TIMEOUT") or 240)
    if msg:
        print("setup: skipped. " + msg)
        open(status, "w").write("skipped\n")
        return
    if not cfg["setup"] and not cfg["copy"]:
        open(status, "w").write("none\n")
        return
    os.makedirs(os.path.dirname(log) or ".", exist_ok=True)
    f = open(log, "w", encoding="utf-8", newline="\n")

    def say(s):
        f.write(scrub(s) + "\n")
        f.flush()
        lines.append(scrub(s))
    f.write(f"# worktree setup {datetime.datetime.now().isoformat(timespec='seconds')} in {wt}\n")
    do_copies(cfg, row["Path"], wt, say)
    start, result, failed, missing = time.time(), "ok", "", None
    for i, cmd in enumerate(cfg["setup"]):
        left = total - (time.time() - start)
        if left <= 0:
            result, failed = "timeout", cfg["setup"][i]
            say(f"$ {cmd}\n(skipped: the {int(total)} s setup limit was used up)")
            break
        say(f"$ {cmd}")
        tail = []

        def sink(l):
            s = scrub(l.rstrip("\n"))
            f.write(s + "\n")
            f.flush()
            tail.append(s)
            del tail[:-8]
        code, timed = run_streaming(cmd, wt, left, sink, {"UNIGENT_MAIN_CHECKOUT": row["Path"]})
        if timed:
            result, failed = "timeout", cmd
            say(f"(timed out: the {int(total)} s setup limit)")
            lines.extend(tail)
            break
        if code != 0:
            result, failed = f"failed (exit {code})", cmd
            say(f"(exit {code})")
            mt = missing_tool("\n".join(tail), code)
            if mt:
                result = f"failed (exit {code}; {mt[0]}: command not found. Fix: {mt[1]})"
                say(f"missing tool: {mt[0]}. Fix: {mt[1]}")
                missing = mt
            lines.extend(tail)
            break
    f.close()
    left_cmds = []
    if result != "ok":
        left_cmds = cfg["setup"][cfg["setup"].index(failed):]
    open(status, "w").write(result.split()[0] + "\n")
    if result == "ok":
        print(f"setup: ok ({len(cfg['setup'])} command(s)); log {log}")
    else:
        print(f"setup: {result} at `{scrub(failed)}`; not run or incomplete: " + "; ".join(scrub(c) for c in left_cmds)
              + f"; log {log}. Last output: " + " | ".join(lines[-6:]))
    say_missing(row["Project"], missing, result == "ok")


def say_missing(name, missing, ok):
    """A missing command fails every dispatch the same way: say so on a line of its own, once, until setup works
    again or another command is missing."""
    seen = os.path.join(home(), "projects", name, "setup-missing")
    if ok:
        if os.path.exists(seen):
            os.remove(seen)
        return
    if not missing:
        return
    try:
        if open(seen, encoding="utf-8").read().strip() == missing[0]:
            return
    except OSError:
        pass
    os.makedirs(os.path.dirname(seen), exist_ok=True)
    with open(seen, "w", encoding="utf-8", newline="\n") as f:
        f.write(missing[0] + "\n")
    print(f"ATTENTION: {name} setup needs '{missing[0]}', which is not installed here; every dispatch will fail the "
          f"same way until it is. Fix: {missing[1]}")


# ---- test output -> failing ids -----------------------------------------------------------------------------------

def extract(runner, text):
    text = ANSI.sub("", text or "")
    ids = []

    def add(x):
        x = re.sub(r"\s+\d+(\.\d+)?\s*m?s$", "", x.strip())
        if x and x not in ids:
            ids.append(x)
    lines = text.splitlines()
    if runner == "pytest":
        for l in lines:
            m = re.match(r"(FAILED|ERROR)\s+(\S+)", l)
            if m:
                add(m.group(2))
    elif runner in ("vitest", "jest"):
        for l in lines:
            m = re.match(r"\s*FAIL\s+(.+)$", l)
            if m:
                add(m.group(1))
            m = re.match(r"\s*●\s+(.+)$", l)
            if m and not m.group(1).startswith(("Console", "Test suite failed")):
                add(m.group(1))
    elif runner in ("phpunit", "pest"):
        for l in lines:
            m = re.match(r"\d+\)\s+(.+)$", l)
            if m:
                add(m.group(1))
            m = re.match(r"\s*(?:FAILED|⨯)\s+(.+)$", l)
            if m:
                add(m.group(1))
    elif runner == "go":
        seen_test = False
        for l in lines:
            m = re.match(r"\s*--- FAIL:\s+(\S+)", l)
            if m:
                add(m.group(1))
                seen_test = True
                continue
            m = re.match(r"FAIL\s+(\S+)", l)
            if m:
                if not seen_test:
                    add("package " + m.group(1))
                seen_test = False
            elif re.match(r"(ok|FAIL)\s", l):
                seen_test = False
    return ids


# ---- baselines ----------------------------------------------------------------------------------------------------

def git(args, cwd):
    r = subprocess.run(["git", "-C", cwd] + args, capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def bdir(name):
    return os.path.join(home(), "baselines", check_name(name))


def default_commit(row, cwd):
    base = row.get("Base", "-")
    cands = ([f"origin/{base}", base] if base not in ("", "-") else []) + ["origin/HEAD", "origin/main", "origin/master", "main", "master"]
    for c in cands:
        mb = git(["merge-base", "HEAD", c], cwd)
        if mb:
            return mb
    return git(["rev-parse", "HEAD"], cwd)


def run_tests(cfg, cwd):
    chunks, size = [], [0]

    def sink(l):
        size[0] += len(l)
        if size[0] < 8_000_000:
            chunks.append(l)
    timeout = float(os.environ.get("UNIGENT_TEST_TIMEOUT") or 1800)
    code, timed = run_streaming(cfg["test"], cwd, timeout, sink)
    out = scrub("".join(chunks))
    return code, timed, out


def tail_of(text, n=20):
    return ANSI.sub("", text).strip().splitlines()[-n:]


def baseline(args):
    if not args:
        die(__doc__)
    sub, rest = args[0], args[1:]
    force, commit, proj = False, "", ""
    i = 0
    while i < len(rest):
        if rest[i] == "--force":
            force = True
        elif rest[i] == "--commit" and i + 1 < len(rest):
            commit = rest[i + 1]
            i += 1
        else:
            proj = rest[i]
        i += 1
    row = resolve_project(proj)
    name, cwd = row["Project"], os.getcwd()
    cfg, _src, msg = effective(row)
    if not cfg["test"]:
        die(f"{name} has no test command configured{(' (' + msg + ')') if msg else ''}; set one: unigent onboard --setup {name}")
    commit = git(["rev-parse", commit], cwd) if commit else default_commit(row, cwd)
    if not commit:
        die("could not work out the base commit; pass --commit <sha>")
    path = os.path.join(bdir(name), commit + ".json")
    runner = cfg["runner"] or "plain"
    if sub == "status":
        if os.path.isfile(path):
            b = json.load(open(path))
            print(f"baseline for {commit[:12]}: recorded {b['recorded']}, {len(b['ids'])} known failing id(s), exit {b['exit']}, runner {b['runner']}")
        else:
            print(f"no baseline for {commit[:12]}")
        return
    if sub == "record":
        if os.path.isfile(path) and not force:
            print(f"baseline for {commit[:12]} already recorded; nothing to do (--force re-records)")
            return
        if not force:
            gd = git(["rev-parse", "--git-dir"], cwd)
            st = os.path.join(gd if os.path.isabs(gd) else os.path.join(cwd, gd), "unigent-setup-status")
            if read_file(st).strip() in ("failed", "timeout"):
                die("worktree setup failed or timed out, so a recorded baseline would be wrong (missing dependencies). "
                    "Fix the setup and rerun, or use --force.", 3)
            if git(["rev-parse", "HEAD"], cwd) != commit or git(["status", "--porcelain", "--untracked-files=no"], cwd):
                die(f"the tree is not the clean base commit {commit[:12]}, so the failures would not describe it. "
                    "Record before editing, or pass --force.", 3)
        code, timed, out = run_tests(cfg, cwd)
        ids = extract(runner, out)
        if not force and not timed and code >= 2 and not ids:
            die(f"the test command exited {code} and no failing tests were found (collection or usage error?): not recorded. "
                "Last lines:\n" + "\n".join(tail_of(out, 10)), 3)
        if timed:
            die("the test command timed out: not recorded", 3)
        rec = {"commit": commit, "command": cfg["test"], "runner": runner, "exit": code, "ids": ids,
               "tail": tail_of(out), "recorded": datetime.datetime.now().isoformat(timespec="seconds")}
        os.makedirs(bdir(name), exist_ok=True)
        tmp = path + f".{os.getpid()}.tmp"
        with open(tmp, "w", encoding="utf-8", newline="\n") as f:
            json.dump(rec, f, indent=1)
        if force:
            os.replace(tmp, path)
        else:
            try:
                os.link(tmp, path)          # first writer wins
            except OSError:
                pass
            os.remove(tmp)
        fs = sorted((os.path.join(bdir(name), x) for x in os.listdir(bdir(name)) if x.endswith(".json")), key=os.path.getmtime)
        for old in fs[:-KEEP_BASELINES]:
            os.remove(old)
        print(f"baseline recorded for {commit[:12]}: exit {code}, {len(ids)} known failing id(s)"
              + ("" if runner != "plain" else " (plain runner: exit code and last lines only)"))
        return
    if sub == "diff":
        code, timed, out = run_tests(cfg, cwd)
        ids = extract(runner, out)
        b = json.load(open(path)) if os.path.isfile(path) else None
        if timed:
            print("the test command timed out; no comparison possible")
            return
        if b is None:
            print(f"no baseline for base commit {commit[:12]}. Failing now ({len(ids)}): " + ("; ".join(ids) or f"exit {code}"))
            print("Cannot tell new failures from old ones; check the failing tests against the base branch by hand.")
            return
        if runner == "plain" or (not ids and code != 0 and not b["ids"]):
            if code == 0:
                print("suite passes (baseline exit %s)" % b["exit"])
            elif b["exit"] == 0:
                print(f"NEW FAILURE: the suite exits {code} now and exited 0 on the base commit. Last lines:\n" + "\n".join(tail_of(out, 12)))
            else:
                print(f"cannot tell new from known (plain runner): exit {code} now, exit {b['exit']} on the base commit. "
                      "Compare the last lines.\nNow:\n" + "\n".join(tail_of(out, 12)) + "\nBase commit:\n" + "\n".join(b["tail"][-12:]))
            return
        new = [x for x in ids if x not in b["ids"]]
        fixed = [x for x in b["ids"] if x not in ids]
        print(f"baseline {commit[:12]} ({b['recorded']}): {len(b['ids'])} known failure(s); now {len(ids)} failing")
        if code != 0 and not ids:
            print(f"NEW FAILURE: the suite exits {code} but no failing test ids were found (collection error?). Last lines:\n"
                  + "\n".join(tail_of(out, 12)))
        print(f"new failures ({len(new)})" + (":\n  " + "\n  ".join(new) if new else ""))
        print(f"fixed since the base commit ({len(fixed)})" + (":\n  " + "\n  ".join(fixed) if fixed else ""))
        print(f"known failures still failing: {len([x for x in ids if x in b['ids']])}")
        return
    die(__doc__)


# ---- entry --------------------------------------------------------------------------------------------------------

def main(argv):
    if len(argv) < 2:
        die(__doc__)
    cmd, a = argv[1], argv[2:]
    if cmd == "detect":
        d = detect(a[0])
        sys.stdout.write(render(d))
        for n in d["notes"]:
            print("note: " + n)
    elif cmd == "show":
        row = project_row(a[0])
        cfg, src, msg = effective(row)
        print(f"source: {src}" + (f" ({msg})" if msg else ""))
        sys.stdout.write(render(cfg) or "(nothing configured)\n")
    elif cmd == "setup-commands":
        cfg, _s, _m = effective(project_row(a[0]))
        for s in cfg["setup"]:
            print(s)
    elif cmd == "write":
        row = project_row(a[0])
        store, setup, test, runner, rest = "home", [], "", "", a[1:]
        i = 0
        while i < len(rest):
            k = rest[i]
            if k == "--store":
                store = rest[i + 1]; i += 1
            elif k == "--setup":
                setup.append(rest[i + 1]); i += 1
            elif k == "--test":
                test = rest[i + 1]; i += 1
            elif k == "--runner":
                runner = rest[i + 1]; i += 1
            else:
                die(f"unknown option: {k}")
            i += 1
        if store not in ("home", "project"):
            die("--store takes home or project")
        d = detect(row["Path"])
        cfg = {"setup": setup or d["setup"], "test": test or d["test"],
               "runner": runner or (d["runner"] if not test else "plain"), "copy": []}
        old = parse(read_file(home_conf(row["Project"])))
        if store == "project":   # keep the owner's other repo-file lines (copy:) and home opt-ins
            cfg["copy"] = parse(read_file(os.path.join(row["Path"], ".unigent", "project.conf")))["copy"]
        else:
            cfg["copy"] = old["copy"]
        hp = home_conf(row["Project"])
        os.makedirs(os.path.dirname(hp), exist_ok=True)
        if store == "project":
            rf = os.path.join(row["Path"], ".unigent", "project.conf")
            os.makedirs(os.path.dirname(rf), exist_ok=True)
            with open(rf, "w", encoding="utf-8", newline="\n") as f:
                f.write(render(cfg, "# unigent: worktree setup and test baseline for this project (shared with the team).\n"
                                    "# Dispatch only runs this after its owner confirmed this exact file (a hash is kept in their private home)."))
            head = f"store: project\nsha256: {sha(rf)}\n"
            print(f"wrote {rf}: commit it so teammates share it; unigent trusts this exact content until it changes")
        else:
            head = "store: home\n"
            print(f"wrote {hp}")
        body = "" if store == "project" else render(cfg)
        keep = "copy-secrets: yes\n" if old["copy-secrets"] else ""
        with open(hp, "w", encoding="utf-8", newline="\n") as f:
            f.write(head + keep + body)
    elif cmd == "run-setup":
        try:
            run_setup(project_row(a[0]), a[1], a[2], a[3])
        except SystemExit:
            raise
        except Exception as e:  # a setup problem is reported, never fatal
            print(f"setup: failed to run ({type(e).__name__}: {scrub(str(e))[:200]})")
    elif cmd == "baseline":
        baseline(a)
    elif cmd == "extract":
        print("\n".join(extract(a[0], read_file(a[1]))))
    else:
        die(__doc__)


if __name__ == "__main__":
    main(sys.argv)
