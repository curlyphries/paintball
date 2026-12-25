#!/usr/bin/env python3
"""Enforces the "May use" column of the folder table in docs/code.md (house rules 3 and 4).

Each folder under scripts/ is a layer. A script may only name classes from the layers
its own layer is allowed to use. On top of that, scripts/core/ may not touch nodes, the
scene tree or the autoloads.

How it works: it collects every `class_name X` under scripts/, then looks for those
names in each script (comments and strings ignored) and checks where each one lives.
It also reads `res://scripts/<folder>/...` paths, so a preload cannot dodge the rule.

Usage: tools/check_layers.py [folder_or_file ...]     (default: every layer folder)
"""

from __future__ import annotations

import re
import sys

import gdsource

# --- The rules. This block mirrors the table in docs/code.md: change them together. ---

# Layer name -> the other layers it may use. A layer may always use itself.
MAY_USE = {
    "data": set(),
    "core": {"data"},
    "context": {"data", "core", "actors", "map", "match"},
    "actors": {"data", "core", "context"},
    "brains": {"data", "core", "context", "actors", "input", "map"},
    "input": {"data"},
    "map": {"data", "core", "actors"},
    "match": {"data", "core", "context", "actors", "brains", "input", "map"},
    "net": {"data", "core", "context", "actors", "brains", "input", "map", "match"},
    "audio": {"data", "core", "context", "actors", "brains", "input", "map", "match", "net"},
    "ui": {
        "data", "core", "context", "actors", "brains", "input", "map", "match", "net", "audio",
    },
}

# (layer, used layer) -> the only classes it may take from there.
# docs/code.md: map may use "actors (only Navigator)".
ONLY_CLASSES = {
    ("map", "actors"): {"Navigator"},
}

# (layer, used layer) pairs where the name may appear as a type but nothing on it may be
# called. docs/code.md: context may use "type names from actors and match".
TYPE_NAMES_ONLY = {("context", "actors"), ("context", "match")}

# Layers that may load a script from a layer above them by its res:// path. Match wires
# one match together, so it plugs in the net sync, audio and debug overlays this way
# without ever naming their types (see the comment at the top of scripts/match/match.gd).
# Everywhere else a path to a forbidden layer's script is a violation like any other.
MAY_LOAD_BY_PATH = {"match"}

# House rule 4: scripts/core/ has no nodes, no scene tree and no autoloads.
CORE_BANNED = {
    r"\bNode(?:2D|3D)?\b": "a node type",
    r"\bSceneTree\b": "the scene tree",
    r"\bget_tree\b": "the scene tree",
    r"\bEngine\s*\.\s*get_main_loop\b": "the scene tree",
    r"\bGameSettings\b": "an autoload",
    r"\bNetworkManager\b": "an autoload",
}
# What a core script may extend, besides another core or data class.
CORE_BASES = {"RefCounted", "Resource", "Object"}

# Scripts directly in scripts/ stand outside the layers: the two autoloads, the main menu,
# the room screen and how a map looks (map_*.gd). They may use anything, so they are not
# checked. A layer that names one of their classes gets a warning.
TOP = "top"

# --- End of the rules. ---

_CLASS_NAME = re.compile(r"^class_name[ \t]+(\w+)", re.MULTILINE)
_EXTENDS = re.compile(r"^extends[ \t]+(\w+)", re.MULTILINE)
_WORD = re.compile(r"(?<![\w.])[A-Z]\w*")
_SCRIPT_PATH = re.compile(r"res://scripts/(\w+)/[\w/]*\.gd")


def layer_of(path: str) -> str:
    """The layer a script belongs to, TOP for one directly in scripts/, or "" outside it."""
    parts = path.split("/")
    if parts[0] != "scripts":
        return ""
    if len(parts) == 2:
        return TOP
    return parts[1] if parts[1] in MAY_USE else "?" + parts[1]


def class_map() -> dict[str, str]:
    """Every global class name under scripts/ and the file that declares it."""
    classes: dict[str, str] = {}
    for path in gdsource.gd_files(["scripts"]):
        for found in _CLASS_NAME.finditer(gdsource.mask(gdsource.read(path))):
            classes[found.group(1)] = path
    return classes


