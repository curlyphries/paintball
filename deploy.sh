#!/usr/bin/env bash
# Runs the game on a server of your own: exports it for the browser, then starts its web
# server and the relay in Docker.
# Usage: ./deploy.sh               export the game, then start the server (or update it)
#        ./deploy.sh --no-export   start it with the game that is in export/web already, for
#                                  instance unpacked from the web zip of a release
# Needs Docker with Compose. The export also needs Godot 4.6 and its web export templates.
# Is Godot not on your PATH? Say where it is: GODOT=/path/to/godot ./deploy.sh
# Run it again after every update. Whoever is playing at that moment is disconnected.
# What can be set is in .env.example, and docs/hosting.md has the rest.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
SITE="export/web"
FRESH="export/fresh"
LOG=".logs/export.log"
# Godot's own download page has the newest version, which is not this one.
GODOT_PAGE="https://godotengine.org/download/archive/4.6.2-stable/"

stop() {
	echo "deploy: $1" >&2
	exit 1
}

# Puts the command that runs Godot in RUN.
find_godot() {
	if [ -n "${GODOT:-}" ]; then
		RUN=("$GODOT")
	elif command -v godot >/dev/null 2>&1; then
		RUN=(godot)
	elif command -v godot4 >/dev/null 2>&1; then
		RUN=(godot4)
	elif command -v flatpak >/dev/null 2>&1 && flatpak info org.godotengine.Godot >/dev/null 2>&1; then
		RUN=(flatpak run org.godotengine.Godot)
	else
		stop "Godot was not found. Get 4.6 from $GODOT_PAGE, or say where it is: GODOT=/path/to/godot ./deploy.sh
No Godot at all? Unpack the web zip of a release into $SITE and run ./deploy.sh --no-export"
	fi
	VERSION="$("${RUN[@]}" --version 2>/dev/null | tail -n 1)" || true
	case "$VERSION" in
		4.6.*) ;;
		"") stop "\"${RUN[*]}\" doesn't start." ;;
		*) stop "the game is made with Godot 4.6, and this one says it is \"$VERSION\". Get 4.6 from $GODOT_PAGE, and say where it is: GODOT=/path/to/godot ./deploy.sh" ;;
	esac
}

# Exports into a folder of its own, and only then puts the files where the server reads
# them. So an export that goes wrong leaves the game that is running alone.
export_game() {
	local file parts=(index.html index.js index.wasm index.pck)
	mkdir -p "$FRESH" "$SITE" .logs
	# What an export that stopped half way left behind must not pass for a new one.
	for file in "${parts[@]}"; do
		rm -f "$FRESH/$file"
	done
	echo "Exporting the game with Godot $VERSION. The first time can take a few minutes."
	# A fresh checkout has no import cache yet. Godot can't find the game's scripts by name
	# until it has made one, so the import comes first.
	"${RUN[@]}" --headless --path . --import >"$LOG" 2>&1 || true
	"${RUN[@]}" --headless --path . --export-release "Web" "$FRESH/index.html" >>"$LOG" 2>&1 || true
	for file in "${parts[@]}"; do
		[ -s "$FRESH/$file" ] && continue
		tail -n 12 "$LOG" >&2
		stop "the export failed. The last lines of what Godot said are above, all of it is in $LOG.
Does it miss the export templates? In the Godot editor: Editor, Manage Export Templates, Download and Install."
	done
	mv -f "$FRESH"/* "$SITE/"
	rmdir "$FRESH"
}

# Puts the command that runs Compose in COMPOSE.
find_compose() {
	command -v docker >/dev/null 2>&1 || stop "Docker was not found. docs/hosting.md says how to do without it."
	if docker compose version >/dev/null 2>&1; then
		COMPOSE=(docker compose)
	elif command -v docker-compose >/dev/null 2>&1; then
		COMPOSE=(docker-compose)
	else
		stop "Docker is here, but Docker Compose is not. Get it from https://docs.docker.com/compose/install/"
	fi
	docker info >/dev/null 2>&1 || stop "Docker doesn't answer. Is it running, and may you use it?"
}

# True once the web server hands out the game's page and reaches the relay. A plain question
# gets 426 from the relay, which is "this is no game connection".
is_up() {
	"${COMPOSE[@]}" exec -T web sh -c 'wget -q -O /dev/null http://127.0.0.1/ &&
		wget -q -O /dev/null http://127.0.0.1/ws 2>&1 | grep -q " 426 "' 2>/dev/null
}

case "${1:-}" in
	"") ;;
	--no-export) ;;
	*) stop "unknown argument \"$1\". Usage: ./deploy.sh [--no-export]" ;;
esac
find_compose
if [ "${1:-}" = "--no-export" ]; then
	[ -s "$SITE/index.html" ] || stop "there is no game in $SITE yet. Unpack the web zip of a release there first."
else
	find_godot
	export_game
fi

echo "Starting the server in Docker."
# The web server in the container is another user, and has to be allowed to read the game.
chmod -R a+rX "$SITE"
# Both are made anew each time, so a changed nginx.conf or .env is always taken in.
"${COMPOSE[@]}" up -d --build --force-recreate
GIVE_UP=$((SECONDS + 40))
until is_up; do
	if [ "$SECONDS" -ge "$GIVE_UP" ]; then
		"${COMPOSE[@]}" logs --tail 5 >&2 || true
		stop "the server started, but the game or its relay doesn't answer. The last lines of their logs are above."
	fi
	sleep 1
done

ADDRESS="$("${COMPOSE[@]}" port web 80)"
echo
echo "Paintball Arena is running. Open http://localhost:${ADDRESS##*:} on this machine."
echo "For everybody else it needs an https address in front: docs/hosting.md says how."
echo "To stop it: ${COMPOSE[*]} down"
