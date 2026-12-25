extends GutTest
## InputGlyphs: which device counts as "in use" and what each action is called on it.

var _glyphs: InputGlyphs


func before_each() -> void:
	InputMap.load_from_project_settings()
	# Every new helper starts from the device the last screen saw. Tests start from the keyboard.
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1
	_glyphs = InputGlyphs.new()
	add_child_autofree(_glyphs)
	watch_signals(_glyphs)


func _key(code: Key, pressed: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _pad_button(index: JoyButton, pressed: bool = true, device: int = 0) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = index
	event.pressed = pressed
	return event


func _pad_axis(axis: JoyAxis, value: float, device: int = 0) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	return event


func _mouse_motion(pixels: float) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(pixels, 0.0)
	return event


func test_starts_on_keyboard_and_mouse() -> void:
	assert_eq(_glyphs.kind, InputGlyphs.Device.KEYBOARD_MOUSE)
	assert_false(_glyphs.is_gamepad())


func test_pad_button_switches_to_gamepad_and_says_so_once() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	_glyphs.note_event(_pad_button(JOY_BUTTON_B))
	assert_true(_glyphs.is_gamepad())
	assert_signal_emit_count(_glyphs, "device_changed", 1)
	assert_signal_emitted_with_parameters(_glyphs, "device_changed", [InputGlyphs.Device.GAMEPAD])


func test_stick_drift_does_not_switch() -> void:
	_glyphs.note_event(_pad_axis(JOY_AXIS_LEFT_X, 0.2))
	_glyphs.note_event(_pad_axis(JOY_AXIS_RIGHT_Y, -0.49))
	assert_false(_glyphs.is_gamepad(), "under the threshold is drift")
	assert_signal_not_emitted(_glyphs, "device_changed")


func test_firm_stick_push_or_trigger_pull_switches() -> void:
	_glyphs.note_event(_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8))
	assert_true(_glyphs.is_gamepad())


func test_pad_button_release_does_not_switch() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A, false))
	assert_false(_glyphs.is_gamepad())


func test_key_press_switches_back_mid_match() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	_glyphs.note_event(_key(KEY_W))
	assert_false(_glyphs.is_gamepad())
	assert_signal_emit_count(_glyphs, "device_changed", 2)
	_glyphs.note_event(_pad_axis(JOY_AXIS_LEFT_Y, -1.0))
	assert_true(_glyphs.is_gamepad(), "and back to the pad again")


func test_small_mouse_nudge_does_not_switch_but_a_real_move_does() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	_glyphs.note_event(_mouse_motion(3.0))
	assert_true(_glyphs.is_gamepad(), "a bumped desk is not a hand on the mouse")
	_glyphs.note_event(_mouse_motion(6.0))
	_glyphs.note_event(_mouse_motion(6.0))
	assert_false(_glyphs.is_gamepad(), "15 px of travel is")


func test_remembers_which_pad_was_touched_last() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A, true, 2))
	assert_eq(_glyphs.pad_device, 2)
	_glyphs.note_event(_pad_axis(JOY_AXIS_LEFT_X, 0.1, 5))
	assert_eq(_glyphs.pad_device, 2, "drift on another pad does not steal it")


func test_forgetting_the_last_pad_falls_back_to_keyboard() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A, true, 3))
	_glyphs.forget_pad(3)
	assert_eq(_glyphs.pad_device, -1)
	assert_false(_glyphs.is_gamepad())


func test_text_follows_the_device() -> void:
	assert_eq(_glyphs.text_for(&"reload"), "R")
	assert_eq(_glyphs.text_for(&"shoot"), "Left click")
	assert_eq(_glyphs.text_for(&"jump"), "Space")
	assert_eq(_glyphs.text_for(&"pause"), "Esc")
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	assert_eq(_glyphs.text_for(&"reload"), "X")
	assert_eq(_glyphs.text_for(&"shoot"), "RT")
	assert_eq(_glyphs.text_for(&"aim"), "LT")
	assert_eq(_glyphs.text_for(&"jump"), "A")
	assert_eq(_glyphs.text_for(&"crouch"), "B")
	assert_eq(_glyphs.text_for(&"next_weapon"), "RB")
	assert_eq(_glyphs.text_for(&"scoreboard"), "Back")
	assert_eq(_glyphs.text_for(&"pause"), "Start")


func test_move_and_look_have_names_too() -> void:
	assert_eq(_glyphs.text_for(&"move"), "W A S D")
	assert_eq(_glyphs.text_for(&"look"), "Mouse")
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	assert_eq(_glyphs.text_for(&"move"), "Left stick")
	assert_eq(_glyphs.text_for(&"move_forward"), "Left stick")
	assert_eq(_glyphs.text_for(&"look"), "Right stick")


func test_action_with_no_pad_binding_shows_a_dash_on_pad() -> void:
	_glyphs.note_event(_pad_button(JOY_BUTTON_A))
	assert_eq(_glyphs.text_for(&"weapon_3"), InputNames.NONE)
	assert_eq(_glyphs.text_for(&"no_such_action"), InputNames.NONE)
	assert_eq(_glyphs.text_for_device(&"weapon_3", InputGlyphs.Device.KEYBOARD_MOUSE), "3")


func test_text_follows_a_rebind() -> void:
	InputRemap.rebind(&"reload", _key(KEY_F))
	assert_eq(_glyphs.text_for(&"reload"), "F")
	InputRemap.reset_to_defaults()
	assert_eq(_glyphs.text_for(&"reload"), "R")


func test_pad_names_follow_the_pad_style() -> void:
	var square: InputEvent = _pad_button(JOY_BUTTON_X)
	assert_eq(InputNames.event_text(square, InputNames.PadStyle.XBOX), "X")
	assert_eq(InputNames.event_text(square, InputNames.PadStyle.PLAYSTATION), "Square")
	assert_eq(InputNames.event_text(square, InputNames.PadStyle.NINTENDO), "Y")
	var trigger: InputEvent = _pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	assert_eq(InputNames.event_text(trigger, InputNames.PadStyle.PLAYSTATION), "R2")
	assert_eq(
		InputNames.style_for_name("Sony DualSense Wireless Controller"),
		InputNames.PadStyle.PLAYSTATION
	)
	assert_eq(
		InputNames.style_for_name("Nintendo Switch Pro Controller"), InputNames.PadStyle.NINTENDO
	)
	assert_eq(InputNames.style_for_name("Xbox Wireless Controller"), InputNames.PadStyle.XBOX)
	assert_eq(InputNames.style_for_name("Generic USB Gamepad"), InputNames.PadStyle.XBOX)


func test_a_new_helper_starts_from_the_device_the_last_screen_saw() -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	_glyphs.note_event(pad)
	var next_screen := InputGlyphs.new()
	add_child_autofree(next_screen)
	assert_true(next_screen.is_gamepad(), "the next screen still shows controller prompts")
