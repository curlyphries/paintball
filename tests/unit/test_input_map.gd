extends GutTest
## The Input Map in project.godot: every action has a key or mouse binding and a line on
## the Controls page, and a pad binding wherever the layout table below gives it one.

const PAD_BUTTONS: Dictionary[StringName, JoyButton] = {
	&"jump": JOY_BUTTON_A,
	&"crouch": JOY_BUTTON_B,
	&"reload": JOY_BUTTON_X,
	&"sprint": JOY_BUTTON_LEFT_STICK,
	&"toggle_camera": JOY_BUTTON_RIGHT_STICK,
	&"next_weapon": JOY_BUTTON_RIGHT_SHOULDER,
	&"prev_weapon": JOY_BUTTON_LEFT_SHOULDER,
	&"scoreboard": JOY_BUTTON_BACK,
	&"pause": JOY_BUTTON_START,
}
## Axis and the direction that presses the action.
const PAD_AXES: Dictionary[StringName, Vector2i] = {
	&"move_forward": Vector2i(JOY_AXIS_LEFT_Y, -1),
	&"move_back": Vector2i(JOY_AXIS_LEFT_Y, 1),
	&"move_left": Vector2i(JOY_AXIS_LEFT_X, -1),
	&"move_right": Vector2i(JOY_AXIS_LEFT_X, 1),
	&"shoot": Vector2i(JOY_AXIS_TRIGGER_RIGHT, 1),
	&"aim": Vector2i(JOY_AXIS_TRIGGER_LEFT, 1),
}
const KEYBOARD_ONLY: Array[StringName] = [
	&"weapon_1",
	&"weapon_2",
	&"weapon_3",
	&"weapon_4",
	&"crouch_alt",
]
## The keys players know. These must not move. Crouch was on C for a while, because Ctrl
## with W closes a browser tab. It is back on Ctrl, where hands expect it: the page asks
## before a tab closes and holds the browser's shortcuts in fullscreen
## (tools/web_shell.html), and C stays as a second key.
const ORIGINAL_KEYS: Dictionary[StringName, Key] = {
	&"move_forward": KEY_W,
	&"move_back": KEY_S,
	&"move_left": KEY_A,
	&"move_right": KEY_D,
	&"jump": KEY_SPACE,
	&"sprint": KEY_SHIFT,
	&"crouch": KEY_CTRL,
	&"crouch_alt": KEY_C,
	&"reload": KEY_R,
	&"weapon_1": KEY_1,
	&"weapon_2": KEY_2,
	&"weapon_3": KEY_3,
	&"weapon_4": KEY_4,
	&"toggle_camera": KEY_V,
	&"scoreboard": KEY_TAB,
	&"pause": KEY_ESCAPE,
}
const ORIGINAL_MOUSE: Dictionary[StringName, MouseButton] = {
	&"shoot": MOUSE_BUTTON_LEFT,
	&"aim": MOUSE_BUTTON_RIGHT,
	&"next_weapon": MOUSE_BUTTON_WHEEL_UP,
	&"prev_weapon": MOUSE_BUTTON_WHEEL_DOWN,
}


func before_all() -> void:
	InputMap.load_from_project_settings()


func _game_actions() -> Array[StringName]:
	var result: Array[StringName] = []
	for action: StringName in InputMap.get_actions():
		if not str(action).begins_with("ui_"):
			result.append(action)
	return result


func _pad_events(action: StringName) -> Array[InputEvent]:
	var result: Array[InputEvent] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if InputNames.is_pad_event(event):
			result.append(event)
	return result


func _key_or_mouse_events(action: StringName) -> Array[InputEvent]:
	var result: Array[InputEvent] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if InputNames.is_key_or_mouse_event(event):
			result.append(event)
	return result


func test_every_expected_action_exists() -> void:
	for action: StringName in ORIGINAL_KEYS.keys() + ORIGINAL_MOUSE.keys():
		assert_true(InputMap.has_action(action), "action %s is missing" % action)


func test_every_game_action_has_exactly_one_key_or_mouse_binding() -> void:
	assert_gt(_game_actions().size(), 15, "the game actions loaded")
	for action: StringName in _game_actions():
		assert_eq(_key_or_mouse_events(action).size(), 1, "%s key/mouse bindings" % action)


func test_original_keys_are_unchanged() -> void:
	for action: StringName in ORIGINAL_KEYS:
		var event: InputEventKey = _key_or_mouse_events(action)[0] as InputEventKey
		assert_not_null(event, "%s should be on a key" % action)
		if event != null:
			assert_eq(event.physical_keycode, ORIGINAL_KEYS[action], "%s key" % action)


func test_crouch_is_on_either_ctrl_key_with_c_as_its_second_key() -> void:
	var ctrl: InputEventKey = _key_or_mouse_events(&"crouch")[0] as InputEventKey
	assert_eq(ctrl.physical_keycode, KEY_CTRL)
	# The right-hand Ctrl crouches too: a key picked on the Controls page is known by its
	# name alone, so a shipped key that told left from right would behave differently
	# from the same key picked by hand. Left-handed players get it for free.
	assert_eq(ctrl.location, KEY_LOCATION_UNSPECIFIED, "left and right Ctrl both crouch")
	assert_false(ctrl.shift_pressed or ctrl.ctrl_pressed, "the bare key, so Shift can be down too")
	assert_eq(_pad_events(&"crouch_alt").size(), 0, "the second key is a keyboard key")
	for action: StringName in CrouchKeys.ACTIONS:
		assert_true(InputRemap.actions().has(action), "%s is on the Controls page" % action)
	assert_eq(InputRemap.SPARE_OF[&"crouch_alt"], &"crouch")


