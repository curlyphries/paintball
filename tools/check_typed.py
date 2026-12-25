#!/usr/bin/env python3
"""Checks that the code is fully typed (house rule 14 in CONTRIBUTING.md).

Flags:
  - `var name = value` and bare `var name`     (no type and no `:=`)
  - a function or lambda parameter with no type
  - a function or lambda with no return type   (`-> Type`)
  - `for x in ...` with no type on the loop variable

It reads the scripts as text. Comments and strings are ignored and signatures may run
over several lines. To let one line through, end it with:   # typed: ignore

Usage: tools/check_typed.py [folder_or_file ...]     (default: scripts tests)
"""

from __future__ import annotations

import re
import sys

import gdsource

_IGNORE = re.compile(r"#\s*typed:\s*ignore")
_VAR = re.compile(
    r"^[ \t]*(?:@\w+(?:\([^)\n]*\))?[ \t]*)*(?:static[ \t]+)?var[ \t]+(\w+)[ \t]*([^\n]*)$",
    re.MULTILINE,
)
_FOR = re.compile(r"^[ \t]*for[ \t]+(\w+)[ \t]+in\b", re.MULTILINE)
_FUNC = re.compile(r"\bfunc\b[ \t]*(\w+)?[ \t]*\(")
_PARAM = re.compile(r"^(\w+)\s*(.*)$", re.DOTALL)


def _var_problems(masked: str) -> list[tuple[int, int, str]]:
    problems: list[tuple[int, int, str]] = []
    for found in _VAR.finditer(masked):
        name, rest = found.group(1), found.group(2).strip()
        # `var x: int`, `var x: int = 1`, `var x := 1` and `var x: = 1` all carry a type.
        typed = rest.startswith(":") and rest[1:].strip() != ""
        if not typed:
            line = gdsource.line_of(masked, found.start(1))
            problems.append((line, line, f"variable '{name}' has no type (use ': Type' or ':=')"))
    return problems


def _for_problems(masked: str) -> list[tuple[int, int, str]]:
    problems: list[tuple[int, int, str]] = []
    for found in _FOR.finditer(masked):
        line = gdsource.line_of(masked, found.start(1))
        name = found.group(1)
        message = f"loop variable '{name}' has no type (for {name}: Type in ...)"
        problems.append((line, line, message))
    return problems


def _func_problems(masked: str) -> list[tuple[int, int, str]]:
    problems: list[tuple[int, int, str]] = []
    for found in _FUNC.finditer(masked):
        open_index = found.end() - 1
        close_index = gdsource.matching_close(masked, open_index)
        if close_index == -1:
            continue
        label = f"function '{found.group(1)}'" if found.group(1) else "lambda"
        last = gdsource.line_of(masked, close_index)
        position = open_index + 1
        for raw in gdsource.split_top_level(masked[open_index + 1 : close_index]):
            start = position + len(raw) - len(raw.lstrip())
            position += len(raw) + 1
            parsed = _PARAM.match(raw.strip().removeprefix("...").strip())
            if parsed is None:
                continue
            name, rest = parsed.group(1), parsed.group(2).strip()
            if not (rest.startswith(":") and rest[1:].strip() != ""):
                line = gdsource.line_of(masked, start)
                problems.append((line, last, f"parameter '{name}' of {label} has no type"))
        tail = masked[close_index + 1 : close_index + 40].lstrip(" \t\\\n")
        if not tail.startswith("->"):
            problems.append((last, last, f"{label} has no return type (add '-> Type' or '-> void')"))
    return problems


def check(path: str) -> list[str]:
    text = gdsource.read(path)
    masked = gdsource.mask(text)
    lines = text.split("\n")
    messages: list[tuple[int, str]] = []
    found = _var_problems(masked) + _for_problems(masked) + _func_problems(masked)
    for line, last, message in found:
        # The escape may sit on the line itself or on the closing line of a long signature.
        span = lines[line - 1 : last]
        if any(_IGNORE.search(physical) for physical in span):
            continue
        messages.append((line, message))
    return [f"{path}:{line}: {message}" for line, message in sorted(set(messages))]


def main(arguments: list[str]) -> int:
    files = gdsource.gd_files(arguments or gdsource.CODE_DIRS)
    problems: list[str] = []
    for path in files:
        problems.extend(check(path))
    for problem in problems:
        print(problem)
    verdict = "FAILED" if problems else "ok"
    print(f"check_typed: {verdict} - {len(files)} files, {len(problems)} untyped declarations")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
