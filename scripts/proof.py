#!/usr/bin/env python3
"""Proof of output (stdlib only): the screenshots and recordings of a task with visible output.

  proof.py build <proof dir>
      From manifest.json: screenshots.pdf (for the owner's own review, never uploaded) and the GIFs the pull
      request comment carries (one per recording, else one slideshow of the screenshots).
  proof.py publish --repo P --branch B --target REF --kind github|azure|gitlab|unknown --web URL
                   [--pr ID] [--preview URL] [--dry-run]
      Called by `unigent pr`: posts one "Screenshots for review" comment on the pull request.

manifest.json is written by a model, so nothing in it is trusted: {"sha": "<HEAD at capture>",
"files": [{"file": "<plain name>", "kind": "image|video|text", "caption": "..."}]}.
"""
import argparse
import base64
import glob
import hashlib
import html
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "hooks"))
from hook import scrub  # noqa: E402
from pr import sections  # noqa: E402

KINDS = {"image": (".png", ".jpg", ".jpeg", ".gif"), "video": (".webm", ".mp4", ".gif"), "text": (".txt",)}
NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,99}")
MB = 1024 * 1024
MAX_FILES, MAX_FILE, MAX_TOTAL, MAX_GIF, MAX_TEXT = 8, 10 * MB, 25 * MB, 5 * MB, 4000
AZURE_RESOURCE = "499b84ac-1321-427f-aa17-267ca6975798"   # Azure DevOps, the audience of an az access token
HEADING = "## Screenshots for review"


class Failed(Exception):
    pass


def note(msg):
    print(f"proof: {msg}")


def run(args, cwd=None, timeout=120):
    """stdout of a command; Failed (with its first error line) when it does not succeed."""
    exe = shutil.which(args[0])
    if not exe:
        raise Failed(f"{args[0]} is not installed")
    try:
        r = subprocess.run([exe] + args[1:], cwd=cwd, capture_output=True, text=True, encoding="utf-8",
                           errors="replace", timeout=timeout)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise Failed(f"{args[0]}: {type(e).__name__}")
    if r.returncode != 0:
        lines = (r.stderr or r.stdout).strip().splitlines()
        raise Failed(scrub(f"{args[0]}: {lines[0] if lines else 'failed'}"))
    return r.stdout


def magic_ok(path, ext):
    with open(path, "rb") as f:
        head = f.read(4096)
    if ext == ".png":
        return head.startswith(b"\x89PNG\r\n\x1a\n")
    if ext in (".jpg", ".jpeg"):
        return head.startswith(b"\xff\xd8\xff")
    if ext == ".gif":
        return head[:6] in (b"GIF87a", b"GIF89a")
    if ext == ".webm":
        return head.startswith(b"\x1a\x45\xdf\xa3")
    if ext == ".mp4":
        return head[4:8] == b"ftyp"
    return b"\x00" not in head


def safe_file(folder, name):
    """The path of a plain file directly inside the proof folder, or None."""
    if not isinstance(name, str) or not NAME.fullmatch(name):
        return None
    p = os.path.join(folder, name)
    if os.path.islink(p) or not os.path.isfile(p):
        return None
    return p


def load(folder):
    """(sha, entries) of a folder's manifest, every entry checked. Failed names the first thing wrong."""
    try:
        with open(os.path.join(folder, "manifest.json"), encoding="utf-8-sig") as f:
            data = json.load(f)
        files = data.get("files") or []
        sha = str(data.get("sha") or "")
        assert isinstance(files, list)
    except (OSError, ValueError, AttributeError, AssertionError):
        raise Failed("manifest.json cannot be read")
    if os.path.islink(folder):
        raise Failed("the proof folder is a symlink")
    if len(files) > MAX_FILES:
        raise Failed(f"manifest lists {len(files)} files; the limit is {MAX_FILES}")
    out, total = [], 0
    for e in files:
        name = e.get("file") if isinstance(e, dict) else None
        kind = e.get("kind") if isinstance(e, dict) else None
        path = safe_file(folder, name)
        if not path or kind not in KINDS:
            raise Failed(f"manifest entry refused: {str(name)[:60]!r} (a plain file in the proof folder, kind image, video or text)")
        ext = os.path.splitext(name)[1].lower()
        size = os.path.getsize(path)
        total += size
        if ext not in KINDS[kind] or not magic_ok(path, ext):
            raise Failed(f"{name} is not a {kind} file")
        if size > MAX_FILE or total > MAX_TOTAL:
            raise Failed(f"{name} is over the size limit ({MAX_FILE // MB} MB a file, {MAX_TOTAL // MB} MB in all)")
        caption = scrub(" ".join(str(e.get("caption") or "").split()))[:200]
        out.append({"file": name, "kind": kind, "caption": caption, "path": path, "size": size, "ext": ext})
    return (sha if re.fullmatch(r"[0-9a-fA-F]{7,40}", sha) else ""), out


