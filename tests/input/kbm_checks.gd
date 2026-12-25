extends "res://tests/input/pad_checks.gd"
## The keyboard and mouse half of the input drive test. Keys go in as real InputEventKey
## events. Mouse events are real on a display. Headless cannot capture the mouse, so there
## the travel goes straight to LookInput and the buttons are pressed as actions.

const MOUSE_RATE := 0.002


func _keyboard_moves() -> void:
	key(KEY_A, true)
	var went: Vector2 = await travel(-right(), 25)
	key(KEY_A, false)
	check("keys: A strafes left", moved(went), travel_text(went))
	await frames(20)
	key(KEY_SPACE, true)
	await frames(4)
	check(
		"keys: Space jumps",
		body.velocity.y > 1.0 or not body.is_on_floor(),
		"vy %.2f" % body.velocity.y
	)
	key(KEY_SPACE, false)
	await frames(60)
	for crouch_key: Key in [KEY_CTRL, KEY_C]:
		var cap: String = InputNames.key_text(_held_key(crouch_key, false, false))
		_send(crouch_key, true, false, crouch_key == KEY_CTRL)
		await frames(10)
		check("keys: %s crouches while held" % cap, body.mover.is_crouching)
		check("keys: %s alone at a standstill is not a slide" % cap, not body.mover.is_sliding)
		_send(crouch_key, false, false, false)
		await frames(10)
		check(
			"keys: letting go of %s stands up (hold, not toggle)" % cap, not body.mover.is_crouching
		)


