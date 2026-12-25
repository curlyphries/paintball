extends "res://tests/unit/lobby_screen_kit.gd"
## Somebody presses Create or Join twice, and the room comes up between the two. The focus
## stands on START MATCH by then, and the mouse is often over it. The second press must do
## nothing there. Every press is a real one, from the keyboard, a controller or the mouse.

const DoublePress := preload("res://tests/menus/double_press.gd")
const OUTSIDE := 0
const START := "StartButton"
const JOIN_A_SIDE := "JoinButton"
const LEAVE := "BackButton"
const CREATE := "CreateButton"
## The screen stands over the test runner's own window, which would take half of the clicks.
const OVER_THE_RUNNER := 1000

var _hands := DoublePress.new()
## The buttons that were pressed since the screen opened, by name.
var _pressed: Array[String] = []


## After a match this screen opens with the room in it.
func test_the_second_press_does_not_start_the_match() -> void:
	for how: String in DoublePress.WAYS:
		await _open_quietly(HOST)
		await _check_a_double_press(how, START)
		_close()


func test_nor_when_the_room_is_made_on_the_screen_that_is_up() -> void:
	for how: String in DoublePress.WAYS:
		await _open_quietly(OUTSIDE)
		await wait_seconds(1.0)
		_enter("room_created", HOST)
		await _check_a_double_press(how, START)
		_close()


func test_somebody_who_joins_picks_no_side_with_it() -> void:
	for how: String in DoublePress.WAYS:
		await _open_quietly(OUTSIDE)
		await wait_seconds(1.0)
		_enter("room_joined", GUEST)
		await _check_a_double_press(how, JOIN_A_SIDE)
		_close()


## Where everybody is on their own there is no side to pick, and the focus is on the way out.
func test_and_does_not_leave_again() -> void:
	var alone := LobbyRoom.new()
	alone.mode_key = &"ffa"
	for how: String in DoublePress.WAYS:
		NetworkManager.room_memory = {LobbySession.MEMORY_KEY: alone.to_memory()}
		await _open_quietly(GUEST)
		await _check_a_double_press(how, LEAVE)
		_close()


## The main menu's PLAY ONLINE leads here, in no room yet.
func test_play_online_pressed_twice_makes_no_room() -> void:
	for how: String in DoublePress.WAYS:
		await _open_quietly(OUTSIDE)
		await _check_a_double_press(how, CREATE)
		_close()


## "Leave match" leads here as well, and the connection may be gone by then. Create and Join
## are switched off for longer than this then, but the way out is not.
func test_leave_match_pressed_twice_does_not_lead_out() -> void:
	NetworkManager.room_code = "TEST01"
	await _open_quietly(OUTSIDE)
	assert_eq(_status(), "The connection to the room was lost.")
	var way_out: Vector2 = _node(FOOTER + LEAVE).get_global_rect().get_center()
	_hands.click(way_out)
	assert_eq(_pressed, [])
	await wait_seconds(ClickGuard.SCREEN_SECONDS)
	_hands.click(way_out)
	assert_eq(_pressed, [LEAVE])


## The mouse was over something on the screen before: anything can be there now.
func test_a_click_does_nothing_wherever_it_lands() -> void:
	for seat: int in [HOST, GUEST] as Array[int]:
		await _open_quietly(seat)
		var buttons: Array[BaseButton] = _buttons_on_screen()
		assert_gte(buttons.size(), 4, "there are some")
		for button: BaseButton in buttons:
			_hands.click(button.get_global_rect().get_center())
		assert_eq(_pressed, [], "seat %d" % seat)
		_close()


## Nobody is to see that the button waits: it is not grey, does not blink and keeps the focus.
func test_the_button_looks_no_different_meanwhile() -> void:
	await _open_quietly(HOST)
	var start: Button = _focused() as Button
	var spot: Vector2 = start.get_global_rect().get_center()
	_hands.point_at(spot)
	await wait_process_frames(2)
	var look: Array = _look_of(start)
	var enter: InputEventKey = _hands.key_event(KEY_ENTER)
	_hands.push(enter, true)
	assert_eq(_look_of(start), look, "with Enter down")
	_hands.click(spot)
	assert_eq(_look_of(start), look, "after a click")
	assert_eq(look, [false, true, true, Color.WHITE, Control.MOUSE_FILTER_STOP, false])
	await wait_seconds(ClickGuard.SCREEN_SECONDS)
	assert_eq(_look_of(start), look, "and when it works again")
	_hands.push(enter, false)
	assert_eq(_pressed, [], "a key that went down too early does nothing when it comes up")


