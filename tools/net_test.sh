#!/usr/bin/env bash
# The online test. Starts a real relay on a spare local port and several copies of the
# game with nobody at the controls, lets them play a short match through the real lobby,
# and checks they all saw the same match.
# Usage: tools/net_test.sh [scenario...]   (default: all of them)
#   basic     host + two guests, 3v3 with bots. All three must agree on winner and score,
#             count the same tags (give or take one) and refuse no message at all. Tagged
#             bodies come back somewhere new, each at a place its own machine picked, and
#             every one of those returns has to be believed by the other two.
#   waysback  both ways back, one match each. In the first the room is left as it comes
#             and tagged bodies come back somewhere new. In the second the host sets its
#             "When tagged" row to "Come back at your base", and every machine must see
#             every body come back on its own base. In both a guest has to be tagged and
#             come back, nobody may cover ground while out, and no return may be refused.
#   hostkill  the same, but the host is killed mid-match. The guests must finish it.
#   freeze    the host is frozen for a while (a tab left in the background), then let go.
#             A guest must take over and the old host must fall back in line.
#   twoquiet  the host AND the lowest guest are frozen. The third machine, the only one
#             awake, must become the host, once, and the other two fall back in line.
#   away      a guest is frozen mid-match. A bot must take its body (so it can be tagged and
#             fights on), and the guest must get the body back when it wakes.
#   awayrounds  the same in an elimination match, where a body nobody can tag would hold a
#             round open until the round clock ran out.
#   hostleave  the host walks out mid-match (Leave in the pause menu). A guest must be host
#             at once, with no wait and no claim, and the host's room screen must not be
#             able to reopen the room or start a match under the people still playing.
#   budget    one host, 5v5 with nine bots, firing a Hornet non-stop. Counts messages a second.
#   rounds    an elimination match, so several rounds start and end over the network. The
#             host asks for first to 2 rounds, and every machine must end on the same round.
#   rematch   two matches in one room, back through the lobby, then "Play again". The room
#             has to remember the host's choices, so both matches are on the same map.
# Logs go to a folder of this run's own under .logs/net/ (the last line says which, and
# .logs/net/latest points at it), so two runs at once never wipe each other's logs.
# Everything started here is stopped again, whatever happens.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
cd "$ROOT"
RUN_NAME="${NET_TEST_RUN:-run_$(date +%H%M%S)_$$}"
TMP="$ROOT/tests/net/tmp/$RUN_NAME"
LOGS="$ROOT/.logs/net/$RUN_NAME"
mkdir -p "$TMP" "$LOGS"
ln -sfn "$RUN_NAME" "$ROOT/.logs/net/latest"
# Old runs are cleared out after a day.
find "$ROOT/.logs/net" -mindepth 1 -maxdepth 1 -type d -name 'run_*' -mmin +1440 \
	-exec rm -rf {} + 2>/dev/null || true

MESSAGE_CAP=40        # messages a second any one machine may send (the relay drops past 60)
BOT_ERROR_LIMIT=3.0   # metres a guest's copy of a bot may be from where the host says it is
MATCH_LIMIT="${NET_TEST_LIMIT:-150}"   # seconds before a machine gives up on a match
ROUNDS_LIMIT="${NET_TEST_ROUNDS_LIMIT:-400}"   # the same for the round-based match
FREEZE_SECONDS=12

RELAY_PID=""
GAME_PIDS=()
FAILED=0
SCENARIO=""

fail() {
	echo "[net_test] FAIL ($SCENARIO): $1"
	FAILED=1
}

# Signals a process and everything it started, children first.
signal_tree() {
	local pid="$1" sig="$2" child
	for child in $(pgrep -P "$pid" 2>/dev/null); do
		signal_tree "$child" "$sig"
	done
	kill "-$sig" "$pid" 2>/dev/null || true
}

