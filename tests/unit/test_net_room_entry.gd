extends GutTest
## RoomEntry: asks the relay for a room once, and waits for its answer no longer than it has
## to. Nothing is connected: the relay's side is typed in by hand.

const FLAT := "Can't join that room. Check the code. It may be full or already playing."

## Everything this machine tried to send, oldest first.
var _sent: Array[Dictionary] = []
var _given_up: int = 0
var _entry: RoomEntry


func before_each() -> void:
	_sent.clear()
	_given_up = 0
	NetworkManager.send_dropped.connect(_on_dropped)
	NetworkManager.ws = WebSocketPeer.new()
	NetworkManager._connected = true
	_entry = RoomEntry.new()
	_entry.gave_up.connect(func() -> void: _given_up += 1)


func after_each() -> void:
	_entry = null
	NetworkManager.send_dropped.disconnect(_on_dropped)
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager._reset_state()
	NetworkManager.local_player_name = "Player"


func test_joining_sends_the_code_and_the_name() -> void:
	_entry.join("abc234", "Swift Otter")
	assert_eq(_sent, [{"type": "join_room", "code": "ABC234", "name": "Swift Otter"}])
	assert_eq(NetworkManager.local_player_name, "Swift Otter")
	assert_true(_entry.is_busy())
	_entry.join("XYZ789", "Swift Otter")
	_entry.create("Swift Otter")
	assert_eq(_sent.size(), 1, "one thing at a time")


func test_making_a_room_sends_the_name() -> void:
	_entry.create("Kim")
	assert_eq(_sent, [{"type": "create_room", "name": "Kim"}])
	_entry.create("Kim")
	assert_eq(_sent.size(), 1, "one room, however often it is asked for")
	_relay(_room("room_created", 1))
	assert_false(_entry.is_busy())
	assert_eq(NetworkManager.room_code, "ABC234")


func test_getting_in_ends_the_wait() -> void:
	_entry.join("ABC234", "Kim")
	_relay(_room("room_joined", 2))
	assert_false(_entry.is_busy())
	_entry.tick(Time.get_ticks_msec() + 10 * RoomEntry.ANSWER_MSEC)
	assert_eq(_given_up, 0)


func test_after_a_refusal_it_can_be_asked_again() -> void:
	for words: String in [FLAT, "Too many join attempts. Wait a minute."]:
		_entry.join("ABC234", "Kim")
		_relay({"type": "error", "message": words})
		assert_false(_entry.is_busy(), words)
	assert_eq(_sent.size(), 2)
	_entry.create("Kim")
	_relay({"type": "error", "message": "Server is full. Try again later."})
	assert_false(_entry.is_busy())
	assert_eq(_given_up, 0, "the relay did answer")


func test_no_answer_is_given_up_on() -> void:
	_entry.join("ABC234", "Kim")
	var now_msec: int = Time.get_ticks_msec()
	_entry.tick(now_msec + RoomEntry.ANSWER_MSEC - 500)
	assert_eq(_given_up, 0)
	assert_true(_entry.is_busy())
	_entry.tick(now_msec + RoomEntry.ANSWER_MSEC + 50)
	assert_eq(_given_up, 1)
	assert_false(_entry.is_busy())
	_entry.tick(now_msec + 3 * RoomEntry.ANSWER_MSEC)
	assert_eq(_given_up, 1, "said once")


func test_losing_the_connection_ends_the_wait() -> void:
	_entry.join("ABC234", "Kim")
	NetworkManager.disconnected_from_server.emit()
	assert_false(_entry.is_busy())
	_entry.tick(Time.get_ticks_msec() + 10 * RoomEntry.ANSWER_MSEC)
	assert_eq(_given_up, 0, "the screen already says the connection is gone")


func _room(type: String, player_id: int) -> Dictionary:
	return {
		"type": type,
		"code": "ABC234",
		"playerId": float(player_id),
		"players": [{"id": 1.0, "name": "Sam", "isHost": true}],
	}


func _relay(message: Dictionary) -> void:
	NetworkManager._handle_message(JSON.stringify(message))


func _on_dropped(msg: Dictionary) -> void:
	_sent.append(msg)