def _allowed_list(layer: str) -> str:
    allowed = sorted(MAY_USE[layer])
    return ", ".join(allowed) if allowed else "nothing outside itself"


def _use_problem(layer: str, used_layer: str, what: str) -> str:
    return f"{layer} may not use {what}. {layer} may use: {_allowed_list(layer)}"


def check(path: str, classes: dict[str, str]) -> tuple[list[str], list[str]]:
    """Returns (violations, warnings) for one script, each as "file:line: message"."""
    layer = layer_of(path)
    violations: list[str] = []
    warnings: list[str] = []
    if layer in ("", TOP):
        return violations, warnings
    if layer.startswith("?"):
        folder = layer[1:]
        violations.append(
            f"{path}:1: scripts/{folder}/ is not a layer. Add it to the table in docs/code.md "
            f"and to MAY_USE in tools/check_layers.py first"
        )
        return violations, warnings

    text = gdsource.read(path)
    masked = gdsource.mask(text)
    for number, line in enumerate(masked.split("\n"), start=1):
        for found in _WORD.finditer(line):
            name = found.group(0)
            home = classes.get(name)
            if home is None or home == path:
                continue
            used_layer = layer_of(home)
            where = f"{used_layer} class '{name}' ({home})"
            if used_layer == layer:
                continue
            if used_layer == TOP:
                warnings.append(f"{path}:{number}: uses '{name}' ({home}), which has no layer")
            elif used_layer not in MAY_USE[layer]:
                violations.append(f"{path}:{number}: {_use_problem(layer, used_layer, where)}")
            elif name not in ONLY_CLASSES.get((layer, used_layer), {name}):
                only = ", ".join(sorted(ONLY_CLASSES[(layer, used_layer)]))
                violations.append(
                    f"{path}:{number}: {layer} may only use {only} from {used_layer}, "
                    f"not '{name}' ({home})"
                )
            elif (layer, used_layer) in TYPE_NAMES_ONLY:
                after = line[found.end() :]
                if re.match(r"\s*\.\s*\w+\s*\(", after):
                    violations.append(
                        f"{path}:{number}: {layer} may name {where} as a type "
                        f"but may not call it"
                    )
        if layer == "core":
            for pattern, what in CORE_BANNED.items():
                hit = re.search(pattern, line)
                if hit:
                    violations.append(
                        f"{path}:{number}: core may not touch {what} ('{hit.group(0)}'). "
                        f"core is rules and maths only"
                    )

    # Paths in strings: a preload or load of a script is a use of its layer too.
    for number, line in enumerate(text.split("\n"), start=1):
        for found in _SCRIPT_PATH.finditer(line):
            used_layer = found.group(1)
            if layer in MAY_LOAD_BY_PATH or used_layer not in MAY_USE:
                continue
            if used_layer != layer and used_layer not in MAY_USE[layer]:
                where = f"{used_layer} script {found.group(0)}"
                violations.append(f"{path}:{number}: {_use_problem(layer, used_layer, where)}")

    if layer == "core":
        base = _EXTENDS.search(masked)
        if base is not None:
            name = base.group(1)
            home_layer = layer_of(classes.get(name, ""))
            if name not in CORE_BASES and home_layer not in ("core", "data"):
                number = gdsource.line_of(masked, base.start())
                violations.append(
                    f"{path}:{number}: core scripts extend RefCounted, Resource or another "
                    f"core class, not '{name}'"
                )
    return violations, warnings


def main(arguments: list[str]) -> int:
    classes = class_map()
    files = gdsource.gd_files(arguments or ["scripts"])
    violations: list[str] = []
    warnings: list[str] = []
    checked = 0
    for path in files:
        if layer_of(path) not in ("", TOP):
            checked += 1
        found, soft = check(path, classes)
        violations.extend(found)
        warnings.extend(soft)
    for message in warnings:
        print(f"warning: {message}")
    for message in violations:
        print(message)
    verdict = "FAILED" if violations else "ok"
    print(
        f"check_layers: {verdict} - {checked} files in {len(MAY_USE)} layers, "
        f"{len(violations)} violations, {len(warnings)} warnings"
    )
    return 1 if violations else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