stop_everything() {
	local pid
	for pid in "${GAME_PIDS[@]:-}"; do
		[ -n "$pid" ] || continue
		signal_tree "$pid" CONT
		signal_tree "$pid" KILL
	done
	GAME_PIDS=()
	if [ -n "$RELAY_PID" ]; then
		kill "$RELAY_PID" 2>/dev/null || true
		wait "$RELAY_PID" 2>/dev/null || true
		RELAY_PID=""
	fi
}
trap stop_everything EXIT

start_relay() {
	local port
	port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
	RELAY_URL="ws://127.0.0.1:$port"
	RELAY_LOG="$LOGS/${SCENARIO}_relay.log"
	HOST=127.0.0.1 PORT="$port" node "$ROOT/server/index.js" >"$RELAY_LOG" 2>&1 &
	RELAY_PID=$!
	local tries=0
	until grep -q "relay server running" "$RELAY_LOG" 2>/dev/null; do
		tries=$((tries + 1))
		if [ "$tries" -gt 50 ]; then
			fail "the relay did not start (see $RELAY_LOG). Did you run npm --prefix server ci once?"
			return 1
		fi
		sleep 0.1
	done
}

# launch NAME key=value...   starts one copy of the game in the background.
# Not through the queue in godot.sh (the copies must run side by side) and not with
# --fixed-fps (they must run in real time to stay in step with each other).
launch() {
	local name="$1"
	shift
	GODOT_NO_LOCK=1 GODOT_TIMEOUT=$((MATCH_LIMIT + 60)) "$HERE/godot.sh" --headless --max-fps 60 \
		res://tests/net/net_runner.tscn -- "relay=$RELAY_URL" "code_file=$TMP/$SCENARIO.code" \
		"limit=$MATCH_LIMIT" "$@" >"$LOGS/${SCENARIO}_$name.log" 2>&1 &
	GAME_PIDS+=($!)
}

# wait_for_line FILE TEXT SECONDS
wait_for_line() {
	local waited=0
	until grep -q "$2" "$1" 2>/dev/null; do
		sleep 0.5
		waited=$((waited + 1))
		if [ "$waited" -gt $(($3 * 2)) ]; then
			return 1
		fi
	done
}

wait_for_games() {
	local pid
	for pid in "${GAME_PIDS[@]}"; do
		wait "$pid" 2>/dev/null || true
	done
	GAME_PIDS=()
}

# summary_of NAME [MATCH]   the summary line a machine printed, for its last match or match N.
summary_of() {
	grep "^\[net\] SUMMARY.* match=${2:-[0-9]*} " "$LOGS/${SCENARIO}_$1.log" 2>/dev/null | tail -1
}

# field LINE NAME   the value of name=value in a summary line.
field() {
	printf '%s\n' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | head -1
}

# Checks shared by every scenario: no errors of any kind in a game's log (a script error,
# a push_error, an engine error), nothing dropped by the relay, every machine that reported
# stayed under the message cap. The engine's own "... at exit" lines about what a headless
# run leaves behind when it quits are not about the match and are let through.
check_logs() {
	local name line peak errors
	for name in "$@"; do
		errors="$(grep -E "^(SCRIPT )?ERROR:" "$LOGS/${SCENARIO}_$name.log" | grep -v " at exit" || true)"
		if [ -n "$errors" ]; then
			printf '%s\n' "$errors" | sort | uniq -c | sort -rn | head -5
			fail "$name printed errors"
		fi
		line="$(summary_of "$name")"
		peak="$(field "$line" sent_peak)"
		if [ -n "$peak" ] && [ "$peak" -ge "$MESSAGE_CAP" ]; then
			fail "$name sent $peak messages in one second (cap $MESSAGE_CAP)"
		fi
	done
	if grep -q "Rate limit" "$RELAY_LOG"; then
		grep -m3 "Rate limit" "$RELAY_LOG"
		fail "the relay dropped messages"
	fi
}