func test_sprint_is_shift_and_matches_with_ctrl_held_too() -> void:
	var shift: InputEventKey = _key_or_mouse_events(&"sprint")[0] as InputEventKey
	assert_eq(shift.physical_keycode, KEY_SHIFT)
	# What a keyboard sends for the second key of Shift + Ctrl, in both orders: the key
	# itself, flagged with the one already down. Both still have to count as their action.
	var ctrl_after_shift := InputEventKey.new()
	ctrl_after_shift.physical_keycode = KEY_CTRL
	ctrl_after_shift.keycode = KEY_CTRL
	ctrl_after_shift.shift_pressed = true
	ctrl_after_shift.ctrl_pressed = true
	ctrl_after_shift.pressed = true
	assert_true(ctrl_after_shift.is_action_pressed(&"crouch"), "Ctrl pressed with Shift down")
	var shift_after_ctrl := InputEventKey.new()
	shift_after_ctrl.physical_keycode = KEY_SHIFT
	shift_after_ctrl.keycode = KEY_SHIFT
	shift_after_ctrl.shift_pressed = true
	shift_after_ctrl.ctrl_pressed = true
	shift_after_ctrl.pressed = true
	assert_true(shift_after_ctrl.is_action_pressed(&"sprint"), "Shift pressed with Ctrl down")
	var forward := InputEventKey.new()
	forward.physical_keycode = KEY_W
	forward.keycode = KEY_W
	forward.shift_pressed = true
	forward.ctrl_pressed = true
	forward.pressed = true
	assert_true(forward.is_action_pressed(&"move_forward"), "W with both down still walks")


func test_no_two_game_actions_share_a_key_or_a_button() -> void:
	var actions: Array[StringName] = _game_actions()
	for first: int in actions.size():
		for second: int in range(first + 1, actions.size()):
			for mine: InputEvent in InputMap.action_get_events(actions[first]):
				for theirs: InputEvent in InputMap.action_get_events(actions[second]):
					assert_false(
						InputRemap.same_input(mine, theirs),
						"%s and %s share %s" % [actions[first], actions[second], mine.as_text()]
					)


func test_original_mouse_buttons_are_unchanged() -> void:
	for action: StringName in ORIGINAL_MOUSE:
		var event: InputEventMouseButton = _key_or_mouse_events(action)[0] as InputEventMouseButton
		assert_not_null(event, "%s should be on a mouse button" % action)
		if event != null:
			assert_eq(event.button_index, ORIGINAL_MOUSE[action], "%s mouse button" % action)


func test_pad_buttons_match_the_layout_table() -> void:
	for action: StringName in PAD_BUTTONS:
		var events: Array[InputEvent] = _pad_events(action)
		assert_eq(events.size(), 1, "%s pad bindings" % action)
		var button: InputEventJoypadButton = (
			null if events.is_empty() else events[0] as InputEventJoypadButton
		)
		assert_not_null(button, "%s should be on a pad button" % action)
		if button != null:
			assert_eq(button.button_index, PAD_BUTTONS[action], "%s pad button" % action)


func test_pad_sticks_and_triggers_match_the_layout_table() -> void:
	for action: StringName in PAD_AXES:
		var events: Array[InputEvent] = _pad_events(action)
		assert_eq(events.size(), 1, "%s pad bindings" % action)
		var motion: InputEventJoypadMotion = (
			null if events.is_empty() else events[0] as InputEventJoypadMotion
		)
		assert_not_null(motion, "%s should be on a pad axis" % action)
		if motion != null:
			assert_eq(int(motion.axis), PAD_AXES[action].x, "%s axis" % action)
			assert_eq(int(signf(motion.axis_value)), PAD_AXES[action].y, "%s direction" % action)


func test_keyboard_only_actions_have_no_pad_binding() -> void:
	for action: StringName in KEYBOARD_ONLY:
		assert_eq(_pad_events(action).size(), 0, "%s stays keyboard only" % action)


func test_every_binding_listens_to_all_devices() -> void:
	for action: StringName in _game_actions():
		for event: InputEvent in InputMap.action_get_events(action):
			assert_eq(event.device, -1, "%s: %s" % [action, event.as_text()])


func test_stick_and_trigger_dead_zones_are_small_enough_to_feel() -> void:
	for action: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right"]:
		assert_almost_eq(InputMap.action_get_deadzone(action), 0.2, 0.001, "%s dead zone" % action)
	for action: StringName in [&"shoot", &"aim"]:
		assert_almost_eq(InputMap.action_get_deadzone(action), 0.3, 0.001, "%s dead zone" % action)


func test_look_is_not_an_action() -> void:
	for action: StringName in _game_actions():
		for event: InputEvent in _pad_events(action):
			var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
			if motion != null:
				assert_false(
					motion.axis == JOY_AXIS_RIGHT_X or motion.axis == JOY_AXIS_RIGHT_Y,
					"%s must not be bound to the right stick: look reads it raw" % action
				)


func test_the_controls_page_lists_every_game_action_and_nothing_else() -> void:
	for action: StringName in InputRemap.actions():
		assert_true(InputMap.has_action(action), "InputRemap lists %s" % action)
	for action: StringName in _game_actions():
		assert_true(InputRemap.actions().has(action), "%s is on the Controls page" % action)
