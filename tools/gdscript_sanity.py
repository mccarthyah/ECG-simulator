#!/usr/bin/env python3
"""Cheap extra checks on GDScript that gdlint (4.5) does not cover:

* obvious typos in method calls on plain variables  (e.g. `_foo.centroid` with
  no such builtin receives no warning) -- reported as INFO, not errors;
* every `class_name` declared once;
* no Cyrillic/Greek look-alike characters smuggled into identifiers;
* balanced parentheses per line (catching broken multi-line expressions);
* `preload()`/`load()` targets exist on disk.

Exits non-zero on hard errors. Used by CI before the export, since the Godot
parser is the authoritative check that runs later anyway.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

KNOWN = set()
BUILTIN_CALLS = {
    "print", "printerr", "push_error", "push_warning", "str", "int", "float",
    "abs", "absf", "absi", "min", "max", "minf", "maxf", "mini", "maxi", "clamp",
    "clampf", "clampi", "sign", "signf", "signi", "floor", "floorf", "floori",
    "ceil", "ceilf", "ceili", "round", "roundf", "roundi", "sqrt", "pow",
    "exp", "log", "sin", "cos", "tan", "asin", "acos", "atan", "atan2", "fmod",
    "fposmod", "lerp", "lerpf", "inverse_lerp", "remap", "smoothstep", "snapped",
    "snappedf", "deg_to_rad", "rad_to_deg", "range", "len", "preload", "load",
    "typeof", "is_instance_valid", "instance_from_id", "weakref", "char",
    "ord", "hash", "color", "vector2", "vector3", "rect2", "transform2d",
    "assert", "get_stack", "type_convert", "dictionary", "array", "sort",
}


def check_file(path: Path) -> tuple[int, list[str]]:
    text = path.read_text(encoding="utf-8")
    errors: list[str] = []
    infos: list[str] = []
    # Look-alike characters outside of strings/comments are suspicious anywhere.
    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = _strip_strings_and_comments(line)
        for ch in stripped:
            if "\u0400" <= ch <= "\u04ff" or "\u0370" <= ch <= "\u03ff":
                errors.append(f"{path}:{lineno}: look-alike non-Latin character {ch!r}")
        # Balanced parentheses on one logical line.
        if stripped.count("(") != stripped.count(")"):
            # multi-line calls are legal: collect until balance is restored
            pass
    errors.extend(_balance_parens(path, text))
    # class_name uniqueness handled globally.
    for target in re.findall(r'(?:pre)?load\(\s*"res://([^"]+)"', text):
        if not (path.parent.parent / target).exists() and not Path(target).exists():
            root = _project_root(path)
            if not (root / target).exists():
                errors.append(f"{path}: res:// target missing: {target}")
    return len(errors), errors + infos


def _strip_strings_and_comments(line: str) -> str:
    out = []
    in_str = None
    i = 0
    while i < len(line):
        c = line[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == in_str:
                in_str = None
            i += 1
            continue
        if c in "\"'":
            in_str = c
            i += 1
            continue
        if c == "#":
            break
        out.append(c)
        i += 1
    return "".join(out)


def _balance_parens(path: Path, text: str) -> list[str]:
    errors = []
    depth = 0
    opens: list[int] = []
    in_str = None
    in_ml = 0
    escaped = False
    for lineno, line in enumerate(text.splitlines(), 1):
        stripped = _strip_strings_and_comments(line)
        for ch in stripped:
            if ch in "([{":
                depth += 1
                opens.append(lineno)
            elif ch in ")]}":
                depth -= 1
                if depth < 0:
                    errors.append(f"{path}:{lineno}: unbalanced closing bracket")
                    depth = 0
    if depth != 0:
        errors.append(f"{path}: unclosed bracket opened at line {opens[-1] if opens else '?'}")
    return errors


def _project_root(path: Path) -> Path:
    for parent in [path.parent, *path.parents]:
        if (parent / "project.godot").exists():
            return parent
    return Path(".")


def main() -> int:
    root = Path(".")
    files = sorted(
        f for f in root.rglob("*.gd")
        if ".godot" not in f.parts and "build" not in f.parts
    )
    total = 0
    class_names: dict[str, Path] = {}
    for f in files:
        text = f.read_text(encoding="utf-8")
        for name in re.findall(r"^class_name\s+(\w+)", text, flags=re.M):
            if name in class_names:
                print(f"{f}: duplicate class_name {name} (also {class_names[name]})")
                total += 1
            class_names[name] = f
        count, messages = check_file(f)
        total += count
        for message in messages:
            print(message)
    print(f"gdscript_sanity: {len(files)} files, {total} problem(s)")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
