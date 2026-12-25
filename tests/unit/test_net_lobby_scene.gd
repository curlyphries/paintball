extends "res://tests/unit/lobby_screen_kit.gd"
## The room screen in a room: what shows for the host and for a guest, and that every control
## can be reached and left with a controller or the arrow keys.


func test_the_host_sees_the_room_the_choices_and_start() -> void:
	_open_in_room(HOST)
	assert_true(_node(ROOM).is_visible_in_tree())
	assert_false(_node(CONNECT).is_visible_in_tree())
	assert_eq((_node(ROOM + "CodeRow/RoomCodeLabel") as Label).text, "ROOM CODE: TEST01")
	assert_false(_node("Margin/Panel/Column/Title").visible, "the room needs the height")
	assert_true(_node(ROOM + "HostOptions").is_visible_in_tree())
	var rows: Array[String] = []
	for row: Node in _node(ROOM + "HostOptions").get_children():
		if (row as MenuOptionRow).visible:
			rows.append((row as MenuOptionRow).title())
	var wanted: Array[String] = ["Game mode", "Map", "Team size", "Bot difficulty"]
	wanted.append_array(["Match length", "Score to win", "When tagged"])
	assert_eq(rows, wanted)
	assert_true(_node(ROOM + "HostButtons/ShuffleButton").is_visible_in_tree())
	assert_true(_node(ROOM + "HostButtons/BalanceButton").is_visible_in_tree())
	assert_eq(_focused(), _node(FOOTER + "StartButton"), "Start has focus for the host")
	_check_every_control_can_be_left()


func test_the_host_can_reach_every_control_going_down() -> void:
	_open_in_room(HOST)
	var seen: Array[String] = _walk(_node(ROOM + "CodeRow/CopyButton"), SIDE_BOTTOM, 8)
	assert_eq(seen.slice(0, 2), ["CopyButton", "JoinButton"])
	var left: Array[String] = ["Game mode", "Team size", "Match length", "When tagged"]
	assert_eq(_row_titles(seen.slice(2, 6)), left)
	assert_eq(seen[6], "ShuffleButton")
	assert_eq(seen[7], "StartButton")
	# The right-hand column is walked the same way. The row alone on the last line is in both.
	var right: Array[String] = _walk(_node(ROOM + "Teams/Team1/Box/JoinButton"), SIDE_BOTTOM, 5)
	assert_eq(
		_row_titles(right.slice(1, 5)), ["Map", "Bot difficulty", "Score to win", "When tagged"]
	)
	var red: Control = _node(ROOM + "Teams/Team0/Box/JoinButton")
	assert_eq(red.find_valid_focus_neighbor(SIDE_RIGHT), _node(ROOM + "Teams/Team1/Box/JoinButton"))


func test_a_row_with_nothing_to_set_is_left_out_and_the_walk_closes_up() -> void:
	_open_in_room(HOST)
	var session: LobbySession = _lobby.get("session")
	# Everyone for themselves: no base to come back at, and no teams to shuffle.
	session.edit(func(room: LobbyRoom) -> void: room.mode_key = &"ffa")
	var shown: Array[String] = []
	for row: Node in _node(ROOM + "HostOptions").get_children():
		if (row as MenuOptionRow).visible:
			shown.append((row as MenuOptionRow).title())
	assert_false(shown.has("When tagged"))
	assert_eq(shown.size(), 6)
	assert_eq(shown[2], "Players", "no teams, so it isn't called Team size")
	assert_eq(shown.slice(4), ["Match length", "Score to win"], "side by side on the last line")
	# Nobody picks a side here, so no team buttons lead to a second column: one list.
	var seen: Array[String] = _walk(_node(ROOM + "CodeRow/CopyButton"), SIDE_BOTTOM, 8)
	assert_eq(_row_titles(seen.slice(1, 7)), shown, "every row is on the way down")
	assert_eq(seen[7], "StartButton")
	var back: Array[String] = _walk(_node(FOOTER + "StartButton"), SIDE_TOP, 7)
	back.reverse()
	assert_eq(_row_titles(back.slice(0, 6)), shown, "and on the way back up")
	_check_every_control_can_be_left()