## A key event as a real keyboard sends it: flagged with the Shift and Ctrl that are down.
func _held_key(code: Key, shift: bool, ctrl: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.shift_pressed = shift
	event.ctrl_pressed = ctrl
	return event


func _send(code: Key, pressed: bool, shift: bool, ctrl: bool) -> void:
	var event: InputEventKey = _held_key(code, shift, ctrl)
	event.pressed = pressed
	Input.parse_input_event(event)


func _keyboard_sprints_and_toggles_view() -> void:
	key(KEY_S, true)
	await frames(5)
	key(KEY_SHIFT, true)
	await frames(20)
	check("keys: Shift does not sprint backwards", not body.mover.is_sprinting)
	key(KEY_S, false)
	key(KEY_W, true)
	await frames(25)
	check(
		"keys: Shift with W sprints",
		body.mover.is_sprinting and flat_speed() > HALF_WAY_TO_A_SPRINT,
		"speed %.2f" % flat_speed()
	)
	key(KEY_SHIFT, false)
	await frames(20)
	check(
		"keys: letting go of Shift walks again",
		not body.mover.is_sprinting and flat_speed() < HALF_WAY_TO_A_SPRINT,
		"speed %.2f" % flat_speed()
	)
	key(KEY_W, false)
	await frames(20)
	await key_tap(KEY_V)
	check("keys: V goes to third person", not brain.is_first_person() and body.model.visible)
	await key_tap(KEY_V)
	check(
		"keys: V again goes back to first person",
		brain.is_first_person() and not body.model.visible
	)


func _keyboard_picks_markers() -> void:
	var weapons: Array[WeaponDef] = kit
	var all_right: bool = true
	for slot: int in range(weapons.size() - 1, -1, -1):
		await key_tap(NUMBER_KEYS[slot])
		if body.weapon_mount.current != weapons[slot]:
			all_right = false
			check(
				"keys: %d picks %s" % [slot + 1, weapons[slot].key],
				false,
				"holding %s" % body.weapon_mount.current.key
			)
	check("keys: 1 to 4 pick the markers in catalog order", all_right)
	mouse_button(MOUSE_BUTTON_WHEEL_UP, true)
	mouse_button(MOUSE_BUTTON_WHEEL_UP, false)
	await frames(3)
	check(
		"mouse: wheel up picks the next marker",
		body.weapon_mount.current == weapons[1],
		"holding %s" % body.weapon_mount.current.key
	)
	mouse_button(MOUSE_BUTTON_WHEEL_DOWN, true)
	mouse_button(MOUSE_BUTTON_WHEEL_DOWN, false)
	await frames(3)
	check(
		"mouse: wheel down picks the previous marker",
		body.weapon_mount.current == weapons[0],
		"holding %s" % body.weapon_mount.current.key
	)


## Moves the mouse by real events on a display, or hands the travel to the look code headless.
func _move_mouse(relative: Vector2) -> void:
	if has_display:
		mouse_move(relative)
	else:
		brain.look.add_mouse_motion(relative)


func _mouse_looks() -> void:
	if not has_display:
		note("headless cannot capture the mouse: mouse travel is handed to LookInput directly")
	var yaw: float = body.rotation.y
	var pitch: float = body.head.rotation.x
	_move_mouse(Vector2(100.0, -50.0))
	await frames(3)
	var turned: float = angle_difference(yaw, body.rotation.y)
	var tipped: float = body.head.rotation.x - pitch
	check(
		"mouse: moving right turns right",
		absf(turned + 100.0 * MOUSE_RATE) < 0.005,
		"turned %.4f" % turned
	)
	check(
		"mouse: moving up looks up",
		absf(tipped - 50.0 * MOUSE_RATE) < 0.005,
		"pitched %.4f" % tipped
	)
	_move_mouse(Vector2(0.0, 50.0))
	await frames(3)
	if has_display:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		yaw = body.rotation.y
		mouse_move(Vector2(200.0, 0.0))
		await frames(3)
		check("mouse: a free pointer does not turn you", is_equal_approx(body.rotation.y, yaw))
		shots = 0
		mouse_button(MOUSE_BUTTON_LEFT, true)
		await frames(10)
		check(
			"mouse: a click captures the pointer again",
			Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		)
		check("mouse: that click does not fire", shots == 0, "%d shots" % shots)
		mouse_button(MOUSE_BUTTON_LEFT, false)
		await frames(3)


func _mouse_fires() -> void:
	if not has_display:
		note("headless: shoot and aim are pressed as actions, not as mouse button events")
	PadRumble.stop(PAD)
	shots = 0
	_press_mouse_action(MOUSE_BUTTON_LEFT, &"shoot", true)
	await frames(40)
	_press_mouse_action(MOUSE_BUTTON_LEFT, &"shoot", false)
	await frames(3)
	check("mouse: left click fires", shots >= 2, "%d shots" % shots)
	check(
		"mouse: no buzz is asked for when the pad is not in hand",
		Input.get_joy_vibration_strength(PAD) == Vector2.ZERO
	)
	await key_tap(KEY_R)
	check("keys: R starts a reload", body.weapon_mount.is_reloading())


func _mouse_zooms() -> void:
	var sniper: WeaponDef = ctx.catalog.weapon(&"sniper")
	await key_tap(NUMBER_KEYS[kit.find(sniper)])
	_press_mouse_action(MOUSE_BUTTON_RIGHT, &"aim", true)
	await frames(45)
	check(
		"mouse: right click zooms the sniper",
		absf(brain.camera.fov() - sniper.zoom_fov) < 2.0,
		"fov %.1f" % brain.camera.fov()
	)
	var yaw: float = body.rotation.y
	_move_mouse(Vector2(100.0, 0.0))
	await frames(3)
	var turned: float = angle_difference(yaw, body.rotation.y)
	var expected: float = -100.0 * MOUSE_RATE * brain.camera.fov() / PlayerCamera.BASE_FOV
	check(
		"mouse: turning is finer while zoomed",
		absf(turned - expected) < 0.004,
		"turned %.4f, expected about %.4f" % [turned, expected]
	)
	await key_tap(KEY_V)
	await frames(40)
	check(
		"zoom is first person only",
		absf(brain.camera.fov() - PlayerCamera.BASE_FOV) < 2.0,
		"fov %.1f in third person" % brain.camera.fov()
	)
	await key_tap(KEY_V)
	_press_mouse_action(MOUSE_BUTTON_RIGHT, &"aim", false)
	await key_tap(KEY_1)
	await frames(40)


func _press_mouse_action(button: MouseButton, action: StringName, pressed: bool) -> void:
	if has_display:
		mouse_button(button, pressed)
	elif pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
