#!/usr/bin/env bash
# Runs gdlint and gdformat --check over the game's scripts and tests. It only reports:
# nothing is rewritten unless you ask for it.
# Usage: tools/lint.sh                 check everything
#        tools/lint.sh FILE...         check just the files or folders you name
#        tools/lint.sh --fix FILE...   reformat just the files you name with gdformat
# Needs gdtoolkit 4.8.0:  pipx install "gdtoolkit==4.8.0"
# Settings: gdlintrc and gdformatrc at the top of the repo, tests/gdlintrc for test code.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$ROOT"

# Finds a gdtoolkit command on PATH or where `pip install --user` and pipx put it.
find_tool() {
	if command -v "$1" >/dev/null 2>&1; then
		command -v "$1"
	elif [ -x "$HOME/.local/bin/$1" ]; then
		echo "$HOME/.local/bin/$1"
	fi
}
GDLINT="$(find_tool gdlint)"
GDFORMAT="$(find_tool gdformat)"
if [ -z "$GDLINT" ] || [ -z "$GDFORMAT" ]; then
	echo "[lint] FAILED: gdlint or gdformat not found. Run: pipx install \"gdtoolkit==4.8.0\""
	exit 1
fi

if [ "${1:-}" = "--fix" ]; then
	shift
	if [ "$#" -eq 0 ]; then
		echo "[lint] --fix needs the files to reformat, so nobody's work is rewritten by accident"
		exit 2
	fi
	exec "$GDFORMAT" "$@"
fi

# The folder list lives in tools/gdsource.py so every checker reads the same files.
# Throwaway tests/tmp_* folders are left out.
mapfile -t FILES < <(python3 - "$@" <<'PY'
import sys
sys.path.insert(0, "tools")
import gdsource
for path in gdsource.gd_files(sys.argv[1:] or gdsource.CODE_DIRS):
    print(path)
PY
)
if [ "${#FILES[@]}" -eq 0 ]; then
	echo "[lint] no scripts to check"
	exit 0
fi
SCRIPT_FILES=()
TEST_FILES=()
for f in "${FILES[@]}"; do
	case "$f" in
		tests/*) TEST_FILES+=("${f#tests/}") ;;
		*) SCRIPT_FILES+=("$f") ;;
	esac
done

FAILED=0
LINT_OUT=""
if [ "${#SCRIPT_FILES[@]}" -gt 0 ]; then
	LINT_OUT+="$("$GDLINT" "${SCRIPT_FILES[@]}" 2>&1)"$'\n'
fi
if [ "${#TEST_FILES[@]}" -gt 0 ]; then
	# Run from tests/ so gdlint picks up tests/gdlintrc, then put the folder back on the paths.
	LINT_OUT+="$(cd tests && "$GDLINT" "${TEST_FILES[@]}" 2>&1 | sed -E 's#^([^ :]+\.gd:)#tests/\1#')"$'\n'
fi
LINT_PROBLEMS="$(printf '%s' "$LINT_OUT" | grep -vE "^(Success: no problems found|Failure: [0-9]+ problems? found)?$" || true)"
if [ -n "$LINT_PROBLEMS" ]; then
	printf '%s\n' "$LINT_PROBLEMS"
	echo "[lint] gdlint: $(printf '%s\n' "$LINT_PROBLEMS" | grep -c .) problems"
	FAILED=1
else
	echo "[lint] gdlint: no problems in ${#FILES[@]} files"
fi

FORMAT_OUT="$("$GDFORMAT" --check "${FILES[@]}" 2>&1)"
FORMAT_STATUS=$?
if [ "$FORMAT_STATUS" -ne 0 ]; then
	printf '%s\n' "$FORMAT_OUT" | grep -vE "^[0-9]+ files? would be (reformatted|left unchanged)" \
		| grep -v "^$" || true
	COUNT="$(printf '%s\n' "$FORMAT_OUT" | grep -c "^would reformat" || true)"
	echo "[lint] gdformat: $COUNT files are not formatted. Fix one with: tools/lint.sh --fix FILE"
	FAILED=1
else
	echo "[lint] gdformat: ${#FILES[@]} files are formatted"
fi

if [ "$FAILED" -ne 0 ]; then
	echo "[lint] FAILED"
	exit 1
fi
echo "[lint] PASS"
