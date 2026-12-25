#!/usr/bin/env bash
# Plays bots-only matches and prints how each went. For tuning the bots, not pass/fail.
# Usage: tests/bots/pacing.sh [runs=3] [map=warehouse] [mode=tdm] [profile=normal] [tags=1]
#        [seed=N] [seconds=N] [clock=0] [tagged=base]
# Each run gets its own seed: seed=N is the first one, and the next run uses N+1.
# clock=0 takes the match clock away so a first-to-20 match runs to the end (give it
# seconds=900 too, and GODOT_TIMEOUT=900 so the run is not cut short).
# The STUCK line counts bodies that jammed. The OUT line counts tagged bodies, how many
# came back, the longest anybody was out, and left_out: bodies not brought back in time.
# tagged=base brings them back at their own base, not somewhere new.
# A seed replays the same match, ball for ball: run it twice and the two lines match. So
# a second look needs a second seed, and one seed can hand a team the better squad (every
# bot rolls its own aim). Judge by several seeds, not one.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RUNS=3
SEED=20261223
ARGS=()
for a in "$@"; do
	case "$a" in
		runs=*) RUNS="${a#runs=}" ;;
		seed=*) SEED="${a#seed=}" ;;
		*) ARGS+=("$a") ;;
	esac
done
# A map the catalog does not list would quietly play as the first map on the list, and the
# numbers would be printed under the wrong name. Stop instead.
for a in "${ARGS[@]}"; do
	if [[ "$a" == map=* ]] && ! grep -q "res://data/maps/${a#map=}.tres" "$ROOT/data/catalog.tres"; then
		echo "[pacing] FAILED: map '${a#map=}' is not in data/catalog.tres"
		exit 1
	fi
done
for i in $(seq 1 "$RUNS"); do
	"$ROOT/tools/godot.sh" --headless --fixed-fps 60 res://tests/bots/pacing_runner.tscn -- \
		"seed=$((SEED + i))" "${ARGS[@]}" 2>&1 | grep -E "^\[(pacing|menus)\]|SCRIPT ERROR|ERROR:" \
		| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
done
