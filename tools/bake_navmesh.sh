#!/usr/bin/env bash
# Bakes the walkable mesh of a map and saves it as scenes/maps/nav/<map>.tres.
# Usage: tools/bake_navmesh.sh <map_key|all>     (run it again after moving anything solid)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$("$HERE/godot.sh" --headless --fixed-fps 60 res://tests/maps/bake_runner.tscn -- "map=${1:-all}" 2>&1)"
STATUS=$?
printf '%s\n' "$OUT" | grep -E "^\[bake\]|SCRIPT ERROR|ERROR:|WARNING:" \
	| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID allocations|RenderingServer meshes" || true
if printf '%s\n' "$OUT" | grep -qE "SCRIPT ERROR"; then
	echo "[bake] FAILED: script errors printed"
	exit 1
fi
exit $STATUS