func test_the_length_row_steps_and_the_room_takes_the_pick() -> void:
	_open_in_room(HOST)
	var session: LobbySession = _lobby.get("session")
	var row: MenuOptionRow = null
	for child: Node in _node(ROOM + "HostOptions").get_children():
		if (child as MenuOptionRow).title() == "Match length":
			row = child as MenuOptionRow
	assert_eq(row.value_text(), "5 minutes")
	assert_eq(row.hint(), "Usual: 5 minutes")
	row.step(1)
	assert_eq(row.value_text(), "8 minutes")
	assert_eq(session.room.time_limit_seconds, 480)
	row.step(-1)
	assert_eq(session.room.time_limit_seconds, -1, "back on the usual, the mode keeps its own")


func test_picking_a_side_moves_the_player_into_that_column() -> void:
	_open_in_room(HOST)
	var blue_button: Button = _node(ROOM + "Teams/Team1/Box/JoinButton") as Button
	assert_eq(blue_button.text, "Join Blue")
	assert_string_contains((_node(ROOM + "Undecided") as Label).text, "P1")
	blue_button.pressed.emit()
	assert_eq(blue_button.text, "Leave Blue")
	var names: Array[String] = _names_in(ROOM + "Teams/Team1/Box/List")
	assert_eq(names.size(), 1)
	assert_string_contains(names[0], "P1 (you) (host)")
	blue_button.pressed.emit()
	assert_eq(blue_button.text, "Join Blue", "pressing your own side steps back out")


## Names other people picked are shown as the letters they are. The box never gets higher than
## five lines, or START MATCH would be pushed off a small screen.
func test_ten_people_on_one_side_take_five_lines() -> void:
	_open_in_room(HOST)
	var session: LobbySession = _lobby.get("session")
	for id: int in range(3, 11):
		NetworkManager.players.append({"id": float(id), "name": "[b]P%d[/b]" % id, "isHost": false})
	for id: int in range(1, 6):
		session.room.pick(id, 0)
	session.edit(func(_room: LobbyRoom) -> void: pass)
	var list: GridContainer = _node(ROOM + "Teams/Team0/Box/List") as GridContainer
	assert_eq(list.columns, 1)
	await wait_process_frames(2)
	var five_lines: float = list.size.y
	for id: int in range(6, 11):
		session.room.pick(id, 0)
	session.edit(func(_room: LobbyRoom) -> void: pass)
	await wait_process_frames(2)
	assert_eq(list.columns, 2)
	assert_almost_eq(list.size.y, five_lines, 0.5)
	assert_string_starts_with(_names_in(ROOM + "Teams/Team0/Box/List")[2], "[b]P3[/b]")


func test_somebody_who_is_not_ready_is_marked_and_the_host_is_told_what_that_means() -> void:
	_open_in_room(HOST)
	var session: LobbySession = _lobby.get("session")
	session.edit(func(room: LobbyRoom) -> void: room.pick(GUEST, 1))
	assert_eq(_names_in(ROOM + "Teams/Team1/Box/List"), ["P2 (not ready)"])
	assert_string_starts_with(
		(_node(FOOTER + "FooterNote") as Label).text, "Not ready: still loading"
	)
	NetworkManager.game_data_received.emit(GUEST, NetProtocol.hello("P2"))
	assert_eq(_names_in(ROOM + "Teams/Team1/Box/List"), ["P2"])
	assert_eq((_node(FOOTER + "FooterNote") as Label).text, "Empty places are filled with bots.")


func test_shuffle_and_auto_balance_place_everyone() -> void:
	_open_in_room(HOST)
	(_node(ROOM + "HostButtons/ShuffleButton") as Button).pressed.emit()
	var red: int = _names_in(ROOM + "Teams/Team0/Box/List").size()
	var blue: int = _names_in(ROOM + "Teams/Team1/Box/List").size()
	assert_eq(red + blue, 2)
	assert_eq(red, 1, "two people shuffle to one a side")
	assert_false(_node(ROOM + "Undecided").visible)
	(_node(ROOM + "Teams/Team%d/Box/JoinButton" % _side_of_host()) as Button).pressed.emit()
	(_node(ROOM + "HostButtons/BalanceButton") as Button).pressed.emit()
	assert_false(_node(ROOM + "Undecided").visible, "auto-balance placed the undecided host")


