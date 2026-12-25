#!/usr/bin/env bash
# Runs Godot for this project. Uses the one GODOT names (GODOT=/path/to/godot), otherwise
# `godot` if it's on PATH, otherwise the Flatpak.
# Runs are queued one at a time so two of them never fight over the import cache.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOCK="${TMPDIR:-/tmp}/paintball-godot.lock"
if command -v "${GODOT:-godot}" >/dev/null 2>&1; then
	RUN=("${GODOT:-godot}")
	TEST_RUN=("${GODOT:-godot}")
elif [ -n "${GODOT:-}" ] || ! flatpak info org.godotengine.Godot >/dev/null 2>&1; then
	# It starts with ERROR: because the other tools let such lines through.
	echo "ERROR: Godot was not found${GODOT:+ at $GODOT}. Get 4.6 from https://godotengine.org/download/archive/4.6.2-stable/ and say where it is: export GODOT=/path/to/godot" >&2
	exit 127
else
	RUN=(flatpak run org.godotengine.Godot)
	# A test run that hits its time limit must take the game inside the Flatpak down with
	# it. Without this the limit stopped only the launcher, and the stuck game kept the
	# queue's lock until somebody killed it by hand.
	TEST_RUN=(flatpak run --die-with-parent org.godotengine.Godot)
fi
# Playing the game or opening the editor is a person at the keyboard, so there is no time
# limit and no queue: the limit below is only there to stop a stuck test run. Whatever
# Godot prints is kept in .logs/play.log, so a real crash leaves a trace.
if [ "$#" -eq 0 ] || [ "$1" = "--editor" ]; then
	mkdir -p "$ROOT/.logs"
	exec "${RUN[@]}" --path "$ROOT" "$@" >"$ROOT/.logs/play.log" 2>&1
fi
# Test runs make no sound. They have no window, so their paintballs and menu clicks would
# come out of the speakers with nothing to show where from. The Dummy driver still has the
# mixer and its buses, so the audio-settings tests work the same.
# A caller that passes its own --audio-driver keeps it.
case " $* " in
	*" --audio-driver "*) ;;
	*) set -- --audio-driver Dummy "$@" ;;
esac
# GODOT_NO_LOCK=1 skips the queue, for tests that need several copies running at once
# (a host and two guests). Only use it when nothing is importing.
if [ "${GODOT_NO_LOCK:-0}" = "1" ]; then
	exec timeout "${GODOT_TIMEOUT:-300}" "${TEST_RUN[@]}" --path "$ROOT" "$@"
fi
exec flock "$LOCK" timeout "${GODOT_TIMEOUT:-300}" "${TEST_RUN[@]}" --path "$ROOT" "$@"
