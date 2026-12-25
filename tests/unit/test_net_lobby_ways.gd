extends "res://tests/unit/lobby_screen_kit.gd"
## The room screen on the way into a room and out of it again: making one, joining one, what
## the relay says about it, and what a player sees when the room or the connection is gone.


func test_outside_a_room_it_offers_create_and_join() -> void:
	_open()
	assert_true(_node(CONNECT).is_visible_in_tree())
	assert_false(_node(ROOM).is_visible_in_tree())
	assert_true(_node("Margin/Panel/Column/Title").visible, "the screen's name is at the top")
	assert_false(_node(FOOTER + "StartButton").visible)
	assert_eq(_focused(), _node(CONNECT + "ConnectButtons/CreateButton"), "something has focus")
	_check_every_control_can_be_left()


func test_the_connect_screen_walks_top_to_bottom_and_back() -> void:
	_open()
	var seen: Array[String] = _walk(_node(CONNECT + "NameRow/NameInput"), SIDE_BOTTOM, 5)
	assert_eq(seen, ["NameInput", "CodeInput", "CreateButton", "BackButton", "NameInput"])
	var create: Control = _node(CONNECT + "ConnectButtons/CreateButton")
	assert_eq(create.find_valid_focus_neighbor(SIDE_RIGHT).name, &"JoinButton")


func test_a_short_room_code_is_refused_without_connecting() -> void:
	_open()
	_lobby.call("join_room", "ABC", "Sam")
	assert_string_contains(_status(), "6 letters")
	assert_false(NetworkManager.is_online())


## Nobody listens on port 1, and that is clear at once. It used to take eight seconds.
func test_a_server_that_is_not_there_is_said_at_once() -> void:
	_open()
	_lobby.set("relay_url", "ws://127.0.0.1:1")
	_lobby.call("create_room", "Kim")
	assert_eq(_status(), "Connecting...")
	await wait_seconds(1.0)
	assert_eq(_status(), LobbyTexts.NOT_REACHED)
	assert_false((_node(CONNECT + "ConnectButtons/CreateButton") as Button).disabled, "try again")


## A downloaded game that was never told of a server has nothing wrong with its connection.
func test_a_game_without_a_server_is_told_how_to_get_one() -> void:
	var real: String = "wss://paintball.example.com/ws"
	assert_eq(LobbyTexts.not_reached(RoomLinks.DEFAULT_RELAY, -1), LobbyTexts.NO_SERVER)
	assert_eq(LobbyTexts.not_reached(real, -1), LobbyTexts.NOT_REACHED)
	assert_eq(LobbyTexts.not_reached(real, 1008), LobbyTexts.FULL, "too many from one address")


## A server that is full answers and hangs up. Nothing is wrong with the player's connection.
func test_a_full_server_is_said_to_be_full() -> void:
	var server := TCPServer.new()
	assert_eq(server.listen(0, "127.0.0.1"), OK)
	var door := WebSocketPeer.new()
	_open()
	_lobby.set("relay_url", "ws://127.0.0.1:%d" % server.get_local_port())
	_lobby.call("create_room", "Kim")
	for frame: int in 300:
		if server.is_connection_available():
			door.accept_stream(server.take_connection())
		door.poll()
		if door.get_ready_state() == WebSocketPeer.STATE_OPEN:
			door.close(1013, "Server is full")
		await get_tree().process_frame
		if _status() == LobbyTexts.FULL:
			break
	assert_eq(_status(), LobbyTexts.FULL)
	server.stop()


## Pressed once, Create asks for one room, and a relay that never answers is given up on.
func test_a_relay_that_never_answers_is_said_and_can_be_asked_again() -> void:
	var asked: Array[Dictionary] = []
	var note: Callable = func(msg: Dictionary) -> void: asked.append(msg)
	NetworkManager.send_dropped.connect(note)
	_look_connected()
	_open()
	_lobby.call("create_room", " Kim ")
	_lobby.call("create_room", "Kim")
	assert_eq(asked, [{"type": "create_room", "name": "Kim"}])
	(_lobby.get("_entry") as RoomEntry).tick(Time.get_ticks_msec() + RoomEntry.ANSWER_MSEC + 50)
	assert_eq(_status(), "The server didn't answer. Try again.")
	_lobby.call("join_room", "abc234", "")
	assert_eq(asked[-1], {"type": "join_room", "code": "ABC234", "name": "Player"})
	NetworkManager.send_dropped.disconnect(note)