# ---- build ----

def chrome():
    env = os.environ.get("UNIGENT_CHROME")
    if env is not None:
        return env if env and os.path.isfile(env) else None
    for c in ("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
              "/Applications/Chromium.app/Contents/MacOS/Chromium",
              "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"):
        if os.path.isfile(c):
            return c
    for base in (os.environ.get("PROGRAMFILES"), os.environ.get("PROGRAMFILES(X86)")):
        for c in (r"Google\Chrome\Application\chrome.exe", r"Microsoft\Edge\Application\msedge.exe"):
            if base and os.path.isfile(os.path.join(base, c)):
                return os.path.join(base, c)
    for c in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser", "microsoft-edge", "msedge"):
        if shutil.which(c):
            return shutil.which(c)
    return None


def pdf_html(sha, entries):
    """One captioned screenshot per page. Images are data URIs and all text is escaped: a caption is model
    output and must not be able to pull a local file into the document."""
    pages = [f"<section><h1>Screenshots for review</h1><p>Captured at commit {html.escape(sha[:10] or 'unknown')}</p>"
             + "<ul>" + "".join(f"<li>{html.escape(e['caption'] or e['file'])}</li>" for e in entries) + "</ul></section>"]
    for e in entries:
        title = f"<p>{html.escape(e['caption'] or e['file'])}</p>"
        with open(e["path"], "rb") as f:
            raw = f.read()
        if e["kind"] == "text":
            pages.append(f"<section>{title}<pre>{html.escape(scrub(raw.decode('utf-8', 'replace'))[:MAX_TEXT])}</pre></section>")
        elif e["kind"] == "image":
            mime = {".png": "png", ".gif": "gif"}.get(e["ext"], "jpeg")
            pages.append(f"<section>{title}<img src=\"data:image/{mime};base64,{base64.b64encode(raw).decode()}\"></section>")
    return ("<!doctype html><meta charset=\"utf-8\">"
            "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'\">"
            "<style>@page{size:A4 landscape;margin:10mm}body{font:13px sans-serif}section{break-after:page}"
            "img{max-width:100%;max-height:170mm}pre{white-space:pre-wrap}</style>" + "".join(pages))


def make_pdf(folder, sha, entries):
    exe = chrome()
    if not exe:
        note("no Chrome or Chromium found: no PDF; review the images themselves")
        return
    out = os.path.join(folder, "screenshots.pdf")
    tmp = tempfile.mkdtemp(prefix="unigent-pdf.")
    try:
        page = os.path.join(tmp, "page.html")
        with open(page, "w", encoding="utf-8") as f:
            f.write(pdf_html(sha, entries))
        try:
            run([exe, "--headless", "--disable-gpu", "--no-pdf-header-footer", f"--user-data-dir={tmp}/profile",
                 f"--print-to-pdf={out}", pathlib.Path(page).as_uri()], timeout=60)
        except Failed as e:
            note(f"PDF not built ({e})")
            return
    finally:
        shutil.rmtree(tmp, ignore_errors=True)   # Chrome may still be writing its profile
    if os.path.isfile(out):
        note(f"PDF for review: {out}")


