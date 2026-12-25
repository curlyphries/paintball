#!/usr/bin/env bash
# Runs every unit test under tests/unit with GUT, headless, and prints a short summary.
# Usage: tools/unit.sh [select=part_of_file_name] [test=part_of_test_name] [-v]
#   select=roster   only scripts whose file name contains "roster"
#   test=tie        only tests whose name contains "tie"
#   -v              print GUT's whole log instead of the summary
# Exits 1 on a failing test, a script error, a test file that did not load, or no tests.
# The full log of the last run is kept in .logs/unit.log. A run writes to a file of its own
# until it is over, so several can go side by side without mixing up their results.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
mkdir -p "$ROOT/.logs"
LOG="$(mktemp "$ROOT/.logs/unit-XXXXXX")" || exit 1
trap 'mv -f "$LOG" "$ROOT/.logs/unit.log"' EXIT

VERBOSE=0
GUT_ARGS=()
for a in "$@"; do
	case "$a" in
		select=*) GUT_ARGS+=("-gselect=${a#select=}") ;;
		test=*) GUT_ARGS+=("-gunit_test_name=${a#test=}") ;;
		-v) VERBOSE=1 ;;
		*) echo "unit: unknown argument '$a'"; exit 2 ;;
	esac
done

# A new class_name is invisible to the tests until the class cache is rebuilt.
if [ "${UNIT_SKIP_IMPORT:-0}" != "1" ]; then
	if ! "$HERE/import.sh"; then
		echo "[unit] FAILED: import reported script problems (above)"
		exit 1
	fi
fi

# GUT is run from its command-line script, not as an editor plugin. The autoloads are
# in the tree by the time tests run (tests/unit/test_autoloads.gd proves it each run).
# --fixed-fps makes every frame exactly 1/60 s, so tests that wait on physics frames
# are quick and give the same answer on every machine.
"$HERE/godot.sh" --headless --fixed-fps 60 -s addons/gut/gut_cmdln.gd \
	-gconfig=res://.gutconfig.json -gexit "${GUT_ARGS[@]}" >"$LOG" 2>&1
STATUS=$?
# Strip colour codes so the greps below see plain text.
sed -i 's/\x1b\[[0-9;]*m//g' "$LOG"

if [ "$VERBOSE" = "1" ]; then
	cat "$LOG"
else
	# Everything from GUT's "Run Summary" banner on: failing tests, then the totals.
	awk '/^= Run Summary/ {on = 1} on && NF' "$LOG" \
		| grep -vE "^=+$|^= Run Summary|leaked at exit|still in use at exit|PagedAllocator|^ +at: " || true
fi

FAILED=0
fail() {
	echo "[unit] FAILED: $1"
	FAILED=1
}

if [ "$STATUS" -eq 124 ]; then
	fail "timed out after ${GODOT_TIMEOUT:-300}s"
elif [ "$STATUS" -ne 0 ]; then
	fail "GUT exited with code $STATUS"
fi
ERRORS="$(grep -E "SCRIPT ERROR|Parse Error|Failed to load script|Failed to create an autoload" "$LOG" || true)"
if [ -n "$ERRORS" ]; then
	printf '%s\n' "$ERRORS" | sort -u | head -20
	fail "script errors printed (full log: .logs/unit.log)"
fi
# GUT skips a test file it cannot load and still exits 0. That must not pass quietly.
SKIPPED="$(grep -E "Ignoring script" "$LOG" || true)"
if [ -n "$SKIPPED" ]; then
	printf '%s\n' "$SKIPPED"
	fail "a test file was skipped"
fi
TESTS="$(awk '/^Tests +[0-9]+/ {n = $2} END {print n + 0}' "$LOG")"
if [ "$TESTS" -eq 0 ]; then
	fail "no tests ran"
fi

if [ "$FAILED" -ne 0 ]; then
	exit 1
fi
PASSING="$(awk '/^Passing Tests +[0-9]+/ {n = $3} END {print n + 0}' "$LOG")"
RISKY="$(awk '/^Risky\/Pending +[0-9]+/ {n = $2} END {print n + 0}' "$LOG")"
echo "[unit] PASS: $PASSING of $TESTS tests passed ($RISKY risky or pending)"
