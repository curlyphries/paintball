#!/usr/bin/env bash
# Rebuilds Godot's class and asset cache. Run after adding or renaming a script.
# Prints only real problems. Exits 1 if Godot didn't get through it, or if a script the game
# starts with doesn't parse. (tools/lint.sh reads all the others too.)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$("$HERE/godot.sh" --headless --import 2>&1)"
STATUS=$?
if [ "$STATUS" -eq 124 ]; then
	echo "import: not done after ${GODOT_TIMEOUT:-300}s. Give it longer: GODOT_TIMEOUT=900 tools/import.sh"
	exit 1
fi
PROBLEMS="$(printf '%s\n' "$OUT" | grep -E "SCRIPT ERROR|Parse Error|Failed to load script|Failed to create an autoload" || true)"
if [ -n "$PROBLEMS" ]; then
	printf '%s\n' "$PROBLEMS"
	exit 1
fi
# Godot never started, or gave up. What it said is the last thing in the output.
if [ "$STATUS" -ne 0 ]; then
	printf '%s\n' "$OUT" | tail -n 5
	echo "import: Godot ended with code $STATUS"
	exit 1
fi
echo "import ok"