def gif_of(src, out):
    """A recording as a GIF of at most 5 MB, trying smaller settings once it is too large."""
    for fps, width in ((8, 960), (5, 720), (4, 560)):
        run(["ffmpeg", "-loglevel", "error", "-y", "-t", "30", "-i", src, "-vf",
             f"fps={fps},scale='min({width},iw)':-2:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse", out])
        if os.path.getsize(out) <= MAX_GIF:
            return True
    os.remove(out)
    return False


def slideshow(images, out):
    """The screenshots as one GIF, 2 s each, all fitted into the same frame."""
    fit = "scale=960:600:force_original_aspect_ratio=decrease,pad=960:600:(ow-iw)/2:(oh-ih)/2:color=white,setsar=1"
    args = ["ffmpeg", "-loglevel", "error", "-y"]
    for e in images:
        args += ["-loop", "1", "-t", "2", "-i", e["path"]]
    graph = "".join(f"[{i}:v]{fit},fps=1[v{i}];" for i in range(len(images)))
    graph += "".join(f"[v{i}]" for i in range(len(images)))
    graph += f"concat=n={len(images)}:v=1:a=0,split[a][b];[a]palettegen[p];[b][p]paletteuse"
    run(args + ["-filter_complex", graph, out])


def build(folder):
    sha, entries = load(folder)
    for old in glob.glob(os.path.join(glob.escape(folder), "screenshots.[pg][di]f")):
        os.remove(old)
    for e in entries:
        if e["kind"] == "video" and e["ext"] != ".gif":
            stale = os.path.splitext(e["path"])[0] + ".gif"
            if os.path.isfile(stale):
                os.remove(stale)
    if not entries:
        note("manifest lists no files")
        return
    images = [e for e in entries if e["kind"] == "image"]
    if images or any(e["kind"] == "text" for e in entries):
        make_pdf(folder, sha, entries)
    videos = [e for e in entries if e["kind"] == "video"]
    if not videos and not images:
        return
    if not shutil.which("ffmpeg"):
        note("no ffmpeg: no GIF; the comment will show the screenshots, and a recording stays on disk")
        return
    try:
        for e in videos:
            if e["ext"] == ".gif":
                continue
            if not gif_of(e["path"], os.path.splitext(e["path"])[0] + ".gif"):
                note(f"{e['file']} is over 5 MB as a GIF even when small: it stays on disk")
        stills = [e for e in images if e["ext"] != ".gif"]
        if not videos and stills:
            slideshow(stills, os.path.join(folder, "screenshots.gif"))
    except Failed as e:
        note(f"GIF not built ({e})")


def media(folder, entries):
    """What the comment shows: the recordings' GIFs, else the slideshow, else (no ffmpeg) the screenshots."""
    out = []
    videos = [e for e in entries if e["kind"] == "video"]
    images = [e for e in entries if e["kind"] == "image"]
    for e in videos:
        g = safe_file(folder, os.path.splitext(e["file"])[0] + ".gif")
        if g and magic_ok(g, ".gif") and os.path.getsize(g) <= MAX_GIF:
            out.append((g, e["caption"] or e["file"]))
    if not videos:
        out += [(e["path"], e["caption"] or e["file"]) for e in images if e["ext"] == ".gif"]
        show = safe_file(folder, "screenshots.gif")
        if show and magic_ok(show, ".gif") and os.path.getsize(show) <= MAX_GIF:
            out.append((show, "Screenshots"))
        else:
            out += [(e["path"], e["caption"] or e["file"]) for e in images if e["ext"] != ".gif"]
    elif not out:
        out += [(e["path"], e["caption"] or e["file"]) for e in images]
    return out


# ---- find the task, describe it ----

def git(repo, *args):
    return run(["git", "-C", repo] + list(args)).strip()