## A browser can take a second for the first frame of a new screen, and hands over what was
## pressed meanwhile after it.
func test_a_long_first_frame_does_not_use_the_moment_up() -> void:
	await _open_quietly(HOST)
	var guard: ClickGuard = _lobby.get_node_or_null(^"ClickGuard") as ClickGuard
	assert_not_null(guard)
	if guard != null:
		guard._process(2.0)
	_hands.tap_key(KEY_ENTER)
	assert_eq(_pressed, [])


func test_only_presses_are_stopped() -> void:
	await _open_quietly(HOST)
	_hands.tap_key(KEY_UP)
	assert_ne(String(_focused().name), START, "the arrow keys walk")
	_close()
	await _open_quietly(OUTSIDE)
	var box: LineEdit = _node(CONNECT + "NameRow/NameInput") as LineEdit
	box.grab_focus()
	for letter: String in "a b":
		var key: InputEventKey = _hands.key_event(KEY_SPACE if letter == " " else KEY_NONE)
		key.unicode = letter.unicode_at(0)
		_hands.push(key, true)
	assert_eq(box.text, "a b", "and a space goes into a text box")


## A friend's link opens this screen with their code filled in and the focus on it.
func test_a_friends_code_can_be_sent_at_once() -> void:
	_open()
	var code: LineEdit = _node(CONNECT + "CodeRow/CodeInput") as LineEdit
	code.text = "ABC"
	code.grab_focus()
	_hands.tap_key(KEY_ENTER)
	assert_string_starts_with(_status(), "A room code is", "it was looked at: a short one")


func _open() -> void:
	var layer := CanvasLayer.new()
	layer.layer = OVER_THE_RUNNER
	add_child_autofree(layer)
	_lobby = LOBBY_SCENE.instantiate() as Control
	layer.add_child(_lobby)


## The room screen, where a press is only written down.
func _open_quietly(seat: int) -> void:
	if seat == OUTSIDE:
		_open()
	else:
		_open_in_room(seat)
	await wait_process_frames(3)
	_pressed.clear()
	for node: Node in _lobby.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		for link: Dictionary in button.pressed.get_connections():
			button.pressed.disconnect(link["callable"] as Callable)
		button.pressed.connect(func() -> void: _pressed.append(String(button.name)))


## Puts the screen away, so that a test can open another.
func _close() -> void:
	_lobby.get_parent().free()
	after_each()


## The relay says that this machine is in a room now.
func _enter(how: String, seat: int) -> void:
	var players: Array[Dictionary] = [
		{"id": HOST, "name": "P1", "isHost": true}, {"id": GUEST, "name": "P2", "isHost": false}
	]
	var said: Dictionary = {"type": how, "code": "TEST01", "playerId": seat, "players": players}
	NetworkManager._handle_message(JSON.stringify(said))


## The screen is up, with the focus on this button. Pressing does nothing for as long as the
## second half of a double press can take, and works soon after that.
func _check_a_double_press(how: String, button: String) -> void:
	assert_eq(String(_focused().name), button, "that is where the focus is")
	await _hands.come_late(how)
	assert_eq(_pressed, [], "%s, too early for %s" % [how, button])
	assert_eq(String(_focused().name), button, "and the focus has stayed")
	await wait_seconds(0.2)
	_hands.press(how)
	assert_eq(_pressed, [button], "%s, a moment later" % how)


func _buttons_on_screen() -> Array[BaseButton]:
	var found: Array[BaseButton] = []
	for node: Node in _lobby.find_children("*", "BaseButton", true, false):
		var button: BaseButton = node as BaseButton
		if button.is_visible_in_tree() and not button.disabled:
			found.append(button)
	return found


## Everything a player could tell a button that waits by.
func _look_of(button: Button) -> Array:
	return [
		button.disabled,
		button.has_focus(),
		button.is_hovered(),
		button.modulate,
		button.mouse_filter,
		button.is_pressed(),
	]
