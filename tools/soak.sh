#!/usr/bin/env bash
# Plays a bots-only match with nobody at the controls and checks it behaves.
# Usage: tools/soak.sh [map=warehouse] [mode=tdm] [seconds=180] [team=5] [seed=20261223]
# A body that jams now and then shows up on some seeds and not others, so try a few:
#   for s in 1 2 3; do tools/soak.sh map=arena seed=$s; done
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT="$("$HERE/godot.sh" --headless --fixed-fps 60 res://tests/soak/soak_runner.tscn -- "$@" 2>&1)"
STATUS=$?
printf '%s\n' "$OUT" | grep -E "^\[(soak|menus)\]|SCRIPT ERROR|ERROR:|WARNING:" \
	| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID allocations|instance_notify" || true
if printf '%s\n' "$OUT" | grep -qE "SCRIPT ERROR"; then
	echo "[soak] FAILED: script errors printed"
	exit 1
fi
exit $STATUS