## The room screen prints what the relay says. A line of any length used to be shown
## whole, and 2,000 letters pushed START MATCH off the bottom of the screen.
func test_the_relays_own_words_are_shown_as_one_short_line() -> void:
	_open_in_room(HOST)
	var label: Label = _lobby.get_node("Margin/Panel/Column/Status") as Label
	NetworkManager.error_received.emit("Can't do that.\nNot now " + "w".repeat(2000))
	assert_string_starts_with(_status(), "Can't do that. Not now www")
	assert_lte(_status().length(), RelayLine.MAX_LENGTH)
	assert_eq(label.max_lines_visible, 2, "and the label never grows past two lines")
	await wait_process_frames(2)
	assert_lte(label.get_minimum_size().y, 2.0 * label.get_line_height() + 8.0)
	NetworkManager.error_received.emit("Only host can change the room")
	assert_eq(_status(), "Only host can change the room", "an ordinary line comes through whole")


func test_the_reason_a_machine_is_back_in_the_room_is_shown() -> void:
	NetworkManager.room_memory = {MatchLaunch.NOTICE_KEY: MatchLaunch.CARRIED_ON}
	_open_in_room(GUEST)
	assert_eq(_status(), "The match carried on without you. You can rejoin when it ends.")
	assert_false(NetworkManager.room_memory.has(MatchLaunch.NOTICE_KEY), "said once")


func test_a_closed_room_puts_the_player_back_on_the_first_screen() -> void:
	_open_in_room(GUEST)
	NetworkManager._handle_message(JSON.stringify({"type": "room_closed", "reason": "idle"}))
	assert_true(_node(CONNECT).is_visible_in_tree(), "they can make or join another room")
	assert_false(_node(ROOM).is_visible_in_tree())
	assert_string_contains(_status(), "closed")
	# A press that was meant for the room must not make a new one.
	var create: Button = _node(CONNECT + "ConnectButtons/CreateButton") as Button
	assert_true(create.disabled)
	await wait_seconds(TypingGuard.SECONDS + 0.2)
	assert_false(create.disabled, "a moment later it can be pressed")


## The line about another version is about the host of that moment. It goes when a host on
## this version has the room, and never hides what became of the room.
func test_the_line_about_another_version_goes_when_it_is_no_longer_so() -> void:
	_open_in_room(GUEST)
	_hear_from_a_host_on(NetProtocol.PROTOCOL_VERSION + 1)
	assert_eq(_status(), MatchLaunch.WRONG_VERSION)
	_hear_from_a_host_on(NetProtocol.PROTOCOL_VERSION)
	assert_eq(_status(), LobbyTexts.GUEST_WELCOME, "they can pick a side now")
	_hear_from_a_host_on(NetProtocol.PROTOCOL_VERSION + 1)
	NetworkManager._handle_message(JSON.stringify({"type": "you_are_host"}))
	assert_eq(_status(), LobbySession.YOU_HOST)
	assert_false((_node(FOOTER + "StartButton") as Button).disabled, "or start")


func test_a_blocked_player_still_reads_that_the_room_is_gone() -> void:
	_open_in_room(GUEST)
	_hear_from_a_host_on(NetProtocol.PROTOCOL_VERSION + 1)
	NetworkManager._handle_message(JSON.stringify({"type": "room_closed", "reason": "idle"}))
	assert_eq(_status(), LobbyTexts.ROOM_CLOSED)


func test_a_lost_connection_puts_the_player_back_on_the_first_screen() -> void:
	_open_in_room(GUEST)
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager.disconnected_from_server.emit()
	assert_true(_node(CONNECT).is_visible_in_tree())
	assert_eq(_status(), "The connection to the game server was lost.")


## The room's state, as a host on that version sends it.
func _hear_from_a_host_on(version: int) -> void:
	var session: LobbySession = _lobby.get("session")
	var state: Dictionary = NetProtocol.lobby_state(session.room.options(), {})
	state["proto"] = version
	NetworkManager.game_data_received.emit(HOST, JSON.parse_string(JSON.stringify(state)))
