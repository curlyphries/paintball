extends GutTest
## The lobby while things go wrong around it: three players joining in turn, a host that
## goes quiet, a match running without this machine, a guest hammering the host, a start
## that fails, and a room that has run out of low ids.

const HOST := 1
const GUEST := 2
const OTHER := 3
const RED := 0
const BLUE := 1
const FRAME := 0.1

var _session: LobbySession
var _notices: Array[String] = []
## The game messages this machine tried to send, and the relay's own, in order.
var _sent: Array[Dictionary] = []
var _relay_sent: Array[String] = []


func before_each() -> void:
	_notices.clear()
	_sent.clear()
	_relay_sent.clear()
	NetworkManager.send_dropped.connect(_on_send_dropped)


func after_each() -> void:
	NetworkManager.send_dropped.disconnect(_on_send_dropped)
	NetworkManager._reset_state()
	# A start that goes through really loads the match scene a frame later. Take it away
	# again, or that match plays on behind every test after this one and answers their
	# messages.
	GameSettings.next_match = null
	await wait_process_frames(2)
	if get_tree().current_scene is Match:
		get_tree().unload_current_scene()
		await wait_process_frames(1)


func test_a_later_joiner_sees_everyone_who_was_there_first_as_ready() -> void:
	# Three machines, joined one after another. Each only hears the hellos sent after it
	# arrived, so the last one in has never heard the second one say hello.
	_enter_room(OTHER)
	assert_false(_player(GUEST)["compatible"], "before the host has spoken, nothing is known")
	var host_side := LobbyRoom.new()
	host_side.make_valid(_session.catalog)
	host_side.versions = {
		HOST: NetProtocol.PROTOCOL_VERSION,
		GUEST: NetProtocol.PROTOCOL_VERSION,
		OTHER: NetProtocol.PROTOCOL_VERSION,
	}
	_receive(HOST, NetProtocol.lobby_state(host_side.options(), {}, host_side.versions))
	assert_true(_player(GUEST)["compatible"], "the host's list says they are on this version")
	assert_true(_player(HOST)["compatible"])
	# The host leaves and this machine, the last to join, has to start the match.
	NetworkManager.players.remove_at(0)
	NetworkManager._set_host(OTHER)
	var members: Dictionary = _session.build_start_message()[NetKeys.ROSTER][NetKeys.MEMBERS]
	assert_true(members.has(str(GUEST)), "and it starts with them, not without")
	assert_false(members[str(GUEST)][NetKeys.BOT])


func test_the_hosts_list_also_says_who_is_on_another_version() -> void:
	_enter_room(OTHER)
	var versions: Dictionary[int, int] = {
		HOST: NetProtocol.PROTOCOL_VERSION, GUEST: NetProtocol.PROTOCOL_VERSION + 1
	}
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}, versions))
	assert_false(_player(GUEST)["compatible"])
	assert_true(_player(OTHER)["compatible"], "this machine's own entry is its own")


func test_the_host_puts_every_hello_it_heard_in_the_rooms_state() -> void:
	_enter_room(HOST)
	_receive(GUEST, NetProtocol.hello("P2"))
	_step(0.2)
	var state: Dictionary = _read(_last(NetProtocol.LOBBY_STATE), HOST)
	assert_eq(state["versions"].get(GUEST), NetProtocol.PROTOCOL_VERSION)
	assert_eq(state["versions"].get(HOST), NetProtocol.PROTOCOL_VERSION)
	assert_false(state["versions"].has(OTHER), "somebody who has not said hello is not listed")


func test_a_guest_hammering_the_host_gets_one_answer_a_tick() -> void:
	_enter_room(HOST)
	_step(0.3)
	_sent.clear()
	for burst: int in 10:
		for index: int in 60:
			_receive(GUEST, NetProtocol.pick_team(index % 2))
			_receive(GUEST, NetProtocol.hello("P2"))
		_step(FRAME)
	var states: int = _count(NetProtocol.LOBBY_STATE)
	assert_between(states, 5, 10, "1200 messages in, at most ten states out in a second")
	assert_eq(_session.room.team_of(GUEST), BLUE, "the last pick still landed")


