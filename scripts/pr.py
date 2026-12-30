#!/usr/bin/env python3
"""Helpers for `unigent pr` (stdlib only).

  pr.py host <remote-url> <branch> <target>   kind (github|azure|gitlab|unknown), web URL of the repo, and the
                                              page that opens a pull request, one "key=value" per line
  pr.py body <result.md> [<handoff.md>]       title on line 1, then the description (secrets masked)
  pr.py parse <kind> <json>                   first PR in a host's JSON: "id<TAB>url<TAB>state", state one of
                                              clean|conflict|unknown (nothing when the JSON holds no PR)
The host is read from the remote URL, never assumed; credentials in a URL are dropped.
"""
import json
import os
import re
import sys
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "hooks"))


def split_url(url):
    """(host, path) of an https://, ssh:// or scp-style (user@host:path) remote URL; credentials dropped."""
    url = url.strip()
    m = re.match(r"^[a-z+]+://(?:[^@/]*@)?([^/:]+)(?::\d+)?/(.*)$", url, re.I)
    if not m:
        m = re.match(r"^(?:[^@/]+@)?([^/:]+):(.*)$", url)
    if not m:
        return "", ""
    return m.group(1).lower(), re.sub(r"\.git$", "", m.group(2).strip("/"))


def host_info(url, branch, target):
    host, path = split_url(url)
    q = urllib.parse.quote
    kind, web, compare = "unknown", "", ""
    if host == "dev.azure.com" or host == "ssh.dev.azure.com" or host.endswith(".visualstudio.com"):
        kind = "azure"
        parts = path.split("/")
        if parts and parts[0] == "v3":                       # ssh: v3/<org>/<project>/<repo>
            parts = parts[1:]
            org, proj, repo = (parts + ["", "", ""])[:3]
            web = f"https://dev.azure.com/{org}/{proj}/_git/{repo}"
        elif host.endswith(".visualstudio.com"):             # https://<org>.visualstudio.com/<project>/_git/<repo>
            web = f"https://{host}/{path}"
        else:                                                # https://dev.azure.com/<org>/<project>/_git/<repo>
            web = f"https://dev.azure.com/{path}"
        compare = f"{web}/pullrequestcreate?sourceRef={q(branch)}&targetRef={q(target)}"
    elif "gitlab" in host:
        kind = "gitlab"
        web = f"https://{host}/{path}"
        compare = (f"{web}/-/merge_requests/new?merge_request%5Bsource_branch%5D={q(branch)}"
                   f"&merge_request%5Btarget_branch%5D={q(target)}")
    elif host == "github.com" or host.startswith("github.") or ".github." in host or host.endswith(".ghe.com"):
        kind = "github"                                      # github.com and GitHub Enterprise (Server or Cloud)
        web = f"https://{host}/{path}"
        compare = f"{web}/compare/{q(target, safe='/')}...{q(branch, safe='/')}?expand=1"
    elif host:
        web = f"https://{host}/{path}"
    return {"kind": kind, "host": host, "web": web, "compare": compare}


SECTIONS = ("Status", "Summary", "Evidence", "Files changed", "Branch", "Verify", "Question", "Open questions",
            "Next step", "Lesson candidate")


def sections(text):
    """{name: value} of a result.md: a "Name:" line starts a section that runs to the next known name."""
    out, cur = {}, None
    for line in text.splitlines():
        m = re.match(r"^[ \t>*_-]*(" + "|".join(re.escape(s) for s in SECTIONS + ("Deploy (live changes only)", "Deploy"))
                     + r")[*_]*\s*:[*_]*\s*(.*)$", line, re.I)
        if m:
            cur = m.group(1).lower()
            out[cur] = m.group(2).strip()
        elif cur:
            out[cur] += "\n" + line
    return {k: v.strip() for k, v in out.items()}


def build_body(result, handoff, branch):
    """(title, description) from a task's result.md (and handoff.md for live-change steps); "" title when the
    result does not describe this branch."""
    from hook import scrub
    r = sections(result)
    named = r.get("branch", "")
    if branch and named and branch not in named:
        return "", ""
    summary = re.sub(r"[ \t]*\n[ \t]*", " ", r.get("summary", "")).strip()
    first = re.split(r"(?<=[.!?])\s", summary, maxsplit=1)[0].rstrip(".")
    title = first if len(first) <= 100 else first[:97].rsplit(" ", 1)[0] + "..."
    parts = []
    if summary:
        parts.append("## Summary\n\n" + summary)
    if r.get("evidence"):
        parts.append("## Evidence\n\n" + r["evidence"])
    if r.get("verify"):
        parts.append("## Verify\n\n" + r["verify"])
    live = sections(handoff or "").get("deploy (live changes only)", "") or sections(handoff or "").get("deploy", "")
    if live and not re.match(r"^(none|n/?a|-|no)\b", live, re.I):
        parts.append("## Live change\n\n" + live)
    return scrub(title), scrub("\n\n".join(parts))


def parse_pr(kind, raw):
    try:
        data = json.loads(raw)
    except ValueError:
        return None
    if isinstance(data, list):
        if not data:
            return None
        data = data[0]
    if not isinstance(data, dict) or not data:
        return None
    if kind == "github":
        pid, url = data.get("number"), data.get("url", "")
        m = str(data.get("mergeable", "")).upper()
        state = "clean" if m == "MERGEABLE" else "conflict" if m == "CONFLICTING" else "unknown"
    elif kind == "azure":
        pid, url = data.get("pullRequestId"), data.get("url", "")
        m = str(data.get("mergeStatus", "")).lower()
        state = "clean" if m == "succeeded" else "conflict" if m == "conflicts" else "unknown"
    else:
        pid, url = data.get("iid"), data.get("web_url", "")
        m = str(data.get("detailed_merge_status", "")).lower()
        state = "conflict" if data.get("has_conflicts") or m in ("conflict", "broken_status") else \
            "clean" if m in ("mergeable", "can_be_merged") else "unknown"
    if pid is None:
        return None
    return f"{pid}\t{url}\t{state}"


def main(a):
    if len(a) >= 5 and a[1] == "host":
        for k, v in host_info(a[2], a[3], a[4]).items():
            print(f"{k}={v}")
    elif len(a) >= 3 and a[1] == "body":
        res = open(a[2], encoding="utf-8", errors="replace").read()
        han = open(a[3], encoding="utf-8", errors="replace").read() if len(a) > 3 and os.path.isfile(a[3]) else ""
        branch = os.environ.get("PR_BRANCH", "")
        title, body = build_body(res, han, branch)
        print(title)
        print(body)
    elif len(a) >= 4 and a[1] == "parse":
        r = parse_pr(a[2], a[3])
        if r:
            print(r)
    else:
        sys.exit("usage: pr.py host|body|parse ...")


if __name__ == "__main__":
    main(sys.argv)
