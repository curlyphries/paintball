extends Control
## The online room screen. Make or join a room, pick a side, and (host) choose the match
## and start it. What the room has agreed lives in LobbySession. This only draws it.

const MAIN_MENU_SCENE := "res://scenes/main_menu.tscn"
const CONNECT_TIMEOUT := 8.0
## The panel is never bigger than this, and has at least EDGE of room around it.
const MAX_PANEL := Vector2(1000.0, 700.0)
const EDGE := 18.0

## Tests point this at a local relay. Empty means the page's own address in a browser
## and the project setting everywhere else.
var relay_url: String = ""
var session: LobbySession

var _choices: LobbyChoices
var _rows: RoomOptionRows
var _leaving: bool = false
var _connecting: bool = false
## Asks the server for a room, and not twice while it has not answered.
var _entry := RoomEntry.new()
## Keeps Create and Join switched off for a moment when a room ends: somebody may still be
## playing, and their next jump would make a new room.
var _guard := TypingGuard.new()

@onready var _margin: MarginContainer = $Margin
@onready var _title: Label = $Margin/Panel/Column/Title
@onready var _status: Label = $Margin/Panel/Column/Status
@onready var _connect: Control = $Margin/Panel/Column/Connect
@onready var _name_input: LineEdit = $Margin/Panel/Column/Connect/NameRow/NameInput
@onready var _code_input: LineEdit = $Margin/Panel/Column/Connect/CodeRow/CodeInput
@onready var _create_button: Button = $Margin/Panel/Column/Connect/ConnectButtons/CreateButton
@onready var _join_button: Button = $Margin/Panel/Column/Connect/ConnectButtons/JoinButton
@onready var _room: Control = $Margin/Panel/Column/Room
@onready var _code_label: Label = $Margin/Panel/Column/Room/CodeRow/RoomCodeLabel
@onready var _invite_link: LineEdit = $Margin/Panel/Column/Room/CodeRow/InviteLinkInput
@onready var _copy_button: Button = $Margin/Panel/Column/Room/CodeRow/CopyButton
@onready var _teams: Control = $Margin/Panel/Column/Room/Teams
@onready var _undecided: Label = $Margin/Panel/Column/Room/Undecided
@onready var _host_options: GridContainer = $Margin/Panel/Column/Room/HostOptions
@onready var _host_buttons: Control = $Margin/Panel/Column/Room/HostButtons
@onready var _shuffle_button: Button = $Margin/Panel/Column/Room/HostButtons/ShuffleButton
@onready var _balance_button: Button = $Margin/Panel/Column/Room/HostButtons/BalanceButton
@onready var _summary: Label = $Margin/Panel/Column/Room/Summary
@onready var _back_button: Button = $Margin/Panel/Column/Footer/BackButton
@onready var _footer_note: Label = $Margin/Panel/Column/Footer/FooterNote
@onready var _take_over_button: Button = $Margin/Panel/Column/Footer/TakeOverButton
@onready var _start_button: Button = $Margin/Panel/Column/Footer/StartButton


func _ready() -> void:
	MenuPad.ensure_actions()
	session = LobbySession.new()
	session.name = "Session"
	add_child(session)
	add_child(_guard)
	_choices = LobbyChoices.new(session)
	_wire_signals()
	_rows = RoomOptionRows.new(_choices, _host_options)
	resized.connect(_fit_panel)
	_fit_panel()
	for box: LineEdit in [_name_input, _code_input] as Array[LineEdit]:
		BrowserKeys.fit_box(box)
	_code_input.text = RoomLinks.code_from_page()
	if _code_input.text != "":
		show_status("Your friend's room code is filled in. Add your name and press Join.")
	if session.in_room() and not NetworkManager.is_online():
		# Back from a match that lost its connection: the room is gone.
		NetworkManager.leave_room()
		_guard.hold()
		show_status("The connection to the room was lost.")
	else:
		_on_room_entered()
	_show_waiting_notice()
	_refresh()
	_focus_default()
	# PLAY ONLINE pressed twice in a row must not make a room.
	ClickGuard.hold_screen(self)


func _wire_signals() -> void:
	session.changed.connect(_refresh)
	session.notice.connect(show_status)
	_guard.let_go.connect(_refresh)
	_entry.gave_up.connect(show_status.bind(LobbyTexts.NO_ANSWER))
	NetworkManager.error_received.connect(_on_error)
	NetworkManager.disconnected_from_server.connect(_on_disconnected)
	NetworkManager.room_closed.connect(_on_room_closed)
	NetworkManager.room_created.connect(_on_room_entered.unbind(2))
	NetworkManager.room_joined.connect(_on_room_entered.unbind(2))
	_create_button.pressed.connect(func() -> void: create_room(_name_input.text))
	_join_button.pressed.connect(_on_join_pressed)
	_code_input.text_submitted.connect(func(_text: String) -> void: _on_join_pressed())
	_copy_button.pressed.connect(_on_copy_pressed)
	_back_button.pressed.connect(leave)
	_start_button.pressed.connect(start_match)
	_take_over_button.pressed.connect(session.take_over)
	_shuffle_button.pressed.connect(session.shuffle_teams)
	_balance_button.pressed.connect(session.auto_balance)
	for team_id: int in LobbyRoom.TEAM_COUNT:
		_team_button(team_id).pressed.connect(_on_team_pressed.bind(team_id))