func test_the_host_says_it_is_still_there_every_two_seconds() -> void:
	_enter_room(HOST)
	_step(0.3)
	_sent.clear()
	_step(7.0)
	assert_between(_count(NetProtocol.LOBBY_STATE), 3, 4, "nothing changed, and it still speaks")


func test_a_guest_is_offered_the_room_when_the_host_goes_quiet() -> void:
	_enter_room(GUEST)
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
	_step(8.0)
	assert_false(_session.host_quiet(), "eight seconds is not yet long enough")
	_session.take_over()
	assert_eq(_relay_sent, [], "and the room can't be asked for before then")
	_step(3.0)
	assert_true(_session.host_quiet())
	assert_eq(_session.summary(), LobbySession.HOST_QUIET)
	_session.take_over()
	assert_eq(_relay_sent, ["claim_host"])
	NetworkManager.host_claim_denied.emit("host_active")
	assert_false(_session.host_quiet(), "the relay says the host is there after all")
	assert_eq(_notices[-1], LobbySession.HOST_STILL_THERE)


func test_a_host_that_keeps_speaking_is_never_called_quiet() -> void:
	_enter_room(GUEST)
	for beat: int in 10:
		_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
		_step(2.0)
	assert_false(_session.host_quiet())


func test_a_machine_that_was_itself_frozen_does_not_blame_the_host() -> void:
	_enter_room(GUEST)
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
	_session._process(30.0)
	assert_false(_session.host_quiet(), "one long frame is this machine's own pause")


func test_the_guest_who_takes_over_becomes_the_host_of_an_open_room() -> void:
	_enter_room(GUEST)
	_step(11.0)
	_session.take_over()
	_relay_sent.clear()
	NetworkManager._set_host(GUEST)
	assert_true(_session.in_step)
	assert_eq(_relay_sent, ["reopen_room"])
	assert_eq(_notices[-1], "You are the host now.")


func test_a_player_left_out_of_the_match_is_told_once_and_not_called_out_of_date() -> void:
	_enter_room(OTHER)
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
	NetworkManager.game_started.emit(NetworkManager.players)
	_receive(HOST, _start_without(OTHER))
	assert_eq(_notices[-1], MatchLaunch.NOT_IN_MATCH)
	assert_true(_session.sat_out)
	_step(5.0)
	assert_eq(_session.blocked_reason, "", "three seconds later it is not a version problem")
	assert_eq(_session.summary(), LobbySession.MATCH_RUNNING)
	_receive(HOST, _start_without(OTHER))
	assert_eq(_notices.count(MatchLaunch.NOT_IN_MATCH), 1, "and it is only said once")
	# The host comes back to the room.
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
	assert_false(_session.sat_out)
	assert_false(_session.match_running())


func test_a_matching_room_state_clears_a_version_block() -> void:
	_enter_room(GUEST)
	var old_hello: Dictionary = NetProtocol.hello("P1")
	old_hello[NetKeys.PROTO] = NetProtocol.PROTOCOL_VERSION + 1
	_receive(HOST, old_hello)
	assert_eq(_session.blocked_reason, MatchLaunch.WRONG_VERSION)
	_session.pick_team(RED)
	assert_eq(_session.room.team_of(GUEST), TeamRoster.NO_TEAM, "the side buttons are dead")
	# The host refreshed the page and is on this version now.
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {}))
	assert_eq(_session.blocked_reason, "")
	_session.pick_team(RED)
	assert_eq(_session.room.team_of(GUEST), RED, "and they work again")


func test_a_map_or_mode_this_build_does_not_have_is_a_different_version() -> void:
	_enter_room(GUEST)
	var options: Dictionary = _session.room.options()
	options[NetKeys.OPT_MAP] = "moon_base"
	_receive(HOST, NetProtocol.lobby_state(options, {}))
	assert_eq(_session.blocked_reason, MatchLaunch.WRONG_VERSION, "not quietly swapped for map one")
	assert_false(_session.in_step)
	var known: Dictionary = _session.room.options()
	assert_true(MatchLaunch.knows(_session.catalog, _unpacked(known)))
	known[NetKeys.OPT_MODE] = "hide_and_seek"
	assert_false(MatchLaunch.knows(_session.catalog, _unpacked(known)))


