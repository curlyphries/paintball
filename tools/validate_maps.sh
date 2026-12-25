#!/usr/bin/env bash
# Checks every map in data/catalog.tres against the modes it says it supports.
# Usage: tools/validate_maps.sh [map=warehouse] [all_modes=1] [walk=0]
# Three stages, all must pass:
#   1. self-test: the validator and the mesh baker on a tiny map built in code
#   2. validate:  markers on the mesh, reachable, no spawn sniping, enough of each
#   3. walk:      a real body walks from each base to every marker (walk=0 skips it)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WALK=1
ARGS=()
for a in "$@"; do
	case "$a" in
		walk=0) WALK=0 ;;
		walk=*) WALK=1 ;;
		*) ARGS+=("$a") ;;
	esac
done

FAILED=0
# run_scene TAG SCENE [ARGS...]   runs one headless scene and prints its tagged lines.
run_scene() {
	local tag="$1" scene="$2"
	shift 2
	local out status
	out="$("$HERE/godot.sh" --headless --fixed-fps 60 "$scene" -- "$@" 2>&1)"
	status=$?
	printf '%s\n' "$out" | grep -E "^\[$tag\]|SCRIPT ERROR|ERROR:|WARNING:" \
		| grep -vE "leaked|Leaked|PagedAllocator|still in use|ObjectDB|RID allocations|RenderingServer meshes" || true
	if printf '%s\n' "$out" | grep -qE "SCRIPT ERROR"; then
		echo "[$tag] FAILED: script errors printed"
		FAILED=1
	elif [ "$status" -ne 0 ]; then
		FAILED=1
	fi
}

run_scene selftest res://tests/maps/validator_selftest.tscn
run_scene maps res://tests/maps/validate_maps.tscn "${ARGS[@]}"
if [ "$WALK" -eq 1 ]; then
	run_scene walk res://tests/maps/walk_maps.tscn "${ARGS[@]}"
fi
exit $FAILED
