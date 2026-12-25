#!/usr/bin/env bash
# Takes the small marker pictures the cards show, on a hidden display, then imports them.
# Usage: scenes/markers/icon_shots.sh
# Writes assets/ui/marker_icons/<key>.png for every marker in the catalog. Run it again
# whenever a marker's model changes. Needs xvfb-run.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 1280x720x24" \
	"$ROOT/tools/godot.sh" --rendering-driver opengl3 --resolution 1280x720 \
	res://scenes/markers/icon_shots.tscn 2>&1 \
	| grep -E "^\[markers\]|SCRIPT ERROR|ERROR:|WARNING:" \
	| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc|XCreateIC|V-Sync" || true
"$ROOT/tools/import.sh"