func _process(_delta: float) -> void:
	_entry.tick(Time.get_ticks_msec())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		leave()


## Connects if needed, then makes a room with this machine as its host.
func create_room(player_name: String) -> void:
	if await _connect_to_relay():
		_entry.create(LobbyPlayers.typed_name(player_name, "Host"))


## Connects if needed, then joins the room with this code.
func join_room(code: String, player_name: String) -> void:
	var wanted: String = code.strip_edges().to_upper()
	if wanted.length() != RoomLinks.CODE_LENGTH:
		show_status("A room code is %d letters and numbers." % RoomLinks.CODE_LENGTH)
		return
	if await _connect_to_relay():
		_entry.join(wanted, LobbyPlayers.typed_name(player_name, "Player"))


func pick_team(team_id: int) -> void:
	session.pick_team(team_id)


## Host only. Loads the match on every machine in the room.
func start_match() -> void:
	var problem: String = session.start()
	if problem != "":
		show_status(problem)


## Leaves the room and goes back to the main menu.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	if session.in_room():
		NetworkManager.leave_room()
	NetworkManager.disconnect_from_relay()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func show_status(text: String) -> void:
	_status.text = text


## True once a room may be made or joined.
func _connect_to_relay() -> bool:
	if _connecting:
		return false
	if NetworkManager.is_online():
		return true
	_connecting = true
	show_status("Connecting...")
	_refresh()
	var address: String = relay_url if relay_url != "" else RoomLinks.relay_url()
	NetworkManager.connect_to_relay(address)
	var waited: float = 0.0
	# The socket is dropped as soon as it is clear that nobody lets it in.
	while NetworkManager.ws != null and not NetworkManager.is_online() and waited < CONNECT_TIMEOUT:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_connecting = false
	if not NetworkManager.is_online():
		show_status(LobbyTexts.not_reached(address, NetworkManager.close_code))
	_refresh()
	return NetworkManager.is_online()


func _refresh() -> void:
	var in_room: bool = session.in_room()
	_connect.visible = not in_room
	_room.visible = in_room
	# The room needs the height, and its code is heading enough.
	_title.visible = not in_room
	_create_button.disabled = _connecting or _guard.is_holding()
	_join_button.disabled = _create_button.disabled
	_start_button.visible = in_room and session.is_host()
	# Never offered while the others are still in a match: it would pull them out of it.
	_start_button.disabled = session.blocked_reason != "" or session.match_running()
	_take_over_button.visible = in_room and session.host_quiet()
	_back_button.text = "Leave room" if in_room else "Back"
	if in_room:
		_refresh_room()
	else:
		_footer_note.text = ""
	_wire_focus()


func _refresh_room() -> void:
	var code: String = NetworkManager.room_code
	var link: String = RoomLinks.invite_link(code)
	_code_label.text = "ROOM CODE: " + code
	_invite_link.text = link
	_copy_button.text = "Copy link" if link != "" else "Copy code"
	var team_mode: bool = session.room.is_team_mode(session.catalog)
	for team_id: int in LobbyRoom.TEAM_COUNT:
		_fill_team(team_id, team_mode)
	_undecided.text = LobbyTexts.undecided(session)
	_undecided.visible = _undecided.text != ""
	var hosting: bool = session.is_host()
	_host_options.visible = hosting
	_host_buttons.visible = hosting and team_mode
	_summary.visible = not hosting
	_summary.text = _choices.summary()
	_footer_note.text = LobbyTexts.footer_note(session)
	if hosting:
		_rows.refresh()
	if session.blocked_reason != "":
		show_status(session.blocked_reason)
	elif _status.text == MatchLaunch.WRONG_VERSION:
		# The room has a host on this version now.
		show_status(LobbyTexts.welcome(session))


func _fill_team(team_id: int, team_mode: bool) -> void:
	var def: TeamDef = session.catalog.teams[team_id % session.catalog.teams.size()]
	var box: Node = _teams.get_child(team_id).get_node("Box")
	var title: Label = box.get_node("Title")
	var list: GridContainer = box.get_node("List")
	var button: Button = _team_button(team_id)
	title.text = def.display_name.to_upper() if team_mode else "EVERYONE FOR THEMSELVES"
	title.add_theme_color_override(&"font_color", def.color.lightened(0.35))
	_teams.get_child(team_id).visible = team_mode or team_id == 0
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var mine: bool = false
	for player: Dictionary in session.players():
		if team_mode and player["team"] != team_id:
			continue
		var line := TaggedName.new()
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.setup(player["name"], LobbyTexts.marks(session, player))
		list.add_child(line)
		mine = mine or player["id"] == session.local_id()
	# Ten names in one box still have to leave room for the buttons under it.
	list.columns = 1 if list.get_child_count() <= LobbyRoom.MAX_TEAM_SIZE else 2
	button.visible = team_mode
	button.text = ("Leave %s" if mine else "Join %s") % def.display_name
	button.disabled = session.blocked_reason != ""


