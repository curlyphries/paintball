#!/usr/bin/env bash
# Stages a tag in a real match on a hidden display and saves pictures of the puff of
# paint a tagged body vanishes in and the one it comes back in, somewhere new or at its base.
# Usage: tests/match/poof_shots.sh out=.shots/poof [map=courtyard] [mode=tdm] [tagged=base]
# `out` is a path prefix inside the project folder. Needs xvfb-run.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
mkdir -p "$ROOT/.shots"
ARGS=()
for a in "$@"; do
	case "$a" in
		out=*) ARGS+=("out=$ROOT/${a#out=}") ;;
		*) ARGS+=("$a") ;;
	esac
done
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 1280x720x24" \
	"$ROOT/tools/godot.sh" --rendering-driver opengl3 --resolution 1280x720 res://tests/match/poof_shots.tscn -- "${ARGS[@]}" 2>&1 \
	| grep -E "^\[(poof|menus)\]|SCRIPT ERROR|ERROR:" | grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
