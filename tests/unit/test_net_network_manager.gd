extends GutTest
## NetworkManager: what it does with each thing the relay can say, including rubbish,
## and that a message which could not be sent is reported instead of vanishing.

var _dropped: Array[Dictionary] = []
var _heard: Array[String] = []
## What this test connected to the autoload, so it can be taken off again afterwards.
var _listening: Array[Array] = []


func before_each() -> void:
	_dropped.clear()
	_heard.clear()
	NetworkManager.dropped_sends.clear()
	NetworkManager.send_dropped.connect(_on_dropped)


func after_each() -> void:
	NetworkManager.send_dropped.disconnect(_on_dropped)
	for pair: Array in _listening:
		(pair[0] as Signal).disconnect(pair[1])
	_listening.clear()
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager._reset_state()


func test_a_message_that_cannot_be_sent_is_reported() -> void:
	assert_false(NetworkManager.is_online())
	NetworkManager.send_game_data({"n": 1})
	NetworkManager.send_game_data({"n": 2})
	NetworkManager.claim_host()
	assert_eq(_dropped.size(), 3, "every one is handed to whoever listens")
	assert_eq(NetworkManager.dropped_sends, {"game_data": 2, "claim_host": 1}, "counted by type")
	assert_eq(_dropped[0][NetworkManager.FIELD_DATA], {"n": 1})


func test_leaving_a_room_with_no_connection_is_not_a_dropped_message() -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.leave_room()
	assert_eq(_dropped.size(), 0, "there is nobody to tell, and that is fine")
	assert_eq(NetworkManager.room_code, "")


func test_only_the_host_resigns_reopens_or_starts() -> void:
	NetworkManager.is_host = false
	NetworkManager.resign_host()
	NetworkManager.reopen_room()
	NetworkManager.start_game()
	assert_eq(_dropped.size(), 0)
	NetworkManager.is_host = true
	NetworkManager.resign_host()
	assert_eq(_dropped[0][NetworkManager.TYPE], "resign_host")


func test_entering_a_room() -> void:
	_listen(
		NetworkManager.room_joined,
		func(code: String, id: int) -> void: _heard.append("%s/%d" % [code, id])
	)
	_relay({"type": "room_joined", "code": "ABC234", "playerId": 2.0, "players": _players(1)})
	assert_eq(_heard, ["ABC234/2"])
	assert_eq(NetworkManager.local_player_id, 2)
	assert_eq(NetworkManager.host_id, 1)
	assert_false(NetworkManager.is_host)
	assert_typeof(NetworkManager.local_player_id, TYPE_INT)


func test_the_host_changing_is_heard_once_however_the_relay_says_it() -> void:
	_relay({"type": "room_joined", "code": "ABC234", "playerId": 2.0, "players": _players(1)})
	_listen(NetworkManager.host_changed, func(id: int) -> void: _heard.append("host %d" % id))
	_listen(NetworkManager.became_host, func() -> void: _heard.append("me"))
	_relay({"type": "you_are_host"})
	_relay({"type": "host_changed", "hostId": 2.0, "players": _players(2)})
	_relay({"type": "room_info", "hostId": 2.0, "state": "playing", "players": _players(2)})
	assert_eq(_heard, ["me", "host 2"], "three notices, one change")
	assert_true(NetworkManager.is_host)
	_relay({"type": "host_changed", "hostId": 1.0, "players": _players(1)})
	assert_false(NetworkManager.is_host)
	assert_eq(_heard[-1], "host 1")


func test_a_refused_claim_and_a_closed_room_are_passed_on() -> void:
	_relay({"type": "room_joined", "code": "ABC234", "playerId": 2.0, "players": _players(1)})
	NetworkManager.room_memory["kept"] = true
	_listen(NetworkManager.host_claim_denied, func(why: String) -> void: _heard.append(why))
	_listen(NetworkManager.room_closed, func(why: String) -> void: _heard.append("closed " + why))
	_relay({"type": "host_claim_denied", "reason": "host_active", "quietMs": 12.0})
	_relay({"type": "room_closed", "reason": "idle"})
	assert_eq(_heard, ["host_active", "closed idle"])
	assert_eq(NetworkManager.room_code, "", "a closed room is a room this machine is not in")
	assert_eq(NetworkManager.room_memory, {})


func test_game_data_reaches_listeners_only_as_a_table_from_a_numbered_sender() -> void:
	_listen(
		NetworkManager.game_data_received,
		func(from_id: int, data: Dictionary) -> void: _heard.append("%d %s" % [from_id, data])
	)
	_relay({"type": "game_data", "from": 3.0, "data": {"t": "ready"}})
	for payload: Variant in [null, 7, "x", [1, 2]]:
		_relay({"type": "game_data", "from": 3.0, "data": payload})
	_relay({"type": "game_data", "from": "3", "data": {"t": "ready"}})
	_relay({"type": "game_data", "data": {"t": "ready"}})
	assert_eq(_heard.size(), 1)
	assert_string_contains(_heard[0], "3 ")


func test_rubbish_from_the_relay_is_ignored_without_an_error() -> void:
	var junk: Array[String] = [
		"",
		"null",
		"7",
		"[]",
		"not json",
		"{}",
		'{"type": 5}',
		'{"type": "no_such_thing"}',
		'{"type": "room_joined"}',
		'{"type": "room_joined", "code": 5, "playerId": "x", "players": 3}',
		'{"type": "player_left", "playerId": null, "name": {}}',
		'{"type": "host_changed"}',
		'{"type": "error"}',
		'{"type": "game_started", "players": "everyone"}',
	]
	for text: String in junk:
		NetworkManager._handle_message(text)
	pass_test("fourteen malformed relay messages and no script error")
	assert_typeof(NetworkManager.players, TYPE_ARRAY)
	assert_typeof(NetworkManager.local_player_id, TYPE_INT)


func test_an_error_and_a_connection_that_drops_are_passed_on() -> void:
	_listen(NetworkManager.error_received, func(text: String) -> void: _heard.append(text))
	_listen(NetworkManager.disconnected_from_server, func() -> void: _heard.append("gone"))
	_relay({"type": "error", "message": "Room not found"})
	# A socket that has closed by itself: the next look at it finds out, and says so once.
	NetworkManager.ws = WebSocketPeer.new()
	NetworkManager._connected = true
	NetworkManager._process(0.0)
	NetworkManager._process(0.0)
	assert_eq(_heard, ["Room not found", "gone"])
	assert_false(NetworkManager.is_online())


func _listen(what: Signal, listener: Callable) -> void:
	what.connect(listener)
	_listening.append([what, listener])


func _relay(message: Dictionary) -> void:
	NetworkManager._handle_message(JSON.stringify(message))


func _players(host_id: int) -> Array:
	return [
		{"id": 1.0, "name": "P1", "isHost": host_id == 1},
		{"id": 2.0, "name": "P2", "isHost": host_id == 2},
	]


func _on_dropped(msg: Dictionary) -> void:
	_dropped.append(msg)
