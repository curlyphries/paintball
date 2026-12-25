extends GutTest
## InputRemap and InputPrefs: changing a binding, and getting it back after a save and a load.

var _path: String = ""
var _look: LookSettings


func before_each() -> void:
	InputMap.load_from_project_settings()
	_path = "user://test_input_%d_%d.cfg" % [Time.get_ticks_usec(), randi() % 100000]
	# Holding the shared settings keeps the same object alive for the whole test.
	_look = InputPrefs.look_settings(_path)


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	var fresh := LookSettings.new()
	for field: StringName in InputPrefs.LOOK_FIELDS:
		_look.set(field, fresh.get(field))
	InputMap.load_from_project_settings()


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


func _pad_button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = index
	event.pressed = true
	return event


func _pad_axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	event.axis_value = value
	return event


func _key_of(action: StringName) -> Key:
	return (InputRemap.binding(action, false) as InputEventKey).physical_keycode


func _button_of(action: StringName) -> JoyButton:
	return (InputRemap.binding(action, true) as InputEventJoypadButton).button_index


func _text_of(action: StringName, pad: bool) -> String:
	return InputNames.event_text(InputRemap.binding(action, pad))


func test_each_action_has_a_name_and_a_key_and_pad_slot_to_show() -> void:
	assert_eq(InputRemap.actions().size(), InputRemap.ACTIONS.size())
	assert_eq(InputRemap.ACTIONS[&"reload"], "Reload")
	assert_eq(_text_of(&"reload", false), "R")
	assert_eq(_text_of(&"reload", true), "X")
	assert_eq(_text_of(&"shoot", false), "Left click")
	assert_eq(_text_of(&"shoot", true), "RT")
	assert_eq(_text_of(&"weapon_2", true), InputNames.NONE, "marker keys ship with no pad button")


func test_rebinding_a_key_leaves_the_pad_button_alone() -> void:
	assert_true(InputRemap.rebind(&"reload", _key(KEY_F)))
	assert_eq(_key_of(&"reload"), KEY_F)
	assert_eq(_button_of(&"reload"), JOY_BUTTON_X)
	assert_eq(InputMap.action_get_events(&"reload").size(), 2, "still one key and one pad button")


func test_rebinding_a_pad_button_leaves_the_key_alone() -> void:
	assert_true(InputRemap.rebind(&"reload", _pad_button(JOY_BUTTON_DPAD_UP)))
	assert_eq(_button_of(&"reload"), JOY_BUTTON_DPAD_UP)
	assert_eq(_key_of(&"reload"), KEY_R)


func test_a_rebound_event_matches_every_device() -> void:
	InputRemap.rebind(&"reload", _pad_button(JOY_BUTTON_DPAD_UP))
	assert_eq(InputRemap.binding(&"reload", true).device, -1)
	InputRemap.rebind(&"reload", _key(KEY_F))
	assert_eq(InputRemap.binding(&"reload", false).device, -1)


func test_taking_a_key_another_action_uses_swaps_the_two() -> void:
	InputRemap.rebind(&"reload", _key(KEY_SPACE))
	assert_eq(_key_of(&"reload"), KEY_SPACE)
	assert_eq(_key_of(&"jump"), KEY_R, "jump takes reload's old key, so nothing is bound twice")


func test_taking_a_pad_button_swaps_too() -> void:
	InputRemap.rebind(&"jump", _pad_button(JOY_BUTTON_B))
	assert_eq(_button_of(&"jump"), JOY_BUTTON_B)
	assert_eq(_button_of(&"crouch"), JOY_BUTTON_A)


func test_a_trigger_or_stick_can_be_bound_and_keeps_its_direction() -> void:
	assert_true(InputRemap.rebind(&"jump", _pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.8)))
	var motion: InputEventJoypadMotion = InputRemap.binding(&"jump", true) as InputEventJoypadMotion
	assert_eq(motion.axis, JOY_AXIS_TRIGGER_LEFT)
	assert_eq(motion.axis_value, 1.0)
	assert_true(InputRemap.binding(&"aim", true) is InputEventJoypadButton, "aim took jump's old A")


