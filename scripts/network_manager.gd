extends Node
## The connection to the relay server (autoload: NetworkManager). Makes, joins and leaves
## rooms, passes game messages to the others in the room, and says who the host is.
## What a game message means is not decided here: see scripts/net.

signal disconnected_from_server
signal room_created(code: String, player_id: int)
signal room_joined(code: String, player_id: int)
signal player_joined(player_id: int, player_name: String)
signal player_left(player_id: int, player_name: String)
signal game_started(players: Array)
signal game_data_received(from_id: int, data: Dictionary)
signal error_received(message: String)
signal became_host
## The room has a different host now (the old one left, resigned, or went quiet and was
## replaced). Fires on every machine, the new host and the old one included.
signal host_changed(new_host_id: int)
## The relay refused this machine's claim_host. reason is "host_active" or "already_host".
signal host_claim_denied(reason: String)
## The relay closed the room (nobody had used it for a long time). The connection itself
## is still open, and this machine is no longer in any room.
signal room_closed(reason: String)
## A message could not be sent because the connection was not open. msg is the whole
## relay message, as it would have gone out.
signal send_dropped(msg: Dictionary)

const INBOUND_BUFFER_BYTES := 1 << 20
const MAX_QUEUED_PACKETS := 8192

## The relay's own message names and fields. They are spelled here and nowhere else.
const TYPE := "type"
const MSG_CREATE_ROOM := "create_room"
const MSG_JOIN_ROOM := "join_room"
const MSG_LEAVE_ROOM := "leave_room"
const MSG_START_GAME := "start_game"
const MSG_GAME_DATA := "game_data"
const MSG_CLAIM_HOST := "claim_host"
const MSG_RESIGN_HOST := "resign_host"
const MSG_REOPEN_ROOM := "reopen_room"
const MSG_ROOM_INFO := "room_info"
const MSG_ERROR := "error"
const FIELD_NAME := "name"
const FIELD_CODE := "code"
const FIELD_DATA := "data"
const FIELD_FROM := "from"
const FIELD_PLAYER_ID := "playerId"
const FIELD_PLAYERS := "players"
const FIELD_HOST_ID := "hostId"
const FIELD_MESSAGE := "message"
const FIELD_REASON := "reason"
const PLAYER_ID := "id"
const PLAYER_IS_HOST := "isHost"

var ws: WebSocketPeer = null
var relay_url: String = "ws://localhost:9090"

var room_code: String = ""
var local_player_id: int = 0
var local_player_name: String = "Player"
var is_host: bool = false
## Everyone in the room as the relay lists them: {id, name, isHost} tables.
var players: Array = []
## The id of the room's host, or 0 outside a room. Host-only messages are checked against it.
var host_id: int = 0
## What the lobby wants to keep while the room lives (team picks, options), because the
## lobby scene itself is freed during a match. Cleared when the room is left.
var room_memory: Dictionary = {}
## Messages that could not be sent because the connection was not open, by type.
var dropped_sends: Dictionary[String, int] = {}

## What the server closed the last connection with, or 0 while there was no such thing.
## LobbyTexts knows which codes mean that it takes nobody more.
var close_code: int = 0

## Milliseconds the relay took to answer the last ask_room_info(), or -1 before the first.
var ping_msec: int = -1

var _connected: bool = false
var _asked_info_msec: int = -1


func _ready() -> void:
	if ProjectSettings.has_setting("network/relay_url"):
		relay_url = str(ProjectSettings.get_setting("network/relay_url"))


func _process(_delta: float) -> void:
	if ws == null:
		return
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _connected:
				_connected = true
				print("[Network] Connected!")
			while ws != null and ws.get_available_packet_count() > 0:
				_handle_message(ws.get_packet().get_string_from_utf8())
		WebSocketPeer.STATE_CLOSED:
			close_code = ws.get_close_code()
			print("[Network] Closed. Code: ", close_code)
			ws = null
			if _connected:
				_connected = false
				disconnected_from_server.emit()


func connect_to_relay(url: String = "") -> void:
	if url != "":
		relay_url = url
	print("[Network] Connecting to the relay")
	close_code = 0
	ws = WebSocketPeer.new()
	# Room for what piles up while a browser tab sits in the background: the page keeps
	# receiving but the game isn't running to read it. The defaults overflow in seconds.
	ws.inbound_buffer_size = INBOUND_BUFFER_BYTES
	ws.max_queued_packets = MAX_QUEUED_PACKETS
	var err: Error = ws.connect_to_url(relay_url)
	if err != OK:
		push_error("[Network] WebSocket connect_to_url failed: " + str(err))
		error_received.emit("Failed to connect to server")


func disconnect_from_relay() -> void:
	if ws != null:
		ws.close()
	_reset_state()


func create_room(player_name: String = "Host") -> void:
	local_player_name = player_name
	_send({TYPE: MSG_CREATE_ROOM, FIELD_NAME: player_name})


func join_room(code: String, player_name: String = "Player") -> void:
	local_player_name = player_name
	_send({TYPE: MSG_JOIN_ROOM, FIELD_CODE: code.to_upper(), FIELD_NAME: player_name})


func leave_room() -> void:
	# With the connection already gone there is nobody to tell, and that is not a problem.
	if is_online():
		_send({TYPE: MSG_LEAVE_ROOM})
	_reset_state()


func start_game() -> void:
	if is_host:
		_send({TYPE: MSG_START_GAME})


func send_game_data(data: Dictionary) -> void:
	_send({TYPE: MSG_GAME_DATA, FIELD_DATA: data})