# Every named machine must have finished the match and seen the same winner and score.
check_agreement() {
	local name line winner scores tags first_winner="" first_scores="" first_tags=""
	for name in "$@"; do
		line="$(summary_of "$name" "${WHICH_MATCH:-}")"
		if [ -z "$line" ]; then
			fail "$name printed no summary (see $LOGS/${SCENARIO}_$name.log)"
			continue
		fi
		echo "$line"
		if [ "$(field "$line" end)" != "match_over" ]; then
			fail "$name did not reach the end of the match ($(field "$line" end))"
		fi
		winner="$(field "$line" winner)"
		scores="$(field "$line" scores)"
		if [ "$winner" = "-1" ]; then
			fail "$name has no winner"
		fi
		if [ -z "$first_winner" ]; then
			first_winner="$winner"
			first_scores="$scores"
		elif [ "$winner" != "$first_winner" ] || [ "$scores" != "$first_scores" ]; then
			fail "$name saw winner $winner score $scores, the first machine saw $first_winner $first_scores"
		fi
		# One apart is not a failure: a tag decided in the same instant the match ended is
		# dropped by the others on purpose. More than one apart means tags are being lost.
		# (Only checked where every machine watched the whole match: TAG_SPREAD=1.)
		tags="$(field "$line" tags)"
		first_tags="${first_tags:-$tags}"
		if [ "$tags" != "$first_tags" ]; then
			echo "[net_test] note ($SCENARIO): $name saw $tags tags, the first machine saw $first_tags"
			if [ "${TAG_SPREAD:-0}" = "1" ] && [ $((tags - first_tags)) -gt 1 -o $((first_tags - tags)) -gt 1 ]; then
				fail "$name saw $tags tags and the first machine $first_tags: more than one apart"
			fi
		fi
	done
}

# check_field_all NAME VALUE MACHINE...   every machine's summary must have name=value.
check_field_all() {
	local wanted="$1" value="$2" name got
	shift 2
	for name in "$@"; do
		got="$(field "$(summary_of "$name")" "$wanted")"
		if [ "$got" != "$value" ]; then
			fail "$name has $wanted=$got (wanted $value)"
		fi
	done
}

# Honest shots must not be turned away by the checks on incoming shots: at most 2 in 100.
check_shots_refused() {
	local name line flown refused
	for name in "$@"; do
		line="$(summary_of "$name")"
		flown="$(field "$line" shots_flown)"
		refused="$(field "$line" shots_refused)"
		if [ "${flown:-0}" -lt 20 ]; then
			fail "$name flew too few shots from other machines to judge (${flown:-0})"
		elif [ $((${refused:-0} * 50)) -gt "$flown" ]; then
			fail "$name refused $refused honest shots of $((flown + refused))"
		fi
	done
}

# Guests draw the bots from the host's messages. How far off were they at worst?
check_bot_error() {
	local name line worst samples
	for name in "$@"; do
		line="$(summary_of "$name")"
		worst="$(field "$line" bot_err_max)"
		samples="$(field "$line" bot_samples)"
		if [ -z "$worst" ] || [ "${samples:-0}" -lt 50 ]; then
			fail "$name measured too few bot positions (${samples:-0})"
		elif ! python3 -c "import sys; sys.exit(0 if float('$worst') <= $BOT_ERROR_LIMIT else 1)"; then
			fail "$name drew a bot $worst m from where the host said (limit $BOT_ERROR_LIMIT m)"
		fi
	done
}

# Whatever else a scenario does to its machines (kills one, freezes one, changes the host),
# every one of them is honest. So no machine may ever refuse a return for where it landed:
# the place a body's own machine picks is always one the others would allow.
check_no_misplaced_returns() {
	local log line bad
	for log in "$LOGS/${SCENARIO}"_*.log; do
		[ -f "$log" ] || continue
		line="$(grep -a "\[net\] SUMMARY" "$log" | tail -1)"
		bad="$(field "$line" returns_misplaced)"
		if [ -n "$bad" ] && [ "$bad" != "0" ]; then
			fail "$(basename "$log" .log) refused $bad honest returns for where they landed"
		fi
	done
}

