extends Node
## Walks the room screen: making or joining a room, then ten people in one, as the host in
## every mode and as a guest, by keyboard, mouse and controller. There is no relay. The room
## is set up by hand, and what the screen would send is caught on its way out.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/menus/room_guests_walk_runner.tscn
##       [-- only=outside|host|guest]
##   tests/menus/room_shots.sh out=.shots/room     (the same, with pictures)
## Exits 0 when every check passes. It runs in a save folder of its own.

const LOBBY: PackedScene = preload("res://scenes/lobby.tscn")
const Probe: GDScript = preload("res://tests/ui/hud_probe.gd")
const RowChecks: GDScript = preload("res://tests/menus/room_row_checks.gd")
const COLUMN := "Margin/Panel/Column/"
const NAMES: PackedStringArray = [
	"Sam",
	"Riley",
	"[b]Admin[/b]",
	"Wolfgang-Amadeus-20",
	"Mo",
	"Alexandria 2",
	"WWWWWWWWWWWWWWWWWWWW",
	"WWWWWWWWWWWWWWWWWW 2",
	"Lou",
	"Pat"
]
const SETTLE := 0.3
const OUTSIDE := 0
const HOST := 1
const GUEST := 2

var _probe: Probe
var _lobby: Control
var _rows: RowChecks
## What the screen would have sent to the relay, in order.
var _sent: Array[Dictionary] = []
## The tallest the panel was at the end of any frame so far.
var _tallest: float = 0.0


func _ready() -> void:
	if not WalkHome.is_here():
		get_tree().quit(await WalkHome.run_again(get_tree()))
		return
	if DisplayServer.get_name() == "headless":
		# Without a display the window is square. This makes it the lowest screen there is.
		get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	_probe = Probe.new(get_tree())
	_rows = RowChecks.new(_probe, get_viewport())
	NetworkManager.send_dropped.connect(func(msg: Dictionary) -> void: _sent.append(msg))
	var walks: Dictionary[String, Callable] = {
		"outside": _outside_walk, "host": _host_walk, "guest": _guest_walk
	}
	var only: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("shots="):
			_probe.out_prefix = argument.trim_prefix("shots=")
		elif argument.begins_with("only="):
			only = argument.trim_prefix("only=")
	for part: String in walks:
		if only in ["", part]:
			await walks[part].call()
	var screen: float = get_viewport().get_visible_rect().size.y
	_probe.check(_tallest <= screen, "the panel never outgrew the screen (%d)" % _tallest)
	for failure: String in _probe.failures:
		print("[menus] FAIL: ", failure)
	var count: int = _probe.failures.size()
	print("[menus] %s" % ("PASS" if count == 0 else "FAILED (%d)" % count))
	get_tree().quit(0 if count == 0 else 1)


## Something new in the room draws its lists again. No frame of that may blow the panel up.
func _process(_delta: float) -> void:
	if is_instance_valid(_lobby) and _lobby.is_inside_tree():
		_tallest = maxf(_tallest, _part("").size.y)


## A name and a code typed on the keyboard, and Enter joins.
func _outside_walk() -> void:
	await _open(OUTSIDE)
	await _layout_state("outside")
	_probe.check(_probe.focused_text() == "Create a room", "Create has the focus")
	await _click(_part("Connect/NameRow/NameInput"))
	await _type("Kim")
	await _probe.tap(KEY_TAB)
	await _type("abc234")
	await _probe.tap(KEY_ENTER)
	var wanted: Dictionary = {"type": "join_room", "code": "ABC234", "name": "Kim"}
	_probe.check(_sent == [wanted], "typing a name and a code and Enter joins: %s" % [_sent])
	NetworkManager.error_received.emit("Room not found")
	await _probe.wait(SETTLE)
	_probe.check(_status() == "Room not found", "the screen says why not: " + _status())
	await _layout_state("outside_no_such_room")
	_close()


func _host_walk() -> void:
	for mode: StringName in [&"tdm", &"elimination", &"ffa"] as Array[StringName]:
		await _open(HOST, mode)
		_probe.check(_probe.focused_text() == "START MATCH", "Start has the focus (%s)" % mode)
		await _layout_state("host_%s" % mode)
		if mode == &"tdm":
			await _host_input_state()
			if await _rows.pick_your_base(_lobby):
				await _layout_state("host_tdm_at_base")
		var session: LobbySession = _lobby.get("session")
		if session.room.is_team_mode(session.catalog):
			session.auto_balance()
			await _probe.wait(SETTLE)
			await _layout_state("host_%s_sides" % mode)
			_all_on_red(session)
			await _probe.wait(SETTLE)
			await _layout_state("host_%s_all_on_red" % mode)
		_close()


## The arrow keys go from the top of the screen to Start, and the mouse picks a side.
func _host_input_state() -> void:
	_part("Room/CodeRow/CopyButton").grab_focus()
	var presses: int = 0
	while _probe.focused_text() != "START MATCH" and presses < 12:
		await _probe.tap(KEY_DOWN)
		presses += 1
	_probe.check(presses == 7, "the down key gets from Copy to Start in 7 presses (%d)" % presses)
	var blue: Button = _part("Room/Teams/Team1/Box/JoinButton") as Button
	await _click(blue)
	_probe.check(blue.text == "Leave Blue", "a click on Join Blue joins it: " + blue.text)
	var names: String = _probe.texts(_part("Room/Teams/Team1/Box/List"))
	_probe.check(names == "Sam |  (you) (host)", "and the name stands there: " + names)
	await _click(blue)
	_probe.check(blue.text == "Join Blue", "a second click leaves it: " + blue.text)


