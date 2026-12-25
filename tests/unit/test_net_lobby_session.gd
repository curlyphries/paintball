extends GutTest
## LobbySession and MatchLaunch: the hello handshake, team picks reaching the host, the
## match_start the host builds, and the options each machine makes of it. The relay is faked
## by setting NetworkManager's room state.

const HOST := 1
const GUEST := 2
const OTHER := 3
const RED := 0
const BLUE := 1

var _session: LobbySession
var _notices: Array[String] = []
var _own_marker: StringName


func before_each() -> void:
	_notices.clear()
	_own_marker = GameSettings.marker_key


func after_each() -> void:
	NetworkManager._reset_state()
	GameSettings.marker_key = _own_marker


func test_a_host_on_another_version_gets_a_clear_message() -> void:
	_enter_room(GUEST)
	assert_eq(_session.blocked_reason, "")
	_receive(HOST, _hello_with_version(NetProtocol.PROTOCOL_VERSION + 1))
	assert_eq(
		_session.blocked_reason,
		(
			"This room is running a different version of the game. "
			+ "Refresh the page, or download the newest one."
		)
	)
	assert_eq(_session.start(), "Only the host can start the match.")


func test_a_lobby_state_from_another_version_blocks_too() -> void:
	_enter_room(GUEST)
	var state: Dictionary = NetProtocol.lobby_state(_session.room.options(), {})
	state["proto"] = NetProtocol.PROTOCOL_VERSION + 7
	_receive(HOST, state)
	assert_eq(_session.blocked_reason, MatchLaunch.WRONG_VERSION)
	assert_false(_session.in_step, "the other version's choices are not taken")


## A host on another version leaves to refresh the page. The next one is on this version, and
## the side buttons and START used to stay dead for them.
func test_a_blocked_guest_who_becomes_the_host_can_play() -> void:
	_enter_room(GUEST)
	_receive(OTHER, NetProtocol.hello("P3"))
	_receive(HOST, _hello_with_version(NetProtocol.PROTOCOL_VERSION + 1))
	assert_eq(_session.blocked_reason, MatchLaunch.WRONG_VERSION)
	_let_the_host_leave()
	assert_eq(_session.blocked_reason, "", "the room goes by the new host's version")
	_session.pick_team(RED)
	assert_eq(_session.room.team_of(GUEST), RED)
	var members: Dictionary = _session.build_start_message()["roster"]["members"]
	assert_true(members.has(str(OTHER)), "and the others are in the match")


func test_the_new_host_is_told_so_when_the_old_one_leaves() -> void:
	_enter_room(GUEST)
	_let_the_host_leave()
	assert_eq(_notices[-1], "P1 left. You are the host now.", "the last line is the one that shows")
	NetworkManager.player_left.emit(OTHER, "P3")
	assert_eq(_notices[-1], "P3 left.", "and it is not said again")


## A lost connection leaves the room screen open, so its next room has the same session.
func test_nothing_of_one_room_counts_in_the_next() -> void:
	_enter_room(GUEST)
	_receive(HOST, NetProtocol.lobby_state(_session.room.options(), {HOST: RED, GUEST: BLUE}))
	_receive(HOST, _hello_with_version(NetProtocol.PROTOCOL_VERSION + 1))
	NetworkManager.game_started.emit(NetworkManager.players)
	assert_true(_session.match_running())
	NetworkManager.leave_room()
	_take_a_place(HOST)
	NetworkManager.room_created.emit("TEST01", HOST)
	assert_eq(_session.blocked_reason, "")
	assert_false(_session.match_running(), "nobody plays in a room made just now")
	assert_eq(_session.room.team_of(HOST), TeamRoster.NO_TEAM, "and nobody has picked a side")


func test_the_host_is_not_blocked_by_a_guest_on_another_version() -> void:
	_enter_room(HOST)
	_receive(GUEST, _hello_with_version(NetProtocol.PROTOCOL_VERSION + 1))
	_receive(OTHER, NetProtocol.hello("P3"))
	assert_eq(_session.blocked_reason, "")
	assert_eq(_notices.size(), 1, "the host is told who will sit out")
	assert_string_contains(_notices[0], "P2")
	assert_false(_player(GUEST)["compatible"])
	assert_true(_player(OTHER)["compatible"])
	var members: Dictionary = _session.build_start_message()["roster"]["members"]
	assert_false(members.has(str(GUEST)), "the guest on another version is left out")
	assert_true(members.has(str(HOST)))
	assert_true(members.has(str(OTHER)))


