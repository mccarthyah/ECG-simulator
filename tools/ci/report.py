#!/usr/bin/env python3
"""Publish CI logs as comments on the scratch issue (#2).

The GitHub Actions log endpoints are blocked from the sandbox that maintains
this repository, so the workflow calls this after each step that can fail. The
raw log then lands somewhere the maintainer (and the sandbox) can read.
Usage: report.py <label> <logfile>
"""
import json
import os
import sys
import urllib.request

REPO = "mccarthyah/ECG-simulator"
ISSUE = 2
MAX_CHARS = 60000


def main() -> int:
    label, path = sys.argv[1], sys.argv[2]
    token = os.environ.get("GITHUB_TOKEN", "")
    try:
        with open(path, "r", errors="replace") as handle:
            text = handle.read()[-MAX_CHARS:]
    except FileNotFoundError:
        text = "(log file missing)"
    text = text.replace("```", "'''")
    body = f"### CI report: {label}\n```\n{text}\n```"
    req = urllib.request.Request(
        f"https://api.github.com/repos/{REPO}/issues/{ISSUE}/comments",
        data=json.dumps({"body": body}).encode(),
        method="POST",
    )
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("Content-Type", "application/json")
    try:
        urllib.request.urlopen(req)
        print(f"reported {label} ({len(text)} chars)")
    except Exception as exc:  # noqa: BLE001
        print(f"report failed: {exc}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
