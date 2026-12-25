#!/usr/bin/env bash
# Runs one walk on a hidden display and says plainly how it ended. hud_shots.sh here is one
# line on top of this.
# Usage: tests/ui/hidden_walk.sh <scene> <what the walk calls its picture prefix: out or shots>
#        <which lines to show, as a grep -E pattern> [out=<prefix>] [size=1280x720] [the walk's own arguments...]
# `out` is a path prefix inside the project folder, and its folder is made if it is not there.
# Needs xvfb-run.
#
# Exits 0 only when the walk itself printed PASS. A walk that printed FAILED exits 1, and so
# does one that printed neither: it was cut off (its time ran out, or the game stopped).
#
# The walks wait by the game's own clock, and on a hidden display that clock runs slow: a
# frame drawn in software can take most of a second, and the game counts 0.13 s for it. A
# walk that takes a minute headless can take ten here, so the time limit is 15 minutes
# unless GODOT_TIMEOUT says otherwise.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SCENE="$1"
PREFIX_NAME="$2"
SHOW="$3"
shift 3
SIZE="1280x720"
ARGS=()
for a in "$@"; do
	case "$a" in
		out=*)
			mkdir -p "$(dirname "$ROOT/${a#out=}")"
			ARGS+=("$PREFIX_NAME=$ROOT/${a#out=}")
			;;
		size=*) SIZE="${a#size=}" ;;
		*) ARGS+=("$a") ;;
	esac
done
mkdir -p "$ROOT/.shots"
export GODOT_TIMEOUT="${GODOT_TIMEOUT:-900}"
LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
env -u WAYLAND_DISPLAY xvfb-run -a -s "-screen 0 ${SIZE}x24" \
	"$ROOT/tools/godot.sh" --rendering-driver opengl3 --resolution "$SIZE" "$SCENE" -- "${ARGS[@]}" 2>&1 \
	| tee "$LOG" \
	| grep -aE "$SHOW" | grep -avE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc|DBus" || true
if grep -aqE "^\[(hud|menus)\] PASS" "$LOG"; then
	exit 0
fi
if ! grep -aqE "^\[(hud|menus)\] FAILED" "$LOG"; then
	echo "[hud] FAILED: the walk never said PASS or FAILED. It was cut off after $SECONDS s (the limit is $GODOT_TIMEOUT s, GODOT_TIMEOUT changes it), or the game stopped by itself"
fi
exit 1