## Something the match left for the lobby to say, such as why this machine is back here.
func _show_waiting_notice() -> void:
	var line: String = str(NetworkManager.room_memory.get(MatchLaunch.NOTICE_KEY, ""))
	if line != "":
		NetworkManager.room_memory.erase(MatchLaunch.NOTICE_KEY)
		_guard.hold()
		show_status(line)


func _team_button(team_id: int) -> Button:
	return _teams.get_child(team_id).get_node("Box/JoinButton")


## Says which control up, down, left and right lead to, for a controller or the arrow keys.
## The screen is two columns side by side that share their first and last controls.
func _wire_focus() -> void:
	var last: Control = _back_button
	if _start_button.visible:
		last = _start_button
	elif _take_over_button.visible:
		last = _take_over_button
	var left: Array[Control] = [_copy_button]
	var right: Array[Control] = [_copy_button]
	if _connect.visible:
		left = [_name_input, _code_input, _create_button]
		right = [_name_input, _code_input, _join_button]
	else:
		if _team_button(0).visible:
			left.append(_team_button(0))
			right.append(_team_button(1))
		if _host_options.visible:
			_rows.add_to_columns(left, right, _team_button(0).visible)
		if _host_buttons.visible:
			left.append(_shuffle_button)
			right.append(_balance_button)
	left.append(last)
	right.append(last)
	# Right first, so the controls both columns share end up pointing down the left one.
	MenuFocus.chain_vertical(right)
	MenuFocus.chain_vertical(left)
	for index: int in left.size():
		if left[index] != right[index]:
			MenuFocus.chain_horizontal([left[index], right[index]])
	MenuFocus.chain_horizontal([_back_button, _take_over_button, _start_button])
	if last != _back_button:
		MenuFocus.set_vertical([_back_button], left[left.size() - 2], left[0])
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused == null or not focused.is_visible_in_tree():
		_focus_default()


func _focus_default() -> void:
	if not _room.visible:
		(_code_input if _code_input.text != "" else _create_button).grab_focus()
	elif _start_button.visible and not _start_button.disabled:
		_start_button.grab_focus()
	elif _team_button(0).visible:
		_team_button(0).grab_focus()
	else:
		_back_button.grab_focus()


## Keeps the panel in the middle, whatever the window is.
func _fit_panel() -> void:
	var beside: int = int(maxf(EDGE, (size.x - MAX_PANEL.x) * 0.5))
	var above: int = int(maxf(EDGE, (size.y - MAX_PANEL.y) * 0.5))
	_margin.add_theme_constant_override(&"margin_left", beside)
	_margin.add_theme_constant_override(&"margin_right", beside)
	_margin.add_theme_constant_override(&"margin_top", above)
	_margin.add_theme_constant_override(&"margin_bottom", above)


## Also Enter in the box for the code, which can have the focus when a room ends.
func _on_join_pressed() -> void:
	if not _join_button.disabled:
		join_room(_code_input.text, _name_input.text)


func _on_team_pressed(team_id: int) -> void:
	var already: bool = session.room.team_of(session.local_id()) == team_id
	pick_team(TeamRoster.NO_TEAM if already else team_id)


func _on_copy_pressed() -> void:
	var link: String = RoomLinks.invite_link(NetworkManager.room_code)
	var text: String = link if link != "" else NetworkManager.room_code
	var copied: bool = await RoomLinks.copy_to_clipboard(text, get_tree())
	show_copy_result(copied, text, "link" if link != "" else "code")


## Says "Copied" only when it was. Otherwise the text is put in the box, selected, for
## the player to copy by hand (a browser may have no clipboard, or may refuse it).
func show_copy_result(copied: bool, text: String, what: String) -> void:
	if copied:
		show_status(LobbyTexts.COPIED)
		return
	_invite_link.text = text
	_invite_link.focus_mode = Control.FOCUS_ALL
	_invite_link.grab_focus()
	_invite_link.select_all()
	show_status(LobbyTexts.COPY_BY_HAND % what)


## The room opens on this screen, also when it was there already and the screen is new. A
## second press on Create or Join that comes in now was not meant for START MATCH.
func _on_room_entered() -> void:
	# The session hears first, and may have turned the room down.
	if session.in_room():
		ClickGuard.hold_screen(self)
		show_status(LobbyTexts.welcome(session))


func _on_error(message: String) -> void:
	show_status(RelayLine.clean(message))
	_refresh()


func _on_room_closed(_reason: String) -> void:
	_guard.hold()
	show_status(LobbyTexts.ROOM_CLOSED)
	_refresh()


func _on_disconnected() -> void:
	if _leaving:
		return
	# Outside a room nothing changes under anybody, and Join can be pressed right away.
	if session.in_room():
		_guard.hold()
	NetworkManager.leave_room()
	show_status(LobbyTexts.LOST)
	_refresh()