# Tagged bodies came back in, and the other machines took their owners' word for where:
# a match with no returns at all would pass "returns_refused=0" without proving anything.
check_returns_believed() {
	local total
	total="$(count_field returns_believed "$@")"
	if [ "${total:-0}" -lt 6 ]; then
		fail "only ${total:-0} returns were believed across $*: too few to prove anything"
	fi
}

count_field() {
	local name total=0 value
	local wanted="$1"
	shift
	for name in "$@"; do
		value="$(field "$(summary_of "$name")" "$wanted")"
		total=$((total + ${value:-0}))
	done
	echo "$total"
}

three_players() {
	launch host role=host name=Hana team=0 players=3 brain=fight "$@"
	launch guest1 role=guest name=Gus team=0 brain=fight
	launch guest2 role=guest name=Gia team=1 brain=fight
}

scenario_basic() {
	# First to 12. With heavier paint a first-to-4 match was over in 13 seconds and a
	# first-to-6 one in 15, before one guest had seen the 20 shots from other machines that
	# check_shots_refused needs.
	three_players mode=tdm map=arena size=3 score=12 seed=20261223
	wait_for_games
	TAG_SPREAD=1 check_agreement host guest1 guest2
	check_bot_error guest1 guest2
	check_logs host guest1 guest2
	# Nobody left, froze or changed host, so not one message has a reason to be refused.
	check_field_all rejected 0 host guest1 guest2
	check_field_all rows_skipped 0 host guest1 guest2
	check_field_all returns_refused 0 host guest1 guest2
	check_field_all covers 0 host guest1 guest2
	check_shots_refused host guest1 guest2
	check_returns_believed host guest1 guest2
	# A new room comes back somewhere new, and nobody covers ground while out.
	check_field_all back_choice 0 host guest1 guest2
	check_came_back_new host guest1 guest2
}

# Every machine saw tagged bodies come back somewhere new: more of them away from their
# own base than on it (a base's spots are one or two of the map's many places, so now
# and then "somewhere new" is home), and none that moved while it was out.
check_came_back_new() {
	local name line base elsewhere moved
	for name in "$@"; do
		line="$(summary_of "$name")"
		base="$(field "$line" back_base)"
		elsewhere="$(field "$line" back_elsewhere)"
		moved="$(field "$line" moved_while_out)"
		if [ "${elsewhere:-0}" -lt 4 ] || [ "${elsewhere:-0}" -le "${base:-0}" ]; then
			fail "$name saw ${elsewhere:-0} bodies come back somewhere new and ${base:-0} at their base, in a match set to somewhere new"
		fi
		if [ "${moved:-0}" != "0" ]; then
			fail "$name saw $moved bodies cover ground while they were out"
		fi
	done
}

# Every machine saw every tagged body come back on its own base, and none that moved
# while it was out.
check_came_back_at_base() {
	local name line base elsewhere moved
	for name in "$@"; do
		line="$(summary_of "$name")"
		base="$(field "$line" back_base)"
		elsewhere="$(field "$line" back_elsewhere)"
		moved="$(field "$line" moved_while_out)"
		if [ "${base:-0}" -lt 4 ]; then
			fail "$name saw only ${base:-0} bodies come back at their base: too few to prove anything"
		fi
		if [ "${elsewhere:-0}" != "0" ]; then
			fail "$name saw $elsewhere bodies come back away from their base, in a match set to the base"
		fi
		if [ "${moved:-0}" != "0" ]; then
			fail "$name saw $moved bodies cover ground while they were out"
		fi
	done
}

# check_a_guest_came_back FIELD GUEST...   at least one of the guests was tagged itself
# and came back the way FIELD counts (own_base or own_elsewhere).
check_a_guest_came_back() {
	local wanted="$1" total
	shift
	total="$(count_field "$wanted" "$@")"
	if [ "${total:-0}" -lt 1 ]; then
		fail "no guest ($*) was tagged and came back itself ($wanted=0): nothing proves a guest's own return"
	fi
}

