#!/usr/bin/env bash
# Stands one idle body in a bots match and prints how often the bots tag it. For tuning:
# it is the measure of how hard a difficulty is on a person who is not fighting back.
# Usage: tests/bots/exposure.sh [runs=4] [map=warehouse] [profile=normal] [spot=open|cover]
#        [seed=N] [seconds=300] [team=5] [mode=tdm]
# Each run gets its own seed (seed=N is the first, the next run uses N+1) and the idle
# body swaps sides each run, so neither team's end of the map is favoured.
# One run is noisy: read tags_a_minute over a dozen runs or more, on a few maps.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
RUNS=4
SEED=20261223
ARGS=()
for a in "$@"; do
	case "$a" in
		runs=*) RUNS="${a#runs=}" ;;
		seed=*) SEED="${a#seed=}" ;;
		*) ARGS+=("$a") ;;
	esac
done
# A map the catalog does not list would quietly play as the first map on the list.
for a in "${ARGS[@]}"; do
	if [[ "$a" == map=* ]] && ! grep -q "res://data/maps/${a#map=}.tres" "$ROOT/data/catalog.tres"; then
		echo "[exposure] FAILED: map '${a#map=}' is not in data/catalog.tres"
		exit 1
	fi
done
for i in $(seq 1 "$RUNS"); do
	"$ROOT/tools/godot.sh" --headless --fixed-fps 60 res://tests/bots/exposure_runner.tscn -- \
		"seed=$((SEED + i))" "side=$((i % 2))" "${ARGS[@]}" 2>&1 \
		| grep -E "^\[(exposure|menus)\]|SCRIPT ERROR|ERROR:" \
		| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID alloc" || true
done
