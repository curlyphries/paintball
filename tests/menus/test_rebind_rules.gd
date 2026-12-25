extends GutTest
## The changes InputRemap refuses, so no menu or match is left without a way out: Pause
## keeps a button, Esc and B stay on the actions that ship there, and Shoot stays off the
## keys that work the menus.

const _OK := InputRemap.Refusal.NONE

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


func _key_of(action: StringName) -> Key:
	return (InputRemap.binding(action, false) as InputEventKey).physical_keycode


func _button_of(action: StringName) -> JoyButton:
	return (InputRemap.binding(action, true) as InputEventJoypadButton).button_index


func _mouse(index: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = true
	return event


func test_a_refused_change_is_never_half_made() -> void:
	var before: BindingSnapshot = BindingSnapshot.take()
	for action: StringName in InputRemap.actions():
		for event: InputEvent in [
			_pad_button(JOY_BUTTON_START),
			_pad_button(JOY_BUTTON_B),
			_pad_button(JOY_BUTTON_A),
			_key(KEY_ESCAPE),
			_key(KEY_ENTER),
			_mouse(MOUSE_BUTTON_LEFT),
		]:
			if InputRemap.try_rebind(action, event) == _OK:
				before.restore()
			else:
				assert_eq(before.changed_actions(), [] as Array[StringName], str(action))


## Pause on a controller is Start. Marker 1 ships with no controller button, so a swap
## would hand Pause nothing: a pad-only player could no longer pause or leave.
func test_pause_is_never_left_without_a_button() -> void:
	assert_null(InputRemap.binding(&"weapon_1", true), "Marker 1 ships with an empty pad slot")
	assert_eq(
		InputRemap.refusal(&"weapon_1", _pad_button(JOY_BUTTON_START)),
		InputRemap.Refusal.LEAVES_UNBOUND
	)
	assert_eq(
		InputRemap.try_rebind(&"weapon_1", _pad_button(JOY_BUTTON_START)),
		InputRemap.Refusal.LEAVES_UNBOUND
	)
	assert_eq(_button_of(&"pause"), JOY_BUTTON_START, "Pause keeps Start")
	assert_null(InputRemap.binding(&"weapon_1", true), "and Marker 1 got nothing")
	# A real swap is still fine: Pause ends up on the other action's old button.
	assert_eq(InputRemap.try_rebind(&"reload", _pad_button(JOY_BUTTON_START)), _OK)
	assert_eq(_button_of(&"pause"), JOY_BUTTON_X)


func test_an_ordinary_action_may_still_lose_its_button_to_an_empty_slot() -> void:
	assert_eq(InputRemap.try_rebind(&"weapon_1", _pad_button(JOY_BUTTON_X)), _OK)
	assert_null(InputRemap.binding(&"reload", true), "the Controls page says so and offers Undo")


## Pause ships on Esc. Putting Pause on the left mouse button would swap Shoot onto Esc,
## which the page itself refuses to bind to anything but Pause.
func test_a_swap_never_moves_esc_onto_an_ordinary_action() -> void:
	assert_eq(
		InputRemap.refusal(&"pause", _mouse(MOUSE_BUTTON_LEFT)), InputRemap.Refusal.SWAP_CANCEL_KEY
	)
	assert_ne(InputRemap.try_rebind(&"pause", _mouse(MOUSE_BUTTON_LEFT)), _OK)
	assert_eq(_key_of(&"pause"), KEY_ESCAPE)
	assert_true(InputRemap.binding(&"shoot", false) is InputEventMouseButton, "Shoot stays put")
	assert_eq(InputRemap.try_rebind(&"pause", _key(KEY_P)), _OK, "a free key is fine")
	assert_eq(_key_of(&"pause"), KEY_P)


func test_a_swap_never_moves_b_onto_an_ordinary_action() -> void:
	assert_eq(
		InputRemap.refusal(&"crouch", _pad_button(JOY_BUTTON_A)),
		InputRemap.Refusal.SWAP_CANCEL_KEY,
		"Crouch ships on B. Jump would be handed B"
	)
	assert_ne(InputRemap.try_rebind(&"crouch", _pad_button(JOY_BUTTON_A)), _OK)
	assert_eq(_button_of(&"jump"), JOY_BUTTON_A)
	assert_eq(_button_of(&"crouch"), JOY_BUTTON_B)


func test_esc_and_b_only_go_on_the_actions_that_ship_there() -> void:
	assert_eq(InputRemap.refusal(&"reload", _key(KEY_ESCAPE)), InputRemap.Refusal.CANCEL_KEY)
	assert_eq(
		InputRemap.refusal(&"reload", _pad_button(JOY_BUTTON_B)), InputRemap.Refusal.CANCEL_KEY
	)
	assert_eq(InputRemap.try_rebind(&"reload", _key(KEY_ESCAPE)), InputRemap.Refusal.CANCEL_KEY)
	assert_eq(_key_of(&"reload"), KEY_R, "a refused change changes nothing")
	assert_eq(InputRemap.try_rebind(&"pause", _key(KEY_P)), _OK)
	assert_eq(InputRemap.try_rebind(&"pause", _key(KEY_ESCAPE)), _OK, "Pause may go back on Esc")
	assert_eq(InputRemap.try_rebind(&"crouch", _pad_button(JOY_BUTTON_DPAD_DOWN)), _OK)
	assert_eq(InputRemap.try_rebind(&"crouch", _pad_button(JOY_BUTTON_B)), _OK, "Crouch on B")


func test_shoot_never_lands_on_a_key_the_menus_use() -> void:
	for menu_key: Key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_UP, KEY_LEFT]:
		assert_eq(
			InputRemap.refusal(&"shoot", _key(menu_key)),
			InputRemap.Refusal.MENU_KEY,
			OS.get_keycode_string(menu_key)
		)
	assert_eq(InputRemap.refusal(&"shoot", _pad_button(JOY_BUTTON_A)), InputRemap.Refusal.MENU_KEY)
	# Jump ships on Space. Putting Jump on the left mouse button would swap Shoot to Space.
	assert_eq(
		InputRemap.refusal(&"jump", _mouse(MOUSE_BUTTON_LEFT)), InputRemap.Refusal.SWAP_MENU_KEY
	)
	assert_ne(InputRemap.try_rebind(&"jump", _mouse(MOUSE_BUTTON_LEFT)), _OK)
	assert_eq(_key_of(&"jump"), KEY_SPACE)
	assert_ne(InputRemap.try_rebind(&"shoot", _key(KEY_ENTER)), _OK)
	assert_true(InputRemap.binding(&"shoot", false) is InputEventMouseButton, "Shoot stays put")
	assert_eq(InputRemap.try_rebind(&"shoot", _key(KEY_F)), _OK, "an ordinary key is fine")
	assert_eq(InputRemap.try_rebind(&"reload", _key(KEY_F)), _OK, "and so is a swap to one")
	assert_eq(_key_of(&"shoot"), KEY_R)
