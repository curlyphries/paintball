#!/usr/bin/env bash
# Checks that a wiped team is not camped as it comes back: one whole team is tagged at
# once. The usual way they come back somewhere new a few seconds later: none may land
# close to an enemy. With tagged=base they come back at their own base, and no enemy bot
# may stand inside its ring when they do. Either way nobody may come
# back on top of somebody else, and the other team must not go hunting with nobody in play.
# Usage: tests/bots/spawn_camp.sh [runs=3] [map=arena] [team=5] [wipe_at=8] [tagged=base]
# Each run uses a different seed. Exits 1 if any run fails or prints a script error.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RUNS=3
ARGS=()
for a in "$@"; do
	case "$a" in
		runs=*) RUNS="${a#runs=}" ;;
		*) ARGS+=("$a") ;;
	esac
done
FAILED=0
for i in $(seq 1 "$RUNS"); do
	OUT="$("$ROOT/tools/godot.sh" --headless --fixed-fps 60 res://tests/bots/spawn_camp_runner.tscn -- \
		"seed=$((20261223 + i))" "${ARGS[@]}" 2>&1)"
	STATUS=$?
	printf '%s\n' "$OUT" | grep -E "^\[(spawn_camp|menus)\]|SCRIPT ERROR" || true
	if [ "$STATUS" -ne 0 ] || printf '%s\n' "$OUT" | grep -qE "SCRIPT ERROR"; then
		FAILED=1
	fi
done
if [ "$FAILED" -ne 0 ]; then
	echo "[spawn_camp] FAILED: at least one of $RUNS runs failed"
	exit 1
fi
echo "[spawn_camp] PASS: all $RUNS runs"