func test_a_mouse_button_goes_in_the_key_slot() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_MIDDLE
	click.pressed = true
	assert_true(InputRemap.rebind(&"reload", click))
	assert_true(InputRemap.binding(&"reload", false) is InputEventMouseButton)
	assert_eq(_button_of(&"reload"), JOY_BUTTON_X)


func test_things_that_cannot_be_bound_are_refused() -> void:
	assert_false(InputRemap.rebind(&"reload", InputEventMouseMotion.new()))
	assert_false(InputRemap.rebind(&"reload", _pad_axis(JOY_AXIS_LEFT_X, 0.0)))
	assert_false(InputRemap.rebind(&"ui_accept", _key(KEY_F)), "menu actions are not rebindable")
	assert_false(InputRemap.rebind(&"no_such_action", _key(KEY_F)))
	assert_eq(_key_of(&"reload"), KEY_R, "a refused rebind changes nothing")
	assert_false(InputRemap.can_bind(InputEventMouseMotion.new()))
	assert_false(InputRemap.can_bind(_pad_axis(JOY_AXIS_LEFT_X, 0.2)), "a stick barely off centre")
	assert_true(InputRemap.can_bind(_pad_axis(JOY_AXIS_LEFT_X, -0.9)))
	assert_true(InputRemap.can_bind(_key(KEY_F)))


func test_both_halves_of_a_swap_survive_a_save_and_a_load() -> void:
	InputRemap.rebind(&"next_weapon", _pad_button(JOY_BUTTON_X))
	InputPrefs.save(_path)
	InputRemap.reset_to_defaults()
	assert_eq(_button_of(&"reload"), JOY_BUTTON_X)
	InputPrefs.load_and_apply(_path)
	assert_eq(_button_of(&"next_weapon"), JOY_BUTTON_X)
	assert_eq(_button_of(&"reload"), JOY_BUTTON_RIGHT_SHOULDER)


## A save can be older than a default: here X was free when the player put Jump on it, and
## the save says nothing about Reload, which ships on X now.
func test_an_old_save_that_clashes_with_a_newer_default_is_settled_on_load() -> void:
	var file := ConfigFile.new()
	file.set_value(InputPrefs.PAD_SECTION, "jump", {"type": "button", "button": JOY_BUTTON_X})
	file.save(_path)
	InputPrefs.load_and_apply(_path)
	assert_eq(_button_of(&"jump"), JOY_BUTTON_X, "the player's choice is kept")
	assert_eq(_button_of(&"reload"), JOY_BUTTON_A, "reload takes Jump's old button")
	assert_eq(InputRemap.holders(_pad_button(JOY_BUTTON_X), &"jump"), [] as Array[StringName])


func test_reset_to_defaults_restores_everything() -> void:
	InputRemap.rebind(&"reload", _key(KEY_SPACE))
	InputRemap.rebind(&"jump", _pad_button(JOY_BUTTON_B))
	InputRemap.reset_to_defaults()
	assert_eq(_key_of(&"reload"), KEY_R)
	assert_eq(_key_of(&"jump"), KEY_SPACE)
	assert_eq(_button_of(&"jump"), JOY_BUTTON_A)
	assert_eq(_button_of(&"crouch"), JOY_BUTTON_B)