def find_task(repo, branch):
    """The newest task whose recorded branch is this one and that has a manifest. The project's latest task is
    not enough: a later one may be on another branch."""
    common = git(repo, "rev-parse", "--git-common-dir")
    common = common if os.path.isabs(common) else os.path.join(repo, common)
    tasks = os.path.join(os.path.realpath(common), "unigent", "tasks")
    for tid in sorted(os.listdir(tasks) if os.path.isdir(tasks) else [], reverse=True):
        home = os.path.join(tasks, tid)
        try:
            with open(os.path.join(home, "branch.txt"), encoding="utf-8-sig") as f:
                named = f.readline().strip()
        except OSError:
            continue
        if named == branch and os.path.isfile(os.path.join(home, "proof", "manifest.json")):
            return home
    return None


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def forced(home):
    """The brief asked for proof by name (Proof: screenshots|video), which also allows upload to a public repo."""
    for p in glob.glob(os.path.join(glob.escape(home), "brief*.md")):
        if re.search(r"^[ \t>*_-]*Proof[*_]*\s*:[*_`\s]*(screenshots|video)\b(?!\s*\|)", read(p), re.M | re.I):
            return True
    return False


def staleness(repo, sha, target, branch):
    """"" when the capture still shows the branch, else the line that says it does not. Records and merges
    from the base branch do not count."""
    if not sha:
        return "Captured at an unknown commit, so it may be older than the branch tip."
    try:
        later = git(repo, "log", "--no-merges", "--format=%h", f"{sha}..{branch}", f"^{target}", "--", ".",
                    ":(exclude).agent")
    except Failed:
        return f"Captured at {sha[:10]}, which this clone does not know."
    n = len(later.split())
    return f"Captured at {sha[:10]}, older than the branch tip ({n} later commit{'s' if n > 1 else ''})." if n else ""


def body_of(head, shown, names, entries, marker):
    """The comment. `shown` is [(reference, caption)] for the media, `names` the captions listed as text."""
    parts = [HEADING] + [h for h in head if h]
    parts += [f"![{caption}]({ref})" for ref, caption in shown]
    if names:
        parts.append("\n".join(f"- {n}" for n in names))
    for e in entries:
        if e["kind"] == "text":
            text = scrub(read(e["path"]))[:MAX_TEXT].replace("```", "'''")
            parts.append(f"**{e['caption'] or e['file']}**\n\n```\n{text.rstrip()}\n```")
    if marker:
        parts.append(marker)
    return "\n\n".join(parts) + "\n"


def upload_name(path):
    stem, ext = os.path.splitext(os.path.basename(path))
    with open(path, "rb") as f:
        return f"{stem}-{hashlib.sha256(f.read()).hexdigest()[:8]}{ext}"


# ---- hosts ----
# Each host has: comments() -> [(id, marker value)] of our own comments, post(body) and delete(id); upload(files)
# -> [(reference, caption)]; public() -> True unless the host says the repository is private.

MARK = re.compile(r"<!-- unigent-proof:v1 ([0-9a-f]{12} (?:full|text)) -->")


class GitHub:
    def __init__(self, repo, web, pr):
        u = urllib.parse.urlparse(web)
        self.cwd, self.pr, self.host, self.slug = repo, pr, u.netloc, u.path.strip("/")

    def api(self, *args):
        return run(["gh", "api", "--hostname", self.host] + list(args), cwd=self.cwd)

    def public(self):
        try:
            return self.api(f"repos/{self.slug}", "--jq", ".private").strip() != "true"
        except Failed:
            return True

    def comments(self):
        me = self.api("user", "--jq", ".login").strip()
        raw = self.api(f"repos/{self.slug}/issues/{self.pr}/comments", "--paginate", "--jq",
                       ".[] | {id: .id, body: .body, user: .user.login}")
        out = []
        for line in raw.splitlines():
            c = json.loads(line)
            m = MARK.search(c.get("body") or "")
            if m and c.get("user") == me:
                out.append((c["id"], m.group(1), "](./" in c["body"]))
        return out

    def upload(self, files, tmp):
        """gh uploads while it posts: check that it can, and name the files the body refers to."""
        if not (self.host == "github.com" or self.host.endswith(".ghe.com")):
            raise Failed("gh cannot attach files on GitHub Enterprise Server")
        if "--attach" not in run(["gh", "pr", "comment", "--help"], cwd=self.cwd):
            raise Failed("this gh has no --attach (needs 2.99 or later)")
        self.attach = []
        for path, _ in files:
            name = upload_name(path)
            shutil.copyfile(path, os.path.join(tmp, name))
            self.attach.append(name)
        return [(f"./{n}", c) for n, (_, c) in zip(self.attach, files)]

    def post(self, body, tmp, with_files):
        p = os.path.join(tmp, "body.md")
        with open(p, "w", encoding="utf-8", newline="\n") as f:
            f.write(body)
        args = ["gh", "pr", "comment", str(self.pr), "-R", f"{self.host}/{self.slug}", "--body-file", p]
        for name in (self.attach if with_files else []):
            args += ["--attach", f"./{name}"]
        run(args, cwd=tmp, timeout=300)

    def delete(self, cid):
        self.api("-X", "DELETE", f"repos/{self.slug}/issues/comments/{cid}")


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):   # a redirect must not carry the token somewhere else
        return None


