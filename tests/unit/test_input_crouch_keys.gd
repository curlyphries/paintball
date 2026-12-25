extends GutTest
## Crouch's two keys (Ctrl, with C as the second one): what a fresh game ships and what the
## Controls page saves.

var _path: String = ""
var _pad := PadLatches.new()


func before_each() -> void:
	InputMap.load_from_project_settings()
	_path = "user://test_crouch_%d_%d.cfg" % [Time.get_ticks_usec(), randi() % 100000]
	_pad = PadLatches.new()


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	for action: StringName in CrouchKeys.ACTIONS:
		Input.action_release(action)
	InputMap.load_from_project_settings()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


## The key an action is on, or KEY_NONE if it has none.
func _key_of(action: StringName) -> Key:
	var event: InputEventKey = InputRemap.binding(action, false) as InputEventKey
	return event.physical_keycode if event != null else KEY_NONE


func test_a_fresh_game_crouches_on_ctrl_and_on_c() -> void:
	assert_eq(_key_of(&"crouch"), KEY_CTRL)
	assert_eq(_key_of(&"crouch_alt"), KEY_C)
	assert_eq(InputRemap.ACTIONS[&"crouch"], "Crouch")
	assert_eq(InputRemap.ACTIONS[&"crouch_alt"], "Crouch (second key)")
	var names: Array[StringName] = InputRemap.actions()
	assert_eq(names.find(&"crouch_alt"), names.find(&"crouch") + 1, "one line under the other")


func test_either_key_holds_the_crouch() -> void:
	assert_false(CrouchKeys.held())
	for action: StringName in CrouchKeys.ACTIONS:
		Input.action_press(action)
		assert_true(CrouchKeys.held(), "%s down" % action)
		Input.action_release(action)
		assert_false(CrouchKeys.held(), "%s up" % action)
	var ctrl: InputEventKey = _key(KEY_CTRL)
	var c_key: InputEventKey = _key(KEY_C)
	assert_true(CrouchKeys.is_press(ctrl) and CrouchKeys.is_event(ctrl))
	assert_true(CrouchKeys.is_press(c_key) and CrouchKeys.is_event(c_key))
	assert_false(CrouchKeys.is_event(_key(KEY_X)))


func test_a_save_is_read_as_it_was_written() -> void:
	assert_eq(InputRemap.try_rebind(&"crouch", _key(KEY_X)), InputRemap.Refusal.NONE)
	InputPrefs.save(_path)
	InputRemap.reset_to_defaults()
	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"crouch"), KEY_X)
	assert_eq(_key_of(&"crouch_alt"), KEY_C, "they left the second key alone, so it is still C")


func test_the_second_key_can_be_changed_or_given_away_like_any_other() -> void:
	assert_eq(InputRemap.try_rebind(&"crouch_alt", _key(KEY_X)), InputRemap.Refusal.NONE)
	assert_eq(_key_of(&"crouch_alt"), KEY_X)
	assert_eq(_key_of(&"crouch"), KEY_CTRL)
	# Taking C for something else swaps, as it does everywhere on the Controls page.
	assert_eq(InputRemap.try_rebind(&"reload", _key(KEY_X)), InputRemap.Refusal.NONE)
	assert_eq(_key_of(&"reload"), KEY_X)
	assert_eq(_key_of(&"crouch_alt"), KEY_R)
	InputPrefs.save(_path)
	InputRemap.reset_to_defaults()
	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"reload"), KEY_X)
	assert_eq(_key_of(&"crouch_alt"), KEY_R)
	assert_eq(_key_of(&"crouch"), KEY_CTRL)


func test_swapping_the_two_crouch_keys_round_survives_a_save() -> void:
	assert_eq(InputRemap.try_rebind(&"crouch", _key(KEY_C)), InputRemap.Refusal.NONE)
	assert_eq(_key_of(&"crouch"), KEY_C)
	assert_eq(_key_of(&"crouch_alt"), KEY_CTRL)
	InputPrefs.save(_path)
	InputRemap.reset_to_defaults()
	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"crouch"), KEY_C)
	assert_eq(_key_of(&"crouch_alt"), KEY_CTRL)