func _guest_walk() -> void:
	await _open(GUEST)
	await _layout_state("guest")
	_probe.check(not _part("Room/HostOptions").is_visible_in_tree(), "a guest sets nothing")
	_probe.check(not _part("Footer/StartButton").is_visible_in_tree(), "and has no Start")
	_probe.check(_probe.focused_text() == "Join Red", "the first side has the focus")
	_sent.clear()
	await _probe.pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await _probe.pad_tap(JOY_BUTTON_A)
	_probe.check(_probe.focused_text() == "Leave Blue", "right and A on a controller joins Blue")
	_probe.check(_sent.size() == 1, "and the others are told once (%d)" % _sent.size())
	await _rows.guest_is_told_about_the_base(_lobby, HOST)
	await _layout_state("guest_at_base")
	NetworkManager._handle_message(JSON.stringify({"type": "room_closed", "reason": "idle"}))
	await _probe.wait(SETTLE)
	_probe.check(_status() == LobbyTexts.ROOM_CLOSED, "a closed room says so: " + _status())
	_probe.check(_part("Connect").is_visible_in_tree(), "back at make-or-join")
	await _layout_state("guest_room_closed")
	_close()


## Puts the room screen up, with ten people in the room and this machine as local_id.
func _open(local_id: int, mode: StringName = &"tdm") -> void:
	_sent.clear()
	NetworkManager.room_code = "" if local_id == OUTSIDE else "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.host_id = OUTSIDE if local_id == OUTSIDE else HOST
	NetworkManager.is_host = local_id == HOST
	for index: int in NAMES.size() if local_id != OUTSIDE else 0:
		var id: int = index + 1
		var player: Dictionary = {"id": float(id), "name": NAMES[index], "isHost": id == HOST}
		NetworkManager.players.append(player)
	# Nothing polls the socket, so nobody finds out that there is no relay behind it.
	NetworkManager.set_process(false)
	NetworkManager.ws = WebSocketPeer.new()
	NetworkManager._connected = true
	_lobby = LOBBY.instantiate() as Control
	add_child(_lobby)
	if local_id == HOST:
		var session: LobbySession = _lobby.get("session")
		for index: int in NAMES.size():
			session.room.versions[index + 1] = NetProtocol.PROTOCOL_VERSION
		session.edit(func(room: LobbyRoom) -> void: room.mode_key = mode)
		session.edit(func(room: LobbyRoom) -> void: room.team_size = LobbyRoom.MAX_TEAM_SIZE)
	await _probe.wait(SETTLE)
	# A room that has just opened takes no press for a moment.
	while _lobby.get_node(^"ClickGuard").is_processing_input():
		await get_tree().process_frame


func _close() -> void:
	remove_child(_lobby)
	_lobby.free()
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager._reset_state()


## The panel is in the middle of the screen, and nothing in it is cut off.
func _layout_state(label: String) -> void:
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var panel: Rect2 = (_part("").get_parent() as Control).get_global_rect()
	_probe.check(view.encloses(panel), "the panel is on screen (%s): %s" % [label, panel])
	var middle: float = panel.get_center().x - view.get_center().x
	_probe.check(absf(middle) <= 1.0, "and in the middle (%.1f px off)" % middle)
	var needs: Vector2 = _part("").get_combined_minimum_size()
	_probe.check(needs.y <= _part("").size.y + 0.5, "everything has its place (%s)" % needs)
	var footer: Rect2 = _part("Footer").get_global_rect()
	_probe.check(view.encloses(footer), "the buttons at the bottom are on screen")
	_rows.none_clipped(_lobby)
	_check_names()
	_probe.check(_probe.smallest_font(_lobby) >= 14, "no text under 14 px")
	var formatted: Array[Node] = _lobby.find_children("*", "RichTextLabel", true, false)
	_probe.check(formatted.is_empty(), "names are on plain labels only")
	await _probe.shot(label)


## A long name in a team's box is cut before its number and marks, never through them.
func _check_names() -> void:
	for team: Node in _part("Room/Teams").get_children():
		var list: Control = team.get_node("Box/List") as Control
		for node: Node in list.get_children():
			var line: TaggedName = node as TaggedName
			if not line.is_visible_in_tree() or line.ending.text == "":
				continue
			var ending: Rect2 = line.ending.get_global_rect()
			var whole: bool = ending.size.x >= line.ending.get_combined_minimum_size().x - 0.5
			_probe.check(
				whole and list.get_global_rect().grow(0.5).encloses(ending),
				"%s keeps its ending%s" % [line.front.text, line.ending.text]
			)


func _all_on_red(session: LobbySession) -> void:
	for index: int in NAMES.size():
		session.room.pick(index + 1, 0)
	session.edit(func(_room: LobbyRoom) -> void: pass)


func _part(path: String) -> Control:
	return _lobby.get_node((COLUMN + path).trim_suffix("/")) as Control


func _status() -> String:
	return (_part("Status") as Label).text


## A left click on the middle of a control, as real input.
func _click(control: Control) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = get_viewport().get_final_transform() * control.get_global_rect().get_center()
	click.global_position = click.position
	for pressed: bool in [true, false] as Array[bool]:
		var event: InputEventMouseButton = click.duplicate()
		event.pressed = pressed
		Input.parse_input_event(event)
		await _probe.frames(2)


## Letters and digits, each as a key that goes down and comes up.
func _type(text: String) -> void:
	for letter: String in text:
		for pressed: bool in [true, false] as Array[bool]:
			var event := InputEventKey.new()
			event.keycode = OS.find_keycode_from_string(letter.to_upper())
			event.unicode = letter.unicode_at(0) if pressed else 0
			event.pressed = pressed
			Input.parse_input_event(event)
			await _probe.frames(1)
