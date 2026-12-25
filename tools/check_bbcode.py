#!/usr/bin/env python3
"""Keeps other people's names from being read as formatting (house rule 20 in CONTRIBUTING.md).

A name that came from another player is only ever shown on a plain Label. A label with
formatting switched on would let a name draw a fake second line, or somebody else's
colour, so the HUD and the menus have none at all.

Fails when a script under scripts/ui/hud or scripts/ui/menus, or a scene under
scenes/ui or scenes/lobby.tscn, uses a formatted label: RichTextLabel, bbcode_enabled,
bbcode_text, append_text, parse_bbcode or push_* formatting calls.

Usage: tools/check_bbcode.py [folder_or_file ...]
       (default: scripts/ui/hud scripts/ui/menus scenes/ui scenes/lobby.tscn)
"""

from __future__ import annotations

import os
import re
import sys

import gdsource

DEFAULT_PATHS = ["scripts/ui/hud", "scripts/ui/menus", "scenes/ui", "scenes/lobby.tscn"]
EXTENSIONS = (".gd", ".tscn")

# What turns formatting on, or writes formatted text.
FORBIDDEN = [
    (re.compile(r"\bRichTextLabel\b"), "a RichTextLabel"),
    (re.compile(r"\bbbcode_enabled\b"), "bbcode_enabled"),
    (re.compile(r"\bbbcode_text\b"), "bbcode_text"),
    (re.compile(r"\.append_text\s*\("), "append_text()"),
    (re.compile(r"\.parse_bbcode\s*\("), "parse_bbcode()"),
    (re.compile(r"\.push_(color|bold|italics|font|font_size|meta|bgcolor|fgcolor)\s*\("), "a push_* call"),
]


def find_problems(text: str, is_script: bool) -> list[tuple[int, str]]:
    """Returns (line, what) for every use of a formatted label in one file."""
    # In a script, comments and the insides of strings are not code.
    source = gdsource.mask(text) if is_script else text
    problems: list[tuple[int, str]] = []
    for number, line in enumerate(source.split("\n"), start=1):
        for pattern, what in FORBIDDEN:
            if pattern.search(line):
                problems.append((number, what))
    return problems


def files_under(paths: list[str]) -> list[str]:
    found: list[str] = []
    for path in paths:
        if os.path.isfile(path):
            found.append(path)
            continue
        for folder, _dirs, names in os.walk(path):
            for name in sorted(names):
                if name.endswith(EXTENSIONS):
                    found.append(os.path.join(folder, name))
    return sorted(found)


def main(argv: list[str]) -> int:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    os.chdir(root)
    paths = argv[1:] or DEFAULT_PATHS
    files = files_under(paths)
    failures = 0
    for path in files:
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        for number, what in find_problems(text, path.endswith(".gd")):
            print(f"{path}:{number}: {what}. Show other people's names on a plain Label.")
            failures += 1
    if failures:
        print(f"check_bbcode: FAILED, {failures} formatted label(s) in {len(files)} files")
        return 1
    print(f"check_bbcode: ok, {len(files)} files, no formatted labels")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
