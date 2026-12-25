#!/usr/bin/env bash
# The one command that checks everything. CI runs exactly this.
# Usage: tools/run_tests.sh [--quick] [--keep-going]
#   --quick        skip the slow stages: the bots-only matches and the online match
#   --keep-going   run every stage even after one fails, to see everything that is wrong
# Stages, in order: import, lint, line counts, typing, layers, plain labels, unit tests, map
# validation, controller drive, screens walk, relay, bot soak, bots hunt campers, no spawn
# camping, online match. It stops at the first failure unless --keep-going is given.
# Exits 0 only if every stage that ran passed.
# SOAK_ARGS changes what the soak plays, e.g. SOAK_ARGS="map=arena seconds=60".
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$ROOT"

QUICK=0
KEEP_GOING=0
for a in "$@"; do
	case "$a" in
		--quick) QUICK=1 ;;
		--keep-going) KEEP_GOING=1 ;;
		*) echo "run_tests: unknown argument '$a' (use --quick or --keep-going)"; exit 2 ;;
	esac
done
read -r -a SOAK <<<"${SOAK_ARGS:-map=warehouse seconds=120}"

NAMES=()
RESULTS=()
TIMES=()
ANY_FAILED=0
STOPPED=0

# The first import on a fresh checkout (CI) builds the class cache from nothing, and
# scripts that name each other's classes can report errors until it exists. So a cold
# cache gets one warm-up pass whose result is ignored, then the pass that counts.
stage_import() {
	if [ ! -f "$ROOT/.godot/global_script_class_cache.cfg" ]; then
		echo "no class cache yet: warm-up import first"
		"$HERE/import.sh" >/dev/null 2>&1 || true
	fi
	"$HERE/import.sh"
}

stage_unit() {
	# The import stage has just run, so unit.sh does not need to import again.
	UNIT_SKIP_IMPORT=1 "$HERE/unit.sh"
}

# Walks the HUD through every state and the menus through every route with simulated
# keyboard and controller presses. Each runner exits non-zero on a failed check.
stage_screens() {
	local scene
	for scene in tests/ui/hud_states tests/menus/room_guests_walk_runner \
		tests/menus/menu_walk_runner tests/menus/settings_walk_runner \
		tests/menus/controller_walk_runner tests/menus/invite_link_runner; do
		"$HERE/godot.sh" --headless --fixed-fps 60 "res://$scene.tscn" 2>&1 \
			| grep -E "PASS|FAIL|SCRIPT ERROR" | tail -3
		if [ "${PIPESTATUS[0]}" -ne 0 ]; then
			echo "[screens] FAILED: $scene"
			return 1
		fi
	done
	# The HUD walk again where the HUD is not the same: everyone for themselves, rounds, and
	# a match set to come back at your base.
	local variant
	for variant in "mode=ffa" "mode=elimination" "mode=tdm tagged=base"; do
		# shellcheck disable=SC2086
		"$HERE/godot.sh" --headless --fixed-fps 60 res://tests/ui/hud_states.tscn -- $variant 2>&1 \
			| grep -E "PASS|FAIL|SCRIPT ERROR" | tail -3
		if [ "${PIPESTATUS[0]}" -ne 0 ]; then
			echo "[screens] FAILED: tests/ui/hud_states $variant"
			return 1
		fi
	done
}

# The relay needs its one package, ws. A fresh clone doesn't have it yet.
stage_relay() {
	if [ ! -e "$ROOT/server/node_modules/ws" ]; then
		npm --prefix "$ROOT/server" ci --ignore-scripts || return 1
	fi
	npm --prefix "$ROOT/server" test
}

# run_stage NAME COMMAND...   prints a banner, runs the stage, records PASS or FAIL.
run_stage() {
	local name="$1"
	shift
	NAMES+=("$name")
	if [ "$STOPPED" -eq 1 ]; then
		RESULTS+=("not run")
		TIMES+=("-")
		return
	fi
	echo
	echo "=================================================================="
	echo "== $name"
	echo "=================================================================="
	local started=$SECONDS
	"$@"
	local status=$?
	local took=$((SECONDS - started))
	TIMES+=("${took}s")
	if [ "$status" -eq 0 ]; then
		RESULTS+=("PASS")
		echo "-- $name: PASS (${took}s)"
	else
		RESULTS+=("FAIL")
		ANY_FAILED=1
		echo "-- $name: FAIL (exit $status, ${took}s)"
		if [ "$KEEP_GOING" -eq 0 ]; then
			STOPPED=1
		fi
	fi
}

skip_stage() {
	NAMES+=("$1")
	RESULTS+=("SKIP")
	TIMES+=("-")
	echo
	echo "-- $1: SKIP ($2)"
}

run_stage "import" stage_import
run_stage "lint" "$HERE/lint.sh"
run_stage "check_lines" python3 "$HERE/check_lines.py"
run_stage "check_typed" python3 "$HERE/check_typed.py"
run_stage "check_layers" python3 "$HERE/check_layers.py"
run_stage "check_bbcode" python3 "$HERE/check_bbcode.py"
run_stage "unit" stage_unit
run_stage "map validation" "$HERE/validate_maps.sh"
run_stage "controller drive" "$HERE/godot.sh" --headless --fixed-fps 60 res://tests/input/pad_drive_test.tscn
run_stage "screens walk" stage_screens
if command -v node >/dev/null 2>&1; then
	run_stage "relay" stage_relay
else
	skip_stage "relay" "node is not installed"
fi
if [ "$QUICK" -eq 1 ]; then
	skip_stage "bot soak" "--quick"
else
	run_stage "bot soak" "$HERE/soak.sh" "${SOAK[@]}"
fi
# Bots must go and tag a team that sits in its own base, not wait for it forever.
if [ "$QUICK" -eq 1 ]; then
	skip_stage "bots hunt campers" "--quick"
else
	run_stage "bots hunt campers" "$HERE/../tests/bots/camper.sh"
fi
# A team that has all been tagged must not find the enemy waiting in its base.
if [ "$QUICK" -eq 1 ]; then
	skip_stage "no spawn camping" "--quick"
else
	run_stage "no spawn camping" "$HERE/../tests/bots/spawn_camp.sh"
fi
# Three copies of the game and a real relay play one short online match and must agree on it.
if [ "$QUICK" -eq 1 ]; then
	skip_stage "online match" "--quick"
elif command -v node >/dev/null 2>&1; then
	run_stage "online match" "$HERE/net_test.sh" basic hostkill hostleave away
else
	skip_stage "online match" "node is not installed"
fi

echo
echo "=================================================================="
echo "== Summary"
echo "=================================================================="
for i in "${!NAMES[@]}"; do
	printf '  %-16s %-8s %s\n' "${NAMES[$i]}" "${RESULTS[$i]}" "${TIMES[$i]}"
done
if [ "$ANY_FAILED" -ne 0 ]; then
	echo "RESULT: FAILED"
	exit 1
fi
echo "RESULT: PASSED"
