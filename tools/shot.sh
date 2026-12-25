#!/usr/bin/env bash
# Takes screenshots of a scene on a hidden display, so nothing pops up on screen.
# Usage: tools/shot.sh scene=res://scenes/match.tscn at=4,9 out=.shots/match [mode=tdm] [map=arena] [bots_only=1]
# `out` is a path prefix inside the project folder. Needs xvfb-run.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
mkdir -p "$ROOT/.shots"
ARGS=()
for a in "$@"; do
	case "$a" in
		out=*) ARGS+=("out=$ROOT/${a#out=}") ;;
		*) ARGS+=("$a") ;;
	esac
done
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 1280x720x24" \
	"$HERE/godot.sh" --rendering-driver opengl3 --resolution 1280x720 res://tests/shots/shot_runner.tscn -- "${ARGS[@]}" 2>&1 \
	| grep -E "^\[shot\]|SCRIPT ERROR|ERROR:" | grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