# Both ways back, one match each, on the same relay. First a room left as it comes, where
# tagged bodies come back somewhere new. Then a room whose host picks "Come back at your
# base" on the room screen's own row: every machine has to bring its tagged bodies back
# at their own base, and nobody may refuse a return for where it landed.
scenario_waysback() {
	launch newhost role=host name=Hana team=0 players=3 brain=fight \
		mode=tdm map=arena size=3 score=12 seed=20261223
	launch newguest1 role=guest name=Gus team=0 brain=fight
	launch newguest2 role=guest name=Gia team=1 brain=fight
	wait_for_games
	check_field_all back_choice 0 newhost newguest1 newguest2
	check_came_back_new newhost newguest1 newguest2
	check_a_guest_came_back own_elsewhere newguest1 newguest2
	TAG_SPREAD=1 check_agreement newhost newguest1 newguest2
	# The second room gets a code of its own: the guests must not read the first one's.
	rm -f "$TMP/$SCENARIO.code"
	launch basehost role=host name=Hana team=0 players=3 brain=fight \
		mode=tdm map=arena size=3 score=12 seed=20261224 tagged=base
	launch baseguest1 role=guest name=Gus team=0 brain=fight
	launch baseguest2 role=guest name=Gia team=1 brain=fight
	wait_for_games
	if ! grep -q "host picked 'Come back at your base' on the room screen" "$LOGS/${SCENARIO}_basehost.log"; then
		fail "the host did not pick 'Come back at your base' on the room screen"
	fi
	check_field_all back_choice 1 basehost baseguest1 baseguest2
	check_came_back_at_base basehost baseguest1 baseguest2
	check_a_guest_came_back own_base baseguest1 baseguest2
	TAG_SPREAD=1 check_agreement basehost baseguest1 baseguest2
	check_logs newhost newguest1 newguest2 basehost baseguest1 baseguest2
	check_field_all rejected 0 newhost newguest1 newguest2 basehost baseguest1 baseguest2
	check_field_all returns_refused 0 newhost newguest1 newguest2 basehost baseguest1 baseguest2
	check_field_all covers 0 newhost newguest1 newguest2 basehost baseguest1 baseguest2
	check_returns_believed newhost newguest1 newguest2
	check_returns_believed basehost baseguest1 baseguest2
}

# Round-based play: every round start, go-live and round result has to cross the network.
scenario_rounds() {
	# The host picks "first to 2 rounds" (the mode's own is 3). In a mode played in rounds
	# the score that travels means rounds to win, so every machine has to stop at 2.
	# Even two rounds can take a few minutes with nobody trying very hard.
	local usual="$MATCH_LIMIT"
	MATCH_LIMIT="$ROUNDS_LIMIT"
	three_players mode=elimination map=arena size=3 score=2 seed=20261227
	MATCH_LIMIT="$usual"
	wait_for_games
	check_agreement host guest1 guest2
	check_logs host guest1 guest2
	local rounds name top
	rounds="$(field "$(summary_of host)" round)"
	if [ "${rounds:-0}" -lt 2 ]; then
		fail "an elimination match should take more than one round (saw ${rounds:-0})"
	fi
	# The guests must have been through the same rounds, not just reached the same score.
	check_field_all round "${rounds:-0}" guest1 guest2
	# Nobody played on to 3: the winner has exactly the 2 rounds that were asked for.
	for name in host guest1 guest2; do
		top="$(field "$(summary_of "$name")" scores | tr ',' '\n' | cut -d: -f2 | sort -n | tail -1)"
		if [ "${top:-0}" != "2" ]; then
			fail "$name ended with $top rounds for the winner (asked for first to 2)"
		fi
	done
}

