#!/usr/bin/env bash
# Plays bots-only matches on several maps, each with a seed of its own, a few at a time,
# and says how often each side won. For the question "does one side have an edge?".
# Usage: tests/bots/sides.sh [mode=elimination] [maps=arena,warehouse,courtyard]
#        [seeds=369-400] [jobs=8] [seconds=900] [profile=normal]
# One match is one line, then a table: matches and rounds (or points) for each side.
#
# Two things to know before reading it.
# A seed replays the same match, ball for ball. Sixteen matches played again are the same
# sixteen results, not sixteen more. New matches need new seeds.
# And a few matches say little. With even sides, 32 matches still land outside 40% to 60%
# one time in five. The last line says how far from even chance alone gets for the count
# that was played.
# It runs several copies of the game at once, so do not start it while something is
# importing (tools/import.sh). It checks nothing and always exits 0, unless a match gave
# no result.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
MODE=elimination
MAPS=arena,warehouse,courtyard
SEEDS=369-400
JOBS=8
SECONDS_OF_PLAY=900
EXTRA=()
for a in "$@"; do
	case "$a" in
		mode=*) MODE="${a#mode=}" ;;
		maps=*) MAPS="${a#maps=}" ;;
		seeds=*) SEEDS="${a#seeds=}" ;;
		jobs=*) JOBS="${a#jobs=}" ;;
		seconds=*) SECONDS_OF_PLAY="${a#seconds=}" ;;
		profile=*) EXTRA+=("$a") ;;
		*) echo "sides: unknown argument '$a'"; exit 2 ;;
	esac
done
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

one_match() {
	local map="$1" seed="$2"
	local line
	line="$(GODOT_NO_LOCK=1 GODOT_TIMEOUT=900 "$ROOT/tools/godot.sh" --headless --fixed-fps 60 \
		res://tests/bots/pacing_runner.tscn -- "seed=$seed" "map=$map" "mode=$MODE" \
		"seconds=$SECONDS_OF_PLAY" "${EXTRA[@]}" 2>&1 | grep -a "^\[pacing\] RESULT")"
	echo "$map $seed ${line#\[pacing\] RESULT }" | tee "$OUT/${map}_$seed"
}

running=0
for seed in $(seq "${SEEDS%-*}" "${SEEDS#*-}"); do
	for map in ${MAPS//,/ }; do
		one_match "$map" "$seed" &
		running=$((running + 1))
		if [ "$running" -ge "$JOBS" ]; then
			wait -n
			running=$((running - 1))
		fi
	done
done
wait

cat "$OUT"/* | awk '
	# "arena 369 seconds=215 tags=19 score=Red 0 | Blue 3"
	{
		if (match($0, /score=[A-Za-z]+ [0-9]+ \| [A-Za-z]+ [0-9]+/) == 0) { broken++; next }
		split(substr($0, RSTART + 6, RLENGTH - 6), part, /[ |]+/)
		first = part[1]; second = part[3]; a = part[2] + 0; b = part[4] + 0
		for (key in keys) delete keys[key]
		keys[$1] = 1; keys["all maps"] = 1
		for (key in keys) {
			played[key]++; won_a[key] += (a > b); won_b[key] += (b > a); level[key] += (a == b)
			points_a[key] += a; points_b[key] += b
		}
	}
	END {
		if (played["all maps"] == 0) { print "[sides] FAILED: no match gave a result"; exit 1 }
		for (key in played) {
			if (key == "all maps") continue
			printf "[sides] %-12s %3d matches: %s %d, %s %d, level %d (%s %.0f%%)   points: %d to %d\n", key, played[key], first, won_a[key], second, won_b[key], level[key], first, 100 * won_a[key] / played[key], points_a[key], points_b[key]
		}
		key = "all maps"; n = played[key]
		printf "[sides] %-12s %3d matches: %s %d, %s %d, level %d (%s %.0f%%)   points: %d to %d\n", key, n, first, won_a[key], second, won_b[key], level[key], first, 100 * won_a[key] / n, points_a[key], points_b[key]
		printf "[sides] With even sides, %d matches land within %.0f%% of 50%% nineteen times in twenty.\n", n, 100 * 1.96 * sqrt(0.25 / n)
		if (broken > 0) { printf "[sides] FAILED: %d matches gave no result\n", broken; exit 1 }
	}'