func test_reset_brings_both_keys_back() -> void:
	InputRemap.set_binding(&"crouch_alt", false, null)
	InputRemap.rebind(&"crouch", _key(KEY_X))
	InputPrefs.reset_to_defaults(_path)
	assert_eq(_key_of(&"crouch"), KEY_CTRL)
	assert_eq(_key_of(&"crouch_alt"), KEY_C)
	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"crouch"), KEY_CTRL)
	assert_eq(_key_of(&"crouch_alt"), KEY_C)


func test_neither_crouch_key_is_a_toggle() -> void:
	for code: Key in [KEY_CTRL, KEY_C]:
		var down: InputEventKey = _key(code)
		var up: InputEventKey = _key(code)
		up.pressed = false
		_pad.note_event(down)
		_pad.note_event(up)
		assert_false(_pad.crouch, "keys are hold-to-crouch")
		assert_false(_pad.crouch_held)


func test_a_controller_button_put_on_the_second_key_toggles_like_the_first() -> void:
	var y_button := InputEventJoypadButton.new()
	y_button.device = 0
	y_button.button_index = JOY_BUTTON_PADDLE1
	y_button.pressed = true
	InputRemap.set_binding(&"crouch_alt", true, InputRemap.normalised(y_button))
	_pad.note_event(y_button)
	assert_true(_pad.crouch, "one press crouches")
	var up: InputEventJoypadButton = y_button.duplicate() as InputEventJoypadButton
	up.pressed = false
	_pad.note_event(up)
	assert_true(_pad.crouch, "and letting go stays down")


func _glyphs_on_keys() -> InputGlyphs:
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1
	return add_child_autofree(InputGlyphs.new()) as InputGlyphs


func test_hints_name_both_keys_and_follow_a_change() -> void:
	var glyphs: InputGlyphs = _glyphs_on_keys()
	assert_eq(glyphs.text_for(&"crouch"), "Ctrl")
	assert_eq(glyphs.text_with_spare(&"crouch"), "Ctrl or C")
	assert_eq(glyphs.text_with_spare(&"crouch", " / "), "Ctrl / C")
	assert_eq(glyphs.text_with_spare(&"sprint"), "Shift", "an action with one key reads as before")
	assert_eq(glyphs.text_with_spare(&"move"), glyphs.text_for(&"move"))
	InputRemap.set_binding(&"crouch_alt", false, null)
	assert_eq(glyphs.text_with_spare(&"crouch"), "Ctrl", "the second key was taken away")
	InputRemap.reset_to_defaults()
	InputRemap.set_binding(&"crouch", false, null)
	assert_eq(glyphs.text_with_spare(&"crouch"), "C", "only the second key is left")
	InputRemap.reset_to_defaults()
	var touch := InputEventJoypadButton.new()
	touch.button_index = JOY_BUTTON_A
	touch.pressed = true
	glyphs.note_event(touch)
	assert_eq(glyphs.text_with_spare(&"crouch"), "B", "a controller has the one button")
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	GameSettings.last_pad_device = -1


## What the pause menu's card says for an action, read off its key caps: "Ctrl / C".
func _card_lines(per_row: int) -> Dictionary[String, String]:
	_glyphs_on_keys()
	var list := HudControlsList.new()
	add_child_autofree(list)
	list.setup(per_row)
	var lines: Dictionary[String, String] = {}
	var texts: PackedStringArray = []
	for label: Node in list.find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	for index: int in range(0, texts.size() - 1, 2):
		lines[texts[index + 1]] = texts[index]
	return lines


func test_the_pause_card_shows_both_crouch_keys_and_the_slide() -> void:
	var tall: Dictionary[String, String] = _card_lines(1)
	assert_eq(tall.get("Crouch", ""), "Ctrl / C")
	assert_eq(tall.get("Slide (running)", ""), "Shift + Ctrl")
	assert_eq(tall.get("Sprint", ""), "Shift")
	var wide: Dictionary[String, String] = _card_lines(3)
	assert_eq(
		wide.get("Crouch / slide", ""), "Ctrl / C", "the strip at the countdown has no spare line"
	)
	assert_eq(wide.size(), 9, "and stays three rows of three")