func test_bindings_and_look_values_survive_a_save_and_a_load() -> void:
	InputRemap.rebind(&"reload", _key(KEY_F))
	InputRemap.rebind(&"jump", _pad_button(JOY_BUTTON_Y))
	InputRemap.rebind(&"weapon_1", _pad_button(JOY_BUTTON_DPAD_LEFT))
	_look.mouse_sensitivity = 0.0035
	_look.stick_sensitivity_x = 4.5
	_look.stick_dead_zone = 0.22
	_look.invert_y = true
	_look.rumble_enabled = false
	assert_eq(InputPrefs.save(_path), OK)

	# Wipe what is in memory, as a fresh launch would.
	InputRemap.reset_to_defaults()
	var fresh := LookSettings.new()
	for field: StringName in InputPrefs.LOOK_FIELDS:
		_look.set(field, fresh.get(field))
	assert_eq(_key_of(&"reload"), KEY_R)

	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"reload"), KEY_F)
	assert_eq(_button_of(&"reload"), JOY_BUTTON_X, "the untouched slot keeps its default")
	assert_eq(_button_of(&"jump"), JOY_BUTTON_Y)
	assert_eq(_key_of(&"jump"), KEY_SPACE)
	assert_eq(
		_button_of(&"weapon_1"), JOY_BUTTON_DPAD_LEFT, "a slot that shipped empty can be filled"
	)
	assert_almost_eq(_look.mouse_sensitivity, 0.0035, 0.00001)
	assert_almost_eq(_look.stick_sensitivity_x, 4.5, 0.00001)
	assert_almost_eq(_look.stick_dead_zone, 0.22, 0.00001)
	assert_true(_look.invert_y)
	assert_false(_look.rumble_enabled)
	assert_same(InputPrefs.look_settings(_path), _look, "everyone shares one settings object")


func test_an_emptied_slot_stays_empty_after_a_load() -> void:
	InputRemap.set_binding(&"sprint", true, null)
	InputPrefs.save(_path)
	InputRemap.reset_to_defaults()
	InputPrefs.load_and_apply(_path)
	assert_null(InputRemap.binding(&"sprint", true))
	assert_eq(_key_of(&"sprint"), KEY_SHIFT)


func test_only_changed_bindings_are_written() -> void:
	InputRemap.rebind(&"reload", _key(KEY_F))
	InputPrefs.save(_path)
	var file := ConfigFile.new()
	assert_eq(file.load(_path), OK)
	assert_eq(Array(file.get_section_keys(InputPrefs.KEY_SECTION)), ["reload"])
	assert_false(file.has_section(InputPrefs.PAD_SECTION), "no pad binding was changed")
	assert_eq(file.get_section_keys(InputPrefs.LOOK_SECTION).size(), InputPrefs.LOOK_FIELDS.size())


func test_missing_file_leaves_the_defaults() -> void:
	InputRemap.rebind(&"reload", _key(KEY_F))
	InputPrefs.load_and_apply("user://no_such_input_file.cfg")
	assert_eq(_key_of(&"reload"), KEY_R, "loading starts from the shipped layout")
	assert_almost_eq(_look.mouse_sensitivity, LookSettings.new().mouse_sensitivity, 0.00001)


func test_nonsense_in_the_file_is_ignored() -> void:
	var file := ConfigFile.new()
	file.set_value(InputPrefs.LOOK_SECTION, "mouse_sensitivity", "fast please")
	file.set_value(InputPrefs.LOOK_SECTION, "invert_y", 7)
	file.set_value(InputPrefs.LOOK_SECTION, "stick_curve", 3)
	file.set_value(InputPrefs.KEY_SECTION, "reload", "not a binding")
	file.set_value(
		InputPrefs.KEY_SECTION, "ui_accept", {"type": "key", "physical": KEY_F, "code": 0}
	)
	file.save(_path)
	InputPrefs.load_and_apply(_path)
	assert_almost_eq(_look.mouse_sensitivity, LookSettings.new().mouse_sensitivity, 0.00001)
	assert_false(_look.invert_y)
	assert_almost_eq(
		_look.stick_curve, 3.0, 0.00001, "a whole number is fine where a number belongs"
	)
	assert_null(InputRemap.binding(&"reload", false), "an unreadable binding leaves the slot empty")
	assert_false(
		InputMap.action_has_event(&"ui_accept", _key(KEY_F)), "menu actions are never touched"
	)


func test_reset_to_defaults_also_resets_look_and_the_file() -> void:
	InputRemap.rebind(&"reload", _key(KEY_F))
	_look.stick_sensitivity_y = 9.0
	InputPrefs.save(_path)
	InputPrefs.reset_to_defaults(_path)
	assert_eq(_key_of(&"reload"), KEY_R)
	assert_almost_eq(_look.stick_sensitivity_y, LookSettings.new().stick_sensitivity_y, 0.00001)
	InputPrefs.load_and_apply(_path)
	assert_eq(_key_of(&"reload"), KEY_R, "the saved file was reset too")