func test_somebody_who_never_said_hello_is_left_out() -> void:
	_enter_room(HOST)
	var members: Dictionary = _session.build_start_message()["roster"]["members"]
	assert_true(members.has(str(HOST)), "the host always plays")
	assert_false(members.has(str(GUEST)))


func test_a_guests_pick_reaches_the_host_and_the_roster() -> void:
	_enter_room(HOST)
	_session.edit(func(room: LobbyRoom) -> void: room.team_size = 3)
	_receive(GUEST, NetProtocol.hello("P2"))
	_receive(OTHER, NetProtocol.hello("P3"))
	_session.pick_team(RED)
	_receive(GUEST, NetProtocol.pick_team(BLUE))
	_receive(OTHER, NetProtocol.pick_team(BLUE))
	assert_eq(_session.room.team_of(GUEST), BLUE)
	_session.seed_override = 42
	var message: Dictionary = _session.build_start_message()
	assert_eq(message["seed"], 42)
	assert_eq(message["proto"], NetProtocol.PROTOCOL_VERSION)
	var roster: TeamRoster = TeamRoster.from_dict(message["roster"])
	assert_eq(roster.team_of(HOST), RED)
	assert_eq(roster.team_of(GUEST), BLUE)
	assert_eq(roster.team_of(OTHER), BLUE)
	assert_eq(roster.members(RED).size(), 3, "bots fill the red side")
	assert_eq(roster.members(BLUE).size(), 3)
	assert_eq(roster.name_of(GUEST), "P2")
	assert_false(roster.is_bot(GUEST))
	assert_true(roster.is_bot(TeamRoster.FIRST_BOT_ID))


func test_the_start_message_passes_its_own_checks() -> void:
	_enter_room(HOST)
	_receive(GUEST, NetProtocol.hello("P2"))
	var wire: Variant = JSON.parse_string(JSON.stringify(_session.build_start_message()))
	var checked: Dictionary = NetProtocol.new().unpack(HOST, HOST, wire)
	assert_false(checked.is_empty())
	assert_eq(MatchLaunch.problem_with(checked, GUEST), "")
	assert_eq(MatchLaunch.problem_with(checked, 9), MatchLaunch.NOT_IN_MATCH)
	checked["proto"] = NetProtocol.PROTOCOL_VERSION + 1
	assert_eq(MatchLaunch.problem_with(checked, GUEST), MatchLaunch.WRONG_VERSION)


func test_a_guest_takes_the_hosts_choices() -> void:
	_enter_room(GUEST)
	assert_false(_session.in_step)
	assert_eq(_session.summary(), "Waiting for the host...")
	var theirs := LobbyRoom.new()
	theirs.make_valid(_session.catalog)
	theirs.team_size = 2
	theirs.pick(OTHER, BLUE)
	_receive(HOST, NetProtocol.lobby_state(theirs.options(), theirs.picks))
	assert_true(_session.in_step)
	assert_eq(_session.room.team_size, 2)
	assert_eq(_session.room.team_of(OTHER), BLUE)
	assert_string_contains(_session.summary(), "2v2")


func test_only_the_host_acts_on_a_pick() -> void:
	_enter_room(GUEST)
	_receive(OTHER, NetProtocol.pick_team(BLUE))
	assert_eq(_session.room.team_of(OTHER), TeamRoster.NO_TEAM, "wait for the host to say so")


func test_a_guest_cannot_change_the_rooms_choices() -> void:
	_enter_room(GUEST)
	var before: int = _session.room.team_size
	_session.edit(func(room: LobbyRoom) -> void: room.team_size = before + 1)
	assert_eq(_session.room.team_size, before)
	_receive(OTHER, NetProtocol.lobby_state(_session.room.options(), {OTHER: RED}))
	assert_eq(_session.room.team_of(OTHER), TeamRoster.NO_TEAM, "only the host sends lobby_state")


