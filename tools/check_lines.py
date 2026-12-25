#!/usr/bin/env python3
"""Keeps scripts short (house rule 2 in CONTRIBUTING.md).

Fails when:
  - a .gd file under scripts/ or tests/ is longer than 400 lines,
  - a function has more than 40 lines of code.
Warns when a file is over the 250-line target.

A function's length is its lines of code, signature included. Blank lines and
comment-only lines are not counted, so nobody is punished for explaining something.

Usage: tools/check_lines.py [folder_or_file ...]     (default: scripts tests)
"""

from __future__ import annotations

import re
import sys

import gdsource

HARD_LIMIT = 400
SOFT_LIMIT = 250
FUNCTION_LIMIT = 40

_FUNC = re.compile(r"^([ \t]*)(?:static[ \t]+)?func[ \t]+(\w+)")


def function_lengths(text: str) -> list[tuple[int, str, int]]:
    """Returns (line, name, lines_of_code) for every named function in a script."""
    lines = gdsource.mask(text).split("\n")
    results: list[tuple[int, str, int]] = []
    depth = 0
    # The function being measured: [indent, first line, name, lines of code, in signature].
    current: list | None = None
    for number, line in enumerate(lines, start=1):
        at_statement_start = depth == 0
        stripped = line.strip()
        if stripped and at_statement_start:
            indent = len(line) - len(line.lstrip("\t "))
            if current is not None and not current[4] and indent <= current[0]:
                results.append((current[1], current[2], current[3]))
                current = None
            found = _FUNC.match(line)
            if found and current is None:
                current = [len(found.group(1)), number, found.group(2), 0, True]
        if stripped and current is not None:
            current[3] += 1
        depth += sum(line.count(c) for c in "([{") - sum(line.count(c) for c in ")]}")
        if current is not None and current[4] and depth == 0:
            # The signature ends on the line where its brackets close.
            current[4] = False
    if current is not None:
        results.append((current[1], current[2], current[3]))
    return results


def main(arguments: list[str]) -> int:
    files = gdsource.gd_files(arguments or gdsource.CODE_DIRS)
    failures: list[str] = []
    warnings: list[str] = []

    for path in files:
        text = gdsource.read(path)
        count = len(text.splitlines())
        if count > HARD_LIMIT:
            failures.append(f"{path}:1: {count} lines, over the {HARD_LIMIT}-line limit. Split it.")
        elif count > SOFT_LIMIT:
            warnings.append(f"{path}: {count} lines, over the {SOFT_LIMIT}-line target.")

        for line, name, length in function_lengths(text):
            if length > FUNCTION_LIMIT:
                failures.append(
                    f"{path}:{line}: {name}() has {length} lines of code, "
                    f"over the {FUNCTION_LIMIT}-line limit. Split it."
                )

    for message in warnings:
        print(f"warning: {message}")
    for message in failures:
        print(message)
    verdict = "FAILED" if failures else "ok"
    print(
        f"check_lines: {verdict} - {len(files)} files, {len(failures)} over a limit, "
        f"{len(warnings)} warnings"
    )
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