func test_a_match_start_with_an_unknown_map_is_not_loaded() -> void:
	_enter_room(GUEST)
	var start: Dictionary = _session_start_as_host()
	start[NetKeys.OPTIONS][NetKeys.OPT_MAP] = "moon_base"
	_receive(HOST, start)
	assert_eq(_session.blocked_reason, MatchLaunch.WRONG_VERSION)
	assert_null(GameSettings.next_match, "nothing was queued to load")


func test_a_start_that_would_fail_here_is_never_sent_to_anyone() -> void:
	_enter_room(HOST)
	_step(0.3)
	_sent.clear()
	_relay_sent.clear()
	# A setting no machine would accept (the check allows a target score up to 1000).
	_session.room.score_to_win = 5000
	assert_eq(_session.start(), LobbySession.NOT_SET_UP)
	assert_eq(_relay_sent, [], "the room is not locked on the relay")
	assert_eq(_count(NetProtocol.MATCH_START), 0, "and the guests are not sent into a match")
	assert_null(GameSettings.next_match)


func test_an_id_from_the_bots_range_is_never_put_in_a_match() -> void:
	_enter_room(HOST)
	NetworkManager.players.append({"id": 100.0, "name": "Late", "isHost": false})
	_receive(100, NetProtocol.hello("Late"))
	assert_false(_player(100)["compatible"])
	var roster: TeamRoster = TeamRoster.from_dict(_session.build_start_message()[NetKeys.ROSTER])
	assert_true(roster.is_bot(100), "id 100 is the first bot, not the hundredth visitor")
	assert_ne(roster.name_of(100), "Late")


func test_a_machine_handed_an_id_from_the_bots_range_leaves_the_room_and_says_why() -> void:
	_enter_room(GUEST)
	NetworkManager.local_player_id = 100
	NetworkManager.room_joined.emit("TEST01", 100)
	assert_eq(NetworkManager.room_code, "", "it does not stay in a room it can't play in")
	assert_eq(_notices[-1], LobbySession.TOO_MANY_PLACES)


func test_a_host_back_in_the_lobby_while_the_match_runs_cannot_reopen_or_start() -> void:
	NetworkManager.room_memory[MatchLaunch.LEFT_LIVE_KEY] = true
	_enter_room(HOST)
	assert_true(_session.match_running())
	assert_eq(_relay_sent, [], "the room is not reopened under the people still playing")
	assert_eq(_session.start(), LobbySession.MATCH_RUNNING)
	_step(3.0)
	assert_eq(
		_count(NetProtocol.LOBBY_STATE), 0, "and it stays silent, so a player can claim the room"
	)
	# Nothing is heard from any match for a while: it is over.
	_step(4.0)
	assert_false(_session.match_running())
	assert_eq(_relay_sent, ["reopen_room"])
	assert_ne(_session.start(), LobbySession.MATCH_RUNNING)


func test_a_guest_in_the_lobby_follows_the_match_by_the_hosts_snapshots() -> void:
	_enter_room(GUEST)
	for beat: int in 6:
		_receive(HOST, _score(MatchStage.Phase.PLAYING))
		_step(2.0)
	assert_true(_session.match_running())
	assert_eq(_session.summary(), LobbySession.MATCH_RUNNING)
	assert_false(_session.host_quiet(), "a host busy in a match is not a quiet host")
	_receive(HOST, _score(MatchStage.Phase.MATCH_OVER))
	assert_false(_session.match_running())
	_receive(HOST, _score(MatchStage.Phase.PLAYING))
	_step(7.0)
	assert_false(_session.match_running(), "and a match nothing is heard from is over too")


func test_a_machine_that_missed_the_start_asks_for_it_again() -> void:
	_enter_room(GUEST)
	_sent.clear()
	NetworkManager.game_started.emit(NetworkManager.players)
	_step(2.0)
	assert_eq(_count(NetProtocol.HELLO), 0, "the start normally follows at once")
	for beat: int in 4:
		_receive(HOST, _score(MatchStage.Phase.PLAYING))
		_step(2.0)
	assert_between(_count(NetProtocol.HELLO), 2, 3, "none came, so it asks every few seconds")
	assert_eq(_session.blocked_reason, "", "and it is not told to refresh the page")