func test_online_options_come_back_somewhere_new_and_return_to_the_room() -> void:
	_enter_room(HOST)
	var checked: Dictionary = NetProtocol.new().unpack(HOST, HOST, _session.build_start_message())
	var options: MatchOptions = MatchLaunch.options_from(checked, GUEST, false)
	assert_true(options.networked)
	assert_eq(options.when_tagged, MatchOptions.WhenTagged.SOMEWHERE_NEW)
	# What the host chose is what every machine plays, and it survives a late start.
	_session.edit(func(room: LobbyRoom) -> void: room.when_tagged = MatchOptions.WhenTagged.AT_BASE)
	var second: Dictionary = NetProtocol.new().unpack(HOST, HOST, _session.build_start_message())
	var at_base: MatchOptions = MatchLaunch.options_from(second, GUEST, false)
	assert_eq(at_base.when_tagged, MatchOptions.WhenTagged.AT_BASE)
	var again: Dictionary = NetProtocol.new().unpack(
		HOST, HOST, JSON.parse_string(JSON.stringify(MatchLaunch.message_for(at_base)))
	)
	assert_eq(
		MatchLaunch.options_from(again, GUEST, false).when_tagged, MatchOptions.WhenTagged.AT_BASE
	)
	assert_eq(options.return_scene, "res://scenes/lobby.tscn")
	assert_eq(options.local_id, GUEST)
	assert_false(options.is_host)
	assert_eq(options.seed_value, checked["seed"])
	assert_eq(options.mode_key, _session.room.mode_key)
	assert_eq(options.map_key, _session.room.map_key)
	assert_eq(options.team_size, _session.room.team_size)
	assert_eq(options.roster_data, checked["roster"])


## The marker is this player's own choice. It is not in the host's message, and the match
## keeps what they change it to.
func test_everybody_starts_with_the_marker_they_brought_last() -> void:
	_enter_room(HOST)
	var checked: Dictionary = NetProtocol.new().unpack(HOST, HOST, _session.build_start_message())
	GameSettings.marker_key = &"sniper"
	var options: MatchOptions = MatchLaunch.options_from(checked, GUEST, false)
	assert_eq(options.marker_key, &"sniper")
	assert_true(options.remember_marker)


func test_a_finished_match_is_not_played_twice() -> void:
	_enter_room(HOST)
	var checked: Dictionary = NetProtocol.new().unpack(HOST, HOST, _session.build_start_message())
	var options: MatchOptions = MatchLaunch.options_from(checked, HOST, true)
	assert_false(MatchLaunch.already_played(options))
	MatchLaunch.mark_played(options)
	assert_true(MatchLaunch.already_played(options))
	options.seed_value += 1
	assert_false(MatchLaunch.already_played(options), "the next match has a new seed")


## Puts this machine in a three-player room and opens a lobby session on it.
func _enter_room(local_id: int) -> void:
	_take_a_place(local_id)
	_session = LobbySession.new()
	add_child_autofree(_session)
	_session.notice.connect(func(text: String) -> void: _notices.append(text))


func _take_a_place(local_id: int) -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.local_player_name = "P%d" % local_id
	NetworkManager.host_id = HOST
	NetworkManager.is_host = local_id == HOST
	NetworkManager.players = []
	for id: int in [HOST, GUEST, OTHER]:
		# The relay's list arrives through JSON, so ids are floats.
		NetworkManager.players.append({"id": float(id), "name": "P%d" % id, "isHost": id == HOST})


## What the relay sends when the host leaves, in its order: the new host comes first.
func _let_the_host_leave() -> void:
	var rest: Array[Dictionary] = [
		{"id": GUEST, "name": "P2", "isHost": true}, {"id": OTHER, "name": "P3", "isHost": false}
	]
	for message: Dictionary in (
		[
			{"type": "you_are_host"},
			{"type": "host_changed", "hostId": GUEST, "players": rest},
			{"type": "player_left", "playerId": HOST, "name": "P1", "players": rest},
		]
		as Array[Dictionary]
	):
		NetworkManager._handle_message(JSON.stringify(message))


func _receive(from_id: int, message: Dictionary) -> void:
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	NetworkManager.game_data_received.emit(from_id, wire)


func _hello_with_version(version: int) -> Dictionary:
	var hello: Dictionary = NetProtocol.hello("P")
	hello["proto"] = version
	return hello


func _player(id: int) -> Dictionary:
	for player: Dictionary in _session.players():
		if player["id"] == id:
			return player
	return {}
