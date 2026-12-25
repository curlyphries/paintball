#!/usr/bin/env bash
# Walks the HUD through every state on a hidden display and saves a screenshot of each.
# Usage: tests/ui/hud_shots.sh out=.shots/hud [size=1920x1080] [mode=tdm] [map=courtyard] [bots_only=1] [lose=1] [finish=again|menu]
# `out` is a path prefix inside the project folder. Needs xvfb-run.
# It exits 0 only when the walk said PASS (tests/ui/hidden_walk.sh has the why and the time limit).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$HERE/hidden_walk.sh" res://tests/ui/hud_states.tscn out \
	'^\[hud\]|SCRIPT ERROR|ERROR:|WARNING:' "$@"