func test_a_guest_sees_the_hosts_choices_but_cannot_change_or_start() -> void:
	_open_in_room(GUEST)
	assert_false(_node(FOOTER + "StartButton").visible)
	assert_false(_node(ROOM + "HostOptions").is_visible_in_tree())
	assert_false(_node(ROOM + "HostButtons").is_visible_in_tree())
	assert_true(_node(ROOM + "Summary").is_visible_in_tree())
	assert_eq((_node(ROOM + "Summary") as Label).text, "Waiting for the host...")
	assert_eq(_focused(), _node(ROOM + "Teams/Team0/Box/JoinButton"), "a side to pick has focus")
	_check_every_control_can_be_left()


func test_a_different_version_shows_the_message_and_locks_the_buttons() -> void:
	_open_in_room(GUEST)
	var hello: Dictionary = NetProtocol.hello("P1")
	hello["proto"] = NetProtocol.PROTOCOL_VERSION + 1
	NetworkManager.game_data_received.emit(HOST, hello)
	assert_eq(_status(), MatchLaunch.WRONG_VERSION)
	assert_true((_node(ROOM + "Teams/Team0/Box/JoinButton") as Button).disabled)


func test_copy_only_says_copied_when_it_was() -> void:
	_open_in_room(HOST)
	var box: LineEdit = _node(ROOM + "CodeRow/InviteLinkInput") as LineEdit
	# This test run has no clipboard (as a page served over plain http has none).
	(_node(ROOM + "CodeRow/CopyButton") as Button).pressed.emit()
	assert_eq(_status(), "Copy this code and send it to your friends.")
	assert_eq(box.text, "TEST01", "the text is in the box")
	assert_eq(box.get_selected_text(), "TEST01", "selected, ready to copy by hand")
	assert_eq(_focused(), box)
	_lobby.call("show_copy_result", true, "TEST01", "code")
	assert_eq(_status(), "Copied. Send it to your friends.")
	_lobby.call("show_copy_result", false, "https://example.invalid/?code=TEST01", "link")
	assert_eq(_status(), "Copy this link and send it to your friends.")
	assert_eq(box.get_selected_text(), "https://example.invalid/?code=TEST01")


func test_a_guest_whose_host_went_quiet_is_offered_the_room() -> void:
	_open_in_room(GUEST)
	var take_over: Button = _node(FOOTER + "TakeOverButton") as Button
	assert_false(take_over.visible, "not while the host is there")
	var session: LobbySession = _lobby.get("session")
	for frame: int in 110:
		session._process(0.1)
	assert_true(take_over.visible)
	assert_eq((_node(FOOTER + "FooterNote") as Label).text, "The host has gone quiet.")
	assert_eq((_node(ROOM + "Summary") as Label).text, "The host has gone quiet.")
	_check_every_control_can_be_left()
	assert_eq(_node(FOOTER + "BackButton").find_valid_focus_neighbor(SIDE_RIGHT), take_over)
	NetworkManager.game_data_received.emit(
		HOST, NetProtocol.lobby_state(session.room.options(), {})
	)
	session._process(0.1)
	assert_false(take_over.visible, "the host spoke: the offer goes away")


func test_start_is_not_offered_while_the_others_are_still_in_a_match() -> void:
	NetworkManager.room_memory = {MatchLaunch.LEFT_LIVE_KEY: true}
	_open_in_room(HOST)
	var start: Button = _node(FOOTER + "StartButton") as Button
	assert_true(start.disabled)
	var note: String = "A match is still being played. You can rejoin when it ends."
	assert_eq((_node(FOOTER + "FooterNote") as Label).text, note)
	_lobby.call("start_match")
	assert_eq(_status(), note)
	var session: LobbySession = _lobby.get("session")
	for frame: int in 70:
		session._process(0.1)
	assert_false(start.disabled, "nothing heard from the match for a while: it is over")


func _names_in(list_path: String) -> Array[String]:
	var names: Array[String] = []
	for child: Node in _node(list_path).get_children():
		if not child.is_queued_for_deletion():
			var who: TaggedName = child as TaggedName
			names.append(who.front.text + who.ending.text)
	return names


func _side_of_host() -> int:
	return (_lobby.get("session") as LobbySession).room.team_of(HOST)


## The titles of the host's rows with these node names.
func _row_titles(names: Array[String]) -> Array[String]:
	var titles: Array[String] = []
	for row_name: String in names:
		var row := _node(ROOM + "HostOptions").get_node_or_null(row_name) as MenuOptionRow
		titles.append(row.title() if row != null else row_name)
	return titles
