#!/usr/bin/env bash
# Checks that bots go and tag a team that sits in its own base shooting.
# Usage: tests/bots/camper.sh [map=arena] [team=3] [seconds=60] [campers=0]
# Exits 1 if the bots did not score in time or a script error was printed.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
OUT="$("$ROOT/tools/godot.sh" --headless --fixed-fps 60 res://tests/bots/camper_runner.tscn -- "$@" 2>&1)"
STATUS=$?
printf '%s\n' "$OUT" | grep -E "^\[(camper|menus)\]|SCRIPT ERROR" || true
if printf '%s\n' "$OUT" | grep -qE "SCRIPT ERROR"; then
	echo "[camper] FAILED: script errors printed"
	exit 1
fi
exit $STATUS
