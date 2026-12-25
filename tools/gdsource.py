"""Small helpers shared by the check scripts beside this file.

They read GDScript as text. Nothing here parses the language properly: it only hides
comments and the insides of strings so a regex does not trip over them.
"""

from __future__ import annotations

import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

# The folders every checker reads. GUT in addons/ is somebody else's code, so it is left out.
CODE_DIRS = ["scripts", "tests"]

_NOT_NEWLINE = re.compile(r"[^\n]")


def mask(text: str) -> str:
    """Returns text of the same length with comments and string contents blanked out.

    Line breaks and string quotes stay where they were, so line numbers and columns in
    the result match the file.
    """
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == "#":
            end = text.find("\n", i)
            end = n if end == -1 else end
            out.append(" " * (end - i))
            i = end
        elif ch in "\"'":
            delim = ch * 3 if text.startswith(ch * 3, i) else ch
            j = i + len(delim)
            closed = False
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text.startswith(delim, j):
                    closed = True
                    break
                if len(delim) == 1 and text[j] == "\n":
                    break
                j += 1
            j = min(j, n)
            body = text[i + len(delim) : j]
            out.append(delim + _NOT_NEWLINE.sub(" ", body) + (delim if closed else ""))
            i = j + (len(delim) if closed else 0)
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def line_of(text: str, index: int) -> int:
    """The 1-based line number of a character position."""
    return text.count("\n", 0, index) + 1


def matching_close(text: str, open_index: int) -> int:
    """Position of the bracket that closes the one at open_index, or -1."""
    pairs = {"(": ")", "[": "]", "{": "}"}
    depth = 0
    for i in range(open_index, len(text)):
        ch = text[i]
        if ch in pairs:
            depth += 1
        elif ch in ")]}":
            depth -= 1
            if depth == 0:
                return i
    return -1


def split_top_level(text: str, separator: str = ",") -> list[str]:
    """Splits on a separator, ignoring any that sit inside brackets."""
    parts: list[str] = []
    depth = 0
    start = 0
    for i, ch in enumerate(text):
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == separator and depth == 0:
            parts.append(text[start:i])
            start = i + 1
    parts.append(text[start:])
    return parts


def gd_files(folders: list[str]) -> list[str]:
    """Every .gd file under the given folders, as sorted paths relative to the repo."""
    found: list[str] = []
    for folder in folders:
        top = os.path.join(ROOT, folder)
        if os.path.isfile(top) and top.endswith(".gd"):
            found.append(os.path.relpath(top, ROOT))
            continue
        for directory, subdirs, names in os.walk(top):
            # tests/tmp_* folders are throwaway probes, not code that ships.
            subdirs[:] = sorted(d for d in subdirs if not d.startswith((".", "tmp_")))
            for name in sorted(names):
                if name.endswith(".gd"):
                    found.append(os.path.relpath(os.path.join(directory, name), ROOT))
    return sorted(set(found))


def read(path: str) -> str:
    with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
        return handle.read()