class Azure:
    def __init__(self, repo, web, pr):
        u = urllib.parse.urlparse(web)
        seg = [urllib.parse.unquote(s) for s in u.path.strip("/").split("/")]
        if u.netloc == "dev.azure.com":
            self.org, seg = f"https://dev.azure.com/{seg[0]}", seg[1:]
        else:
            self.org = f"https://{u.netloc}"
        if "_git" not in seg or seg.index("_git") + 1 >= len(seg):
            raise Failed("cannot read the Azure DevOps project and repository from the remote URL")
        i = seg.index("_git")
        self.project = seg[i - 1] if i else seg[i + 1]
        self.repo, self.cwd, self.pr = seg[i + 1], repo, pr

    def invoke(self, resource, extra=(), method="GET", body=None, tmp=None):
        args = ["az", "devops", "invoke", "--organization", self.org, "--area", "git", "--resource", resource,
                "--route-parameters", f"project={self.project}", f"repositoryId={self.repo}",
                f"pullRequestId={self.pr}", *extra, "--api-version", "7.1", "--http-method", method, "-o", "json"]
        if body is not None:
            p = os.path.join(tmp, "request.json")
            with open(p, "w", encoding="utf-8") as f:
                json.dump(body, f)
            args += ["--in-file", p]
        out = run(args, cwd=self.cwd).strip()
        return json.loads(out) if out else {}

    def public(self):
        try:
            return run(["az", "devops", "project", "show", "--organization", self.org, "--project", self.project,
                        "--query", "visibility", "-o", "tsv"], cwd=self.cwd).strip().lower() != "private"
        except Failed:
            return True

    def comments(self):
        out = []
        for t in self.invoke("pullRequestThreads").get("value", []):
            v = (t.get("properties") or {}).get("unigent.proof")
            v = v.get("$value") if isinstance(v, dict) else v
            if v and not t.get("isDeleted"):
                first = next((c for c in t.get("comments", []) if not c.get("isDeleted")), None)
                if first:
                    out.append(((t["id"], first["id"]), v, False))
        return out

    def token_header(self):
        pat = os.environ.get("AZURE_DEVOPS_EXT_PAT")
        if pat:
            return "Basic " + base64.b64encode(f":{pat}".encode()).decode()
        token = run(["az", "account", "get-access-token", "--resource", AZURE_RESOURCE, "--query", "accessToken",
                     "-o", "tsv"], cwd=self.cwd).strip()
        if not token:
            raise Failed("az gave no access token")
        return "Bearer " + token

    def request(self, url, auth, data=None):
        req = urllib.request.Request(url, data=data, method="POST" if data is not None else "GET",
                                     headers={"Authorization": auth, "Content-Type": "application/octet-stream",
                                              "Accept": "application/json"})
        with urllib.request.build_opener(NoRedirect).open(req, timeout=120) as r:
            return json.load(r)

    def upload(self, files, tmp):
        auth = self.token_header()
        q = lambda s: urllib.parse.quote(s, safe="")
        base = (f"{self.org}/{q(self.project)}/_apis/git/repositories/{q(self.repo)}/pullRequests/{self.pr}/attachments")
        out = []
        for path, caption in files:
            name = upload_name(path)
            with open(path, "rb") as f:
                data = f.read()
            try:
                url = self.request(f"{base}/{q(name)}?api-version=7.1", auth, data).get("url")
            except urllib.error.HTTPError as e:
                if e.code not in (400, 409):   # names are unique in a pull request: the same file is already there
                    raise Failed(f"attachment upload refused (HTTP {e.code})")
                try:
                    have = self.request(f"{base}?api-version=7.1", auth).get("value", [])
                except (OSError, ValueError):
                    have = []
                url = next((a.get("url") for a in have if a.get("displayName") == name), None)
                if not url:
                    raise Failed(f"attachment upload refused (HTTP {e.code})")
            except (OSError, ValueError) as e:
                raise Failed(f"attachment upload failed ({type(e).__name__})")
            if not url:
                raise Failed("attachment upload returned no URL")
            out.append((url, caption))
        return out

    def post(self, body, tmp, with_files, value=""):
        # closed, so an information comment never blocks completing the pull request
        self.invoke("pullRequestThreads", method="POST", tmp=tmp, body={
            "comments": [{"parentCommentId": 0, "content": body, "commentType": 1}], "status": 4,
            "properties": {"unigent.proof": value}})

    def delete(self, cid):
        self.invoke("pullRequestThreadComments", (f"threadId={cid[0]}", f"commentId={cid[1]}"), method="DELETE")


