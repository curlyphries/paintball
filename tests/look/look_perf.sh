#!/usr/bin/env bash
# Times frames in a bots-only match on a hidden display, to compare the look before and after.
# Usage: tests/look/look_perf.sh [map=courtyard] [warm=4] [seconds=8] [graphics=low|medium|high]
#        [msaa=0|1|2] [shadows=0|1] [glow=0|1] [shot=.shots/name.png]
# `shot` is a path inside the project folder.
# The hidden display draws in software, so the numbers are far slower than a real graphics
# card. They are only good for comparing one run with another on the same machine.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
mkdir -p "$ROOT/.shots"
ARGS=()
for a in "$@"; do
	case "$a" in
		shot=*) ARGS+=("shot=$ROOT/${a#shot=}") ;;
		*) ARGS+=("$a") ;;
	esac
done
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 1280x720x24" \
	"$ROOT/tools/godot.sh" --rendering-driver opengl3 --resolution 1280x720 --disable-vsync \
	res://tests/look/look_perf.tscn -- "${ARGS[@]}" 2>&1 \
	| grep -E "^\[perf\]|SCRIPT ERROR|ERROR:" | grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