## Asks the relay to make this machine the host because the host has gone quiet. The
## relay decides: it only agrees if the host has sent nothing at all for a few seconds.
func claim_host() -> void:
	_send({TYPE: MSG_CLAIM_HOST})


## Host only: hands the room to somebody else straight away. Sent when the host walks out
## of a match the others are still playing, so their bots don't stand frozen.
func resign_host() -> void:
	if is_host:
		_send({TYPE: MSG_RESIGN_HOST})


## Host only: lets people join the room again once a match is over.
func reopen_room() -> void:
	if is_host:
		_send({TYPE: MSG_REOPEN_ROOM})


## Asks the relay who hosts the room. The answer arrives as host_changed if this
## machine had it wrong, which heals a missed notice.
func ask_room_info() -> void:
	_asked_info_msec = Time.get_ticks_msec()
	_send({TYPE: MSG_ROOM_INFO})


## True while the socket to the relay is open.
func is_online() -> bool:
	return _connected and ws != null


## Sends one message to the relay. Returns false if it could not go, and says so once
## for each type of message, so a send that silently vanishes can be found in the log.
func _send(msg: Dictionary) -> bool:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		if ws.send_text(JSON.stringify(msg)) == OK:
			return true
	var kind: String = str(msg.get(TYPE, "?"))
	if not dropped_sends.has(kind):
		push_warning(
			"[Network] '%s' was not sent: the connection is not open (said once per type)" % kind
		)
	dropped_sends[kind] = dropped_sends.get(kind, 0) + 1
	send_dropped.emit(msg)
	return false


func _handle_message(text: String) -> void:
	# JSON.parse_string would log an engine error for every frame that is not JSON.
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var msg: Dictionary = json.data
	var type: String = str(msg.get(TYPE, ""))
	if type == MSG_GAME_DATA:
		_on_game_data(msg)
	elif type == MSG_ERROR:
		error_received.emit(str(msg.get(FIELD_MESSAGE, "")))
	elif not _handle_room_message(type, msg):
		_handle_host_message(type, msg)


## Entering a room, and people coming and going. Returns false if type is not one of those.
func _handle_room_message(type: String, msg: Dictionary) -> bool:
	match type:
		"room_created", "room_joined":
			room_code = str(msg.get(FIELD_CODE, ""))
			local_player_id = _whole(msg, FIELD_PLAYER_ID)
			is_host = type == "room_created"
			_take_players(msg)
			if is_host:
				room_created.emit(room_code, local_player_id)
			else:
				room_joined.emit(room_code, local_player_id)
		"player_joined":
			_take_players(msg)
			player_joined.emit(_whole(msg, FIELD_PLAYER_ID), str(msg.get(FIELD_NAME, "")))
		"player_left":
			_take_players(msg)
			player_left.emit(_whole(msg, FIELD_PLAYER_ID), str(msg.get(FIELD_NAME, "")))
		"game_started":
			_take_players(msg)
			game_started.emit(players)
		"room_closed":
			_reset_state()
			room_closed.emit(str(msg.get(FIELD_REASON, "")))
		_:
			return false
	return true


## Who the host is. Anything this script does not know is left alone.
func _handle_host_message(type: String, msg: Dictionary) -> void:
	match type:
		"you_are_host":
			_set_host(local_player_id)
		"host_changed", "room_info":
			if type == "room_info" and _asked_info_msec >= 0:
				ping_msec = Time.get_ticks_msec() - _asked_info_msec
				_asked_info_msec = -1
			if msg.get(FIELD_PLAYERS) is Array:
				players = msg[FIELD_PLAYERS]
			_set_host(_whole(msg, FIELD_HOST_ID, host_id))
		"host_claim_denied":
			host_claim_denied.emit(str(msg.get(FIELD_REASON, "")))


## The relay stamps "from". The payload is whatever the sender put there, so anything
## that isn't a table is dropped here, before a listener can trip on it.
func _on_game_data(msg: Dictionary) -> void:
	var payload: Variant = msg.get(FIELD_DATA)
	var sender: Variant = msg.get(FIELD_FROM)
	if payload is Dictionary and (sender is float or sender is int):
		game_data_received.emit(int(sender), payload)


func _take_players(msg: Dictionary) -> void:
	if msg.get(FIELD_PLAYERS) is Array:
		players = msg[FIELD_PLAYERS]
	_read_host_id()


## A whole number out of a relay message (JSON numbers arrive as floats), or fallback.
func _whole(msg: Dictionary, key: String, fallback: int = 0) -> int:
	var value: Variant = msg.get(key)
	if value is float or value is int:
		return int(value)
	return fallback


## The one place the host changes after the room exists. became_host fires once for the
## machine that takes over, whichever of the relay's two notices arrives first.
func _set_host(new_host_id: int) -> void:
	if new_host_id == host_id and is_host == (new_host_id == local_player_id):
		return
	var was_host: bool = is_host
	host_id = new_host_id
	is_host = new_host_id == local_player_id
	for entry: Variant in players:
		if entry is Dictionary:
			var listed: Dictionary = entry
			listed[PLAYER_IS_HOST] = int(listed.get(PLAYER_ID, 0)) == new_host_id
	if is_host and not was_host:
		became_host.emit()
	host_changed.emit(new_host_id)


func _read_host_id() -> void:
	for entry: Variant in players:
		if entry is Dictionary and (entry as Dictionary).get(PLAYER_IS_HOST, false):
			host_id = int((entry as Dictionary).get(PLAYER_ID, 0))
			return


func _reset_state() -> void:
	room_code = ""
	local_player_id = 0
	is_host = false
	players = []
	host_id = 0
	room_memory = {}