func test_a_machine_made_host_stops_asking_and_stays_silent_while_the_match_runs() -> void:
	# Anything a lobby host sends counts as the host speaking, and the players in the
	# match could then never claim the room from it.
	_enter_room(GUEST)
	NetworkManager.game_started.emit(NetworkManager.players)
	_receive(HOST, _score(MatchStage.Phase.PLAYING))
	_step(0.5)
	NetworkManager._set_host(GUEST)
	_sent.clear()
	_relay_sent.clear()
	_step(4.0)
	assert_true(_session.match_running())
	assert_eq(_sent, [], "not a word while the others play")
	assert_eq(_relay_sent, [], "and the room is not reopened under them")


func test_the_start_of_a_match_this_machine_already_left_is_ignored() -> void:
	_enter_room(GUEST)
	var start: Dictionary = _session_start_as_host()
	NetworkManager.room_memory[MatchLaunch.FINISHED_KEY] = start[NetKeys.SEED]
	_receive(HOST, start)
	assert_null(GameSettings.next_match, "walking out of a match is not undone by a resend")
	assert_eq(_session.blocked_reason, "")


## Puts this machine in a three-player room and opens a lobby session on it.
func _enter_room(local_id: int) -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.local_player_name = "P%d" % local_id
	NetworkManager.host_id = HOST
	NetworkManager.is_host = local_id == HOST
	NetworkManager.players = []
	for id: int in [HOST, GUEST, OTHER]:
		NetworkManager.players.append({"id": float(id), "name": "P%d" % id, "isHost": id == HOST})
	GameSettings.next_match = null
	_session = LobbySession.new()
	add_child_autofree(_session)
	_session.set_process(false)
	_session.notice.connect(func(text: String) -> void: _notices.append(text))


func _step(seconds: float) -> void:
	for frame: int in int(round(seconds / FRAME)):
		_session._process(FRAME)


func _receive(from_id: int, message: Dictionary) -> void:
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	NetworkManager.game_data_received.emit(from_id, wire)


func _read(message: Dictionary, from_id: int) -> Dictionary:
	return NetProtocol.new().unpack(from_id, HOST, JSON.parse_string(JSON.stringify(message)))


func _unpacked(options: Dictionary) -> Dictionary:
	return _read(NetProtocol.lobby_state(options, {}), HOST)["options"]


## A match_start for this room that leaves one player out, as a host would send it.
func _start_without(left_out: int) -> Dictionary:
	var start: Dictionary = _session_start_as_host()
	start[NetKeys.ROSTER][NetKeys.MEMBERS].erase(str(left_out))
	return start


func _session_start_as_host() -> Dictionary:
	var host_room := LobbyRoom.new()
	host_room.make_valid(_session.catalog)
	var everyone: Array[Dictionary] = []
	for id: int in [HOST, GUEST, OTHER]:
		everyone.append({"id": id, "name": "P%d" % id, "compatible": true})
	var rng := RandomNumberGenerator.new()
	return LobbyStart.build(host_room, _session.catalog, everyone, 31337, rng)


func _score(phase: int) -> Dictionary:
	var flow: Dictionary = {"phase": phase, "number": 1, "sequence": 1, "bot_run": []}
	return NetProtocol.score({}, 60.0, flow)


func _player(id: int) -> Dictionary:
	for player: Dictionary in _session.players():
		if player["id"] == id:
			return player
	return {}


func _count(kind: StringName) -> int:
	var found: int = 0
	for message: Dictionary in _sent:
		found += 1 if message.get(NetKeys.KIND) == String(kind) else 0
	return found


func _last(kind: StringName) -> Dictionary:
	for index: int in range(_sent.size() - 1, -1, -1):
		if _sent[index].get(NetKeys.KIND) == String(kind):
			return _sent[index]
	return {}


func _on_send_dropped(msg: Dictionary) -> void:
	if msg.get(NetworkManager.TYPE) == NetworkManager.MSG_GAME_DATA:
		_sent.append(msg[NetworkManager.FIELD_DATA])
	else:
		_relay_sent.append(str(msg.get(NetworkManager.TYPE)))
