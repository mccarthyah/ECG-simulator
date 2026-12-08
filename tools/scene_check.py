#!/usr/bin/env python3
"""Strict validator for hand-written Godot 4 .tscn/.tres files.

Catches the typo class that gdlint cannot see: malformed section headers,
key/value lines, and dangling ExtResource/SubResource references, before the
web export in CI. Not a full Godot parser.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

HEADER_RE = re.compile(r"^\[(gd_scene|gd_resource|resource|sub_resource|ext_resource|node|connection)\b")
EXT_RES_RE = re.compile(r'\[ext_resource[^\]]*\bid="([^"]+)"')
SUB_RES_RE = re.compile(r'\[sub_resource[^\]]*\bid="([^"]+)"')
NODE_RE = re.compile(r'\[node name="([^"]+)"(?: type="([^"]+)")?(?: parent="([^"]*)")?[^\]]*\]')
REF_RE = re.compile(r'(?:ExtResource|SubResource)\(\s*"([^"]+)"\s*\)')
KEY_RE = re.compile(r"^[A-Za-z0-9_./:@]+(\[[^\]]*\])?\s*=")


def check_file(path: Path) -> int:
    text = path.read_text(encoding="utf-8")
    errors = 0
    ext_ids, sub_ids = set(), set()
    open_section = None

    def fail(lineno: int, msg: str) -> None:
        nonlocal errors
        print(f"{path}:{lineno}: error: {msg}")
        errors += 1

    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith(";"):
            continue
        if line.startswith("["):
            m = HEADER_RE.match(line)
            if not m:
                fail(lineno, f"unknown section header: {line[:70]}")
                open_section = None
                continue
            open_section = m.group(1)
            if open_section == "ext_resource":
                mid = EXT_RES_RE.search(line)
                if not mid:
                    fail(lineno, "ext_resource without id")
                else:
                    ext_ids.add(mid.group(1))
            elif open_section == "sub_resource":
                mid = SUB_RES_RE.search(line)
                if not mid:
                    fail(lineno, "sub_resource without id")
                else:
                    sub_ids.add(mid.group(1))
            elif open_section == "node":
                if not NODE_RE.match(line):
                    fail(lineno, "malformed node header")
            continue
        if open_section in ("ext_resource", "sub_resource", "node", "connection") and not KEY_RE.match(line):
            fail(lineno, f"not a key=value line: {line[:70]}")

    if not text.lstrip().startswith(("[gd_scene", "[gd_resource")):
        fail(1, "file must start with [gd_scene] or [gd_resource]")

    for lineno, line in enumerate(text.splitlines(), 1):
        for ref in REF_RE.findall(line):
            if ref not in ext_ids and ref not in sub_ids:
                fail(lineno, f"reference to unknown resource id {ref!r}")
    return errors


def main(argv: list[str]) -> int:
    roots = [Path(a) for a in argv[1:]] or [Path(".")]
    files = []
    for root in roots:
        files.extend(sorted(root.rglob("*.tscn")))
        files.extend(sorted(root.rglob("*.tres")))
    files = [f for f in files if ".godot" not in f.parts and "build" not in f.parts]
    if not files:
        print("scene_check: no .tscn/.tres files found")
        return 0
    total = sum(check_file(f) for f in files)
    if total:
        print(f"scene_check: {total} error(s)")
        return 1
    print(f"scene_check: {len(files)} file(s) OK")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