class GitLab:
    def __init__(self, repo, web, pr):
        u = urllib.parse.urlparse(web)
        self.cwd, self.pr, self.host = repo, pr, u.netloc
        self.project = urllib.parse.quote(u.path.strip("/"), safe="")

    def api(self, *args):
        return run(["glab", "api", "--hostname", self.host] + list(args), cwd=self.cwd)

    def notes(self):
        return f"projects/{self.project}/merge_requests/{self.pr}/notes"

    def public(self):
        try:
            return json.loads(self.api(f"projects/{self.project}")).get("visibility") not in ("private", "internal")
        except (Failed, ValueError):
            return True

    def comments(self):
        me = json.loads(self.api("user")).get("username")
        out = []
        for n in json.loads(self.api(f"{self.notes()}?per_page=100&sort=desc") or "[]"):
            m = MARK.search(n.get("body") or "")
            if m and (n.get("author") or {}).get("username") == me:
                out.append((n["id"], m.group(1), False))
        return out

    def upload(self, files, tmp):
        out = []
        for path, caption in files:
            copy = os.path.join(tmp, upload_name(path))
            shutil.copyfile(path, copy)
            url = json.loads(self.api("--method", "POST", f"projects/{self.project}/uploads", "--form",
                                      f"file=@{copy}")).get("url")
            if not url:
                raise Failed("upload returned no URL")
            out.append((url, caption))
        return out

    def post(self, body, tmp, with_files):
        self.api("--method", "POST", self.notes(), "--raw-field", f"body={body}")

    def delete(self, cid):
        self.api("--method", "DELETE", f"{self.notes()}/{cid}")


HOSTS = {"github": GitHub, "azure": Azure, "gitlab": GitLab}


# ---- publish ----

