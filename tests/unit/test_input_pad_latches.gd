extends GutTest
## PadLatches: crouch toggles on a pad, a stick click starts a sprint, keys do neither.

var _pad: PadLatches


func before_each() -> void:
	InputMap.load_from_project_settings()
	_pad = PadLatches.new()


func _button(index: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = index
	event.pressed = pressed
	return event


func _key(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _tap(index: JoyButton) -> void:
	_pad.note_event(_button(index, true))
	_pad.note_event(_button(index, false))


func test_crouch_button_toggles_on_each_press() -> void:
	_pad.note_event(_button(JOY_BUTTON_B, true))
	assert_true(_pad.crouch, "down: crouched")
	assert_true(_pad.crouch_held)
	_pad.note_event(_button(JOY_BUTTON_B, false))
	assert_true(_pad.crouch, "let go: still crouched")
	assert_false(_pad.crouch_held)
	_tap(JOY_BUTTON_B)
	assert_false(_pad.crouch, "second press stands up")


func test_a_repeated_press_event_does_not_toggle_twice() -> void:
	_pad.note_event(_button(JOY_BUTTON_B, true))
	_pad.note_event(_button(JOY_BUTTON_B, true))
	assert_true(_pad.crouch)


func test_the_crouch_key_is_not_a_toggle() -> void:
	_pad.note_event(_key(KEY_C, true))
	_pad.note_event(_key(KEY_C, false))
	assert_false(_pad.crouch, "keys are hold-to-crouch, handled by the action itself")
	assert_false(_pad.crouch_held)


func test_stick_click_starts_a_sprint_that_outlasts_the_click() -> void:
	_tap(JOY_BUTTON_LEFT_STICK)
	assert_true(_pad.sprint)
	_pad.sprint = false
	_pad.note_event(_button(JOY_BUTTON_A, true))
	assert_false(_pad.sprint, "other buttons do not start one")


func test_sprint_click_stands_you_up() -> void:
	_tap(JOY_BUTTON_B)
	_tap(JOY_BUTTON_LEFT_STICK)
	assert_false(_pad.crouch)
	assert_true(_pad.sprint)


func test_follows_a_rebind() -> void:
	var y_button: InputEventJoypadButton = _button(JOY_BUTTON_Y, true)
	InputRemap.set_binding(&"crouch", true, InputRemap.normalised(y_button))
	_tap(JOY_BUTTON_B)
	assert_false(_pad.crouch, "B is no longer crouch")
	_tap(JOY_BUTTON_Y)
	assert_true(_pad.crouch, "Y is")
	InputRemap.reset_to_defaults()


func test_a_trigger_bound_to_crouch_toggles_once_per_pull() -> void:
	var pull := InputEventJoypadMotion.new()
	pull.axis = JOY_AXIS_TRIGGER_LEFT
	pull.axis_value = 1.0
	InputRemap.set_binding(&"crouch", true, InputRemap.normalised(pull))
	for value: float in [0.2, 0.6, 0.9, 1.0, 0.8]:
		var event := InputEventJoypadMotion.new()
		event.axis = JOY_AXIS_TRIGGER_LEFT
		event.axis_value = value
		_pad.note_event(event)
	assert_true(_pad.crouch, "one pull, many events, one toggle")
	InputRemap.reset_to_defaults()


func test_clear_stands_up_and_stops_sprinting() -> void:
	_tap(JOY_BUTTON_B)
	_pad.sprint = true
	_pad.clear()
	assert_false(_pad.crouch)
	assert_false(_pad.sprint)