# Two matches in one room. After the first, the host and one guest go back to the lobby and
# the other guest stays on the result screen. All three must be in the second match. Then
# one guest presses "Play again", which online has to lead back to the room.
scenario_rematch() {
	launch host role=host name=Hana team=0 players=3 brain=fight matches=2 \
		mode=tdm map=arena size=3 score=3 seed=20261228
	launch guest1 role=guest name=Gus team=0 brain=fight matches=2 again=1
	launch guest2 role=guest name=Gia team=1 brain=fight matches=2 stay=1
	wait_for_games
	WHICH_MATCH=1 check_agreement host guest1 guest2
	WHICH_MATCH=2 check_agreement host guest1 guest2
	check_logs host guest1 guest2
	# Nobody picks a map for the second match. A new room starts on another one, so ending up
	# on the arena again means the room kept what the host chose for the first.
	local name played
	for name in host guest1 guest2; do
		played="$(field "$(summary_of "$name" 2)" map)"
		if [ "$played" != "arena" ]; then
			fail "$name played the second match on '$played', not on the map of the first"
		fi
	done
	if ! grep -q "PLAY_AGAIN went back to the lobby" "$LOGS/${SCENARIO}_guest1.log"; then
		fail "Play again did not lead back to the room"
	fi
	if ! grep -q "Reopened" "$RELAY_LOG"; then
		fail "the room was never reopened for the second match"
	fi
}

scenario_hostkill() {
	three_players mode=tdm map=arena size=3 score=6 seed=20261224 mark_after=6
	if wait_for_line "$LOGS/${SCENARIO}_host.log" "\[net\] MARK" 90; then
		grep "\[net\] MARK" "$LOGS/${SCENARIO}_host.log" | sed 's/^/host, just before it is killed: /'
		signal_tree "${GAME_PIDS[0]}" KILL
	else
		fail "the host never got into play"
	fi
	wait_for_games
	check_agreement guest1 guest2
	check_bot_error guest1 guest2
	check_logs guest1 guest2
	if [ "$(count_field promoted guest1 guest2)" != "1" ]; then
		fail "exactly one guest should have become the host"
	fi
}

scenario_freeze() {
	three_players mode=tdm map=arena size=3 score=8 seed=20261225 mark_after=5
	freeze_at_mark host "$FREEZE_SECONDS" 0
	wait_for_games
	check_agreement host guest1 guest2
	check_logs host guest1 guest2
	if [ "$(count_field promoted guest1 guest2)" != "1" ]; then
		fail "exactly one guest should have become the host"
	fi
	if [ "$(count_field demoted host)" != "1" ]; then
		fail "the old host should have handed the match over when it came back"
	fi
	if ! grep -q "host quiet" "$RELAY_LOG"; then
		fail "the relay never replaced the quiet host"
	fi
}

# freeze_at_mark MARKED SECONDS INDEX...   waits for MARKED to print its mark, then
# freezes the machines at those places in GAME_PIDS, as a hidden browser tab would be.
freeze_at_mark() {
	local marked="$1" seconds="$2" index
	shift 2
	if ! wait_for_line "$LOGS/${SCENARIO}_$marked.log" "\[net\] MARK" 90; then
		fail "$marked never got into play"
		return 1
	fi
	for index in "$@"; do
		signal_tree "${GAME_PIDS[$index]}" STOP
	done
	echo "frozen for ${seconds}s: machine(s) $*"
	sleep "$seconds"
	for index in "$@"; do
		signal_tree "${GAME_PIDS[$index]}" CONT
	done
	echo "let go"
}