def publish(a):
    home = find_task(a.repo, a.branch)
    if not home:
        return   # no task with a capture on this branch: say and do nothing
    folder = os.path.join(home, "proof")
    sha, entries = load(folder)
    if not entries:
        return
    build(folder)   # always: a follow-up may have replaced the manifest without building
    files = media(folder, entries)
    verify = scrub(" ".join(sections(read(os.path.join(home, "result.md"))).get("verify", "").split()))
    old = staleness(a.repo, sha, a.target, a.branch)
    head = [f"**{old}**" if old else "", f"Verify: {verify}" if verify else "",
            f"Preview: {a.preview}" if a.preview else ""]
    captions = [e["caption"] or e["file"] for e in entries if e["kind"] != "text"]
    pdf = safe_file(folder, "screenshots.pdf")

    print("screenshots for review (uploading publishes them to the pull request):")
    for path, caption in files:
        print(f"  upload  {path}  ({os.path.getsize(path) // 1024} KB)  {caption}")
    for e in entries:
        if e["kind"] == "text":
            print(f"  text    {e['path']}  {e['caption']}")
    if pdf:
        print(f"  local only, never uploaded: {pdf}")
    if old:
        print(f"  note: {old}")
    if a.dry_run:
        print("(dry run: nothing uploaded, no comment posted)")
        return
    if a.kind not in HOSTS or not a.pr or not shutil.which({"github": "gh", "azure": "az", "gitlab": "glab"}[a.kind]):
        note("cannot post the comment on this host; drag the files above into the pull request yourself")
        return

    host = HOSTS[a.kind](a.repo, a.web, a.pr)
    digest = hashlib.sha256("\n".join(head + captions).encode())
    for path, _ in files:
        with open(path, "rb") as f:
            digest.update(f.read())
    for e in entries:
        if e["kind"] == "text":
            digest.update(read(e["path"]).encode())
    digest = digest.hexdigest()[:12]
    names_only = host.public() and not forced(home)
    have = host.comments()
    if any(v == f"{digest} full" or (names_only and v == f"{digest} text") for _, v, broken in have if not broken):
        note("the comment on this pull request is already up to date")
        return

    def send(shown, names, text_entries, kind, tmp):
        value = f"{digest} {kind}"
        marker = "" if a.kind == "azure" else f"<!-- unigent-proof:v1 {value} -->"
        body = body_of(head, shown, names, text_entries, marker)
        if a.kind == "azure":
            host.post(body, tmp, kind == "full", value)
        else:
            host.post(body, tmp, kind == "full")

    with tempfile.TemporaryDirectory(prefix="unigent-proof.") as tmp:
        posted, why = "", ""
        if names_only:
            why = "the repository is public (or its visibility is unknown) and the brief did not ask for proof by name"
        else:
            try:
                shown = host.upload(files, tmp)
                send(shown, captions, entries, "full", tmp)
                posted = "full"
            except (Failed, ValueError) as e:
                why = str(e)
        if a.kind == "github" and not names_only:   # gh can post the text and still fail an upload
            mine = [c for c in host.comments() if c[1] == f"{digest} full"]
            if any(not broken for _, _, broken in mine):
                posted = "full"
            else:
                for cid, _, _ in mine:
                    host.delete(cid)
                posted, why = "", why or "gh did not attach the files"
        if not posted:
            if any(v == f"{digest} text" for _, v, _ in have):
                note(f"files not uploaded ({why}); the comment already lists them")
                return
            # file names only, never local paths
            names = [f"{e['file']}: {e['caption']}" if e["caption"] else e["file"] for e in entries if e["kind"] != "text"]
            send([], names + ["The files are on the author's machine."], [] if names_only else entries, "text", tmp)
            note(f"files not uploaded ({why}); the comment lists their names. Drag them into the pull request to show them.")
        else:
            note("posted \"Screenshots for review\" on the pull request")
    # only our own marked comments, and only once the new one is in place
    for cid, value, broken in have:
        if value != f"{digest} {posted or 'text'}" or broken:
            try:
                host.delete(cid)
            except Failed as e:
                note(f"could not remove the older comment ({e})")


def main():
    ap = argparse.ArgumentParser(prog="unigent proof")
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("build")
    b.add_argument("folder")
    p = sub.add_parser("publish")
    for name in ("repo", "branch", "target", "kind", "web"):
        p.add_argument(f"--{name}", required=True)
    p.add_argument("--pr", default="")
    p.add_argument("--preview", default="")
    p.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    try:
        build(os.path.abspath(a.folder)) if a.cmd == "build" else publish(a)
    except Failed as e:
        sys.exit(f"proof: {e}")
    except Exception as e:   # never a traceback: a request object could hold a token
        sys.exit(f"proof: unexpected {type(e).__name__}")


if __name__ == "__main__":
    main()
