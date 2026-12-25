#!/usr/bin/env bash
# Runs the walk of the room screen on a hidden display and saves a picture of each state.
# Usage: tests/menus/room_shots.sh out=.shots/room [only=outside|host|guest] [size=1280x720]
# `out` is a path prefix inside the project folder. Needs xvfb-run.
# It exits 0 only when the walk said PASS (tests/ui/hidden_walk.sh has the why and the time limit).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$HERE/../ui/hidden_walk.sh" "res://tests/menus/room_guests_walk_runner.tscn" shots \
	'^\[menus\]|^\[hud\] (FAIL|saved)|SCRIPT ERROR|ERROR:' "$@"