# The host and the lowest guest both go quiet. The relay used to hand the room to the
# lowest id that wasn't the host, awake or not, and it went back and forth between the two
# frozen machines for good. Now the one who asks gets it.
scenario_twoquiet() {
	three_players mode=tdm map=arena size=3 score=8 seed=20261229 mark_after=5
	# Ids go by who joined first, not by which copy was started first. Freeze the guest
	# the relay numbered 2: the old rule would have handed that machine the room.
	local low=1 awake=2
	wait_for_line "$LOGS/${SCENARIO}_host.log" "\[net\] MARK" 90
	if grep -q "in the match as id 2" "$LOGS/${SCENARIO}_guest2.log"; then
		low=2
		awake=1
	fi
	freeze_at_mark host "$FREEZE_SECONDS" 0 "$low"
	wait_for_games
	check_agreement host guest1 guest2
	check_logs host guest1 guest2
	if [ "$(count_field promoted "guest$awake")" != "1" ] || [ "$(count_field promoted "guest$low")" != "0" ]; then
		fail "the machine that stayed awake (guest$awake) should have become the host, and only it"
	fi
	if [ "$(count_field demoted host)" != "1" ]; then
		fail "the old host should have handed the match over when it came back"
	fi
	local changes
	changes="$(grep -c "Host is now player" "$RELAY_LOG")"
	if [ "$changes" != "1" ] || ! grep -q "Host is now player 3 (host quiet" "$RELAY_LOG"; then
		grep "Host is now player" "$RELAY_LOG"
		fail "the room should have changed host exactly once, to player 3 (it changed $changes times)"
	fi
	check_covered_and_back "guest$awake" 2
}

# check_covered_and_back WATCHER COUNT   the machine that was host while others were frozen
# must have seen a bot take COUNT bodies, seen those bodies do something, and given them back.
check_covered_and_back() {
	local line covers returns metres events
	line="$(summary_of "$1")"
	covers="$(field "$line" covers)"
	returns="$(field "$line" returns)"
	metres="$(field "$line" covered_m)"
	events="$(field "$line" covered_events)"
	if [ "${covers:-0}" -lt "$2" ]; then
		fail "$1 saw a bot take ${covers:-0} quiet bodies (wanted $2)"
	fi
	if [ "${metres:-0}" -lt 3 ] && [ "${events:-0}" -lt 1 ]; then
		fail "the covered bodies stood still: moved ${metres:-0} m, ${events:-0} shots or tags"
	fi
	if [ "${returns:-0}" -lt "$2" ]; then
		fail "$1 gave ${returns:-0} bodies back when their players woke (wanted $2)"
	fi
}

# A guest goes quiet mid-match. Its body used to stand there for the rest of the match:
# drawn, shot at by the bots, and impossible to tag.
scenario_away() {
	launch host role=host name=Hana team=0 players=3 brain=fight \
		mode=tdm map=arena size=3 score=10 seed=20261230
	launch guest1 role=guest name=Gus team=0 brain=fight mark_after=5
	launch guest2 role=guest name=Gia team=1 brain=fight
	freeze_at_mark guest1 "$FREEZE_SECONDS" 1
	wait_for_games
	check_agreement host guest1 guest2
	check_logs host guest1 guest2
	check_covered_and_back host 1
	check_field_all promoted 0 host guest1 guest2
}

scenario_awayrounds() {
	local usual="$MATCH_LIMIT"
	MATCH_LIMIT="$ROUNDS_LIMIT"
	# score=3 is first to 3 rounds, the mode's own: the match this scenario always played.
	launch host role=host name=Hana team=0 players=3 brain=fight \
		mode=elimination map=arena size=3 score=3 seed=20261231
	launch guest1 role=guest name=Gus team=0 brain=fight mark_after=4
	launch guest2 role=guest name=Gia team=1 brain=fight
	MATCH_LIMIT="$usual"
	freeze_at_mark guest1 "$FREEZE_SECONDS" 1
	wait_for_games
	check_agreement host guest1 guest2
	check_logs host guest1 guest2
	check_covered_and_back host 1
	check_field_all round "$(field "$(summary_of host)" round)" guest1 guest2
}

