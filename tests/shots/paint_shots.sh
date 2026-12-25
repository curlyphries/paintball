#!/usr/bin/env bash
# Fires real paintballs at a corner, a crate edge, a thin post, a railing and open ground on
# a hidden display and saves a picture of each, for looking at how paint lands on things.
# Usage: tests/shots/paint_shots.sh out=.shots/paint [size=1280x720]
# `out` is a path prefix inside the project folder. Needs xvfb-run.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
mkdir -p "$ROOT/.shots"
SIZE="1280x720"
ARGS=()
for a in "$@"; do
	case "$a" in
		out=*) ARGS+=("out=$ROOT/${a#out=}") ;;
		size=*) SIZE="${a#size=}" ;;
		*) ARGS+=("$a") ;;
	esac
done
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 ${SIZE}x24" \
	"$ROOT/tools/godot.sh" --rendering-driver opengl3 --resolution "$SIZE" res://tests/shots/paint_shots.tscn -- "${ARGS[@]}" 2>&1 \
	| grep -E "^\[paint\]|SCRIPT ERROR|ERROR:|WARNING:" | grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