# The host leaves from the pause menu. It used to stay the relay's host from the lobby:
# the bots froze until a claim got through, and its Start button was live.
scenario_hostleave() {
	three_players mode=tdm map=arena size=3 score=8 seed=20261232 leave_after=6
	wait_for_games
	check_agreement guest1 guest2
	check_bot_error guest1 guest2
	check_logs host guest1 guest2
	if [ "$(count_field promoted guest1 guest2)" != "1" ]; then
		fail "exactly one guest should have become the host"
	fi
	# Handed over, not taken: nobody had to notice a quiet host and ask.
	check_field_all claims 0 guest1 guest2
	if [ "$(grep -c "Host is now player" "$RELAY_LOG")" != "1" ] || ! grep -q "(host resigned)" "$RELAY_LOG"; then
		grep "Host is now player" "$RELAY_LOG"
		fail "the room should have changed host exactly once, because the host resigned"
	fi
	if grep -q "Reopened" "$RELAY_LOG"; then
		fail "the room was reopened while the match was still being played"
	fi
	local said
	said="$(grep "WALKED_OUT is_host" "$LOGS/${SCENARIO}_host.log")"
	echo "$said"
	case "$said" in
		*"is_host=false running=true start="*) ;;
		*) fail "back in the room the old host should not be host, and should know a match is on" ;;
	esac
	if ! grep -q "WALKED_OUT the match is over" "$LOGS/${SCENARIO}_host.log"; then
		fail "the old host never saw the others' match end"
	fi
}

# One host with nine bots for 40 seconds of play, counting messages.
scenario_budget() {
	launch host role=host name=Hana team=0 players=1 brain=spray \
		mode=tdm map=warehouse size=5 score=30 seed=20261226 play_limit=40
	wait_for_games
	local line
	line="$(summary_of host)"
	echo "$line"
	if [ -z "$line" ]; then
		fail "the host printed no summary"
	fi
	if [ "$(field "$line" held)" != "0" ]; then
		fail "the host had to hold messages back to stay under the cap"
	fi
	check_logs host
}

# The copies skip the queue in godot.sh, so nothing may be left to import when they start.
ensure_imported() {
	"$HERE/import.sh" >"$LOGS/import.log" 2>&1 && return 0
	cat "$LOGS/import.log"
	return 1
}

run_scenario() {
	SCENARIO="$1"
	echo
	echo "== net test: $SCENARIO =="
	rm -f "$TMP/$SCENARIO.code" "$LOGS/${SCENARIO}"_*.log
	local before=$FAILED
	FAILED=0
	if ! ensure_imported; then
		fail "the project has script errors, so the game can't be started"
	elif start_relay; then
		"scenario_$SCENARIO"
		check_no_misplaced_returns
	fi
	stop_everything
	if [ "$FAILED" -eq 0 ]; then
		echo "[net_test] $SCENARIO: PASS"
	else
		echo "[net_test] $SCENARIO: FAILED (logs in $LOGS)"
	fi
	FAILED=$((FAILED | before))
}

# Everything from here on is one function, called on one line with its own exit. Bash reads
# a script as it goes, so a scenario added to this file while a run is in the middle of one
# would otherwise send the run off into the weeds.
main() {
	if [ "$#" -eq 0 ]; then
		set -- basic waysback hostkill hostleave freeze twoquiet away awayrounds budget rounds rematch
	fi
	for wanted in "$@"; do
		case "$wanted" in
			basic | waysback | hostkill | hostleave | freeze | twoquiet | away | awayrounds | budget | rounds | rematch)
				run_scenario "$wanted"
				;;
			*)
				echo "net_test: unknown scenario '$wanted'"
				exit 2
				;;
		esac
	done

	rm -rf "$TMP"
	rmdir "$ROOT/tests/net/tmp" 2>/dev/null || true
	echo
	echo "[net_test] logs: $LOGS"
	if [ "$FAILED" -ne 0 ]; then
		echo "[net_test] FAILED"
		exit 1
	fi
	echo "[net_test] PASS"
}

main "$@"; exit $?
