extends GutTest
## The rules behind the Controls tab: the stick that stays put, undo, what cancels a
## change, and the sentences said along the way.

var _path: String = ""
var _look: LookSettings
var _glyphs: InputGlyphs
var _capture: BindingCapture


func before_each() -> void:
	InputMap.load_from_project_settings()
	_path = "user://test_controls_%d_%d.cfg" % [Time.get_ticks_usec(), randi() % 100000]
	_look = InputPrefs.look_settings(_path)
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	_glyphs = add_child_autofree(InputGlyphs.new())
	_capture = add_child_autofree(BindingCapture.new())
	watch_signals(_capture)


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	InputMap.load_from_project_settings()
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE


func test_a_direction_that_left_the_stick_is_put_back() -> void:
	InputRemap.set_binding(&"move_forward", true, _button(JOY_BUTTON_Y))
	assert_true(MoveStick.restore(_path), "something was put right")
	var now: InputEventJoypadMotion = InputRemap.binding(&"move_forward", true)
	assert_not_null(now, "forward is on an axis again")
	assert_eq(now.axis, JOY_AXIS_LEFT_Y)
	assert_eq(now.axis_value, -1.0)
	assert_true(FileAccess.file_exists(_path), "and it was saved")
	assert_false(MoveStick.restore(_path), "a second look finds nothing to do")


func test_sticks_are_never_offered_as_buttons_but_triggers_are() -> void:
	assert_true(MoveStick.is_stick_push(_axis(JOY_AXIS_LEFT_X, 1.0)))
	assert_true(MoveStick.is_stick_push(_axis(JOY_AXIS_RIGHT_Y, -1.0)))
	assert_false(MoveStick.is_stick_push(_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)))
	assert_false(MoveStick.is_stick_push(_button(JOY_BUTTON_A)))


func test_a_snapshot_undoes_a_swap() -> void:
	var before: BindingSnapshot = BindingSnapshot.take()
	assert_eq(before.changed_actions(), [] as Array[StringName])
	InputRemap.rebind(&"jump", _button(JOY_BUTTON_X))
	assert_eq(before.changed_actions(), [&"jump", &"reload"] as Array[StringName])
	before.restore()
	assert_eq(_pad_of(&"jump"), JOY_BUTTON_A)
	assert_eq(_pad_of(&"reload"), JOY_BUTTON_X)
	assert_eq(before.changed_actions(), [] as Array[StringName])


func test_a_snapshot_remembers_an_empty_slot() -> void:
	var before: BindingSnapshot = BindingSnapshot.take()
	InputRemap.rebind(&"weapon_1", _button(JOY_BUTTON_X))
	assert_null(InputRemap.binding(&"reload", true), "Reload lost its button to Marker 1")
	before.restore()
	assert_null(InputRemap.binding(&"weapon_1", true), "Marker 1 is empty again")
	assert_eq(_pad_of(&"reload"), JOY_BUTTON_X)


## The wait used to end only when the page was redrawn. Hidden with the wait still on (the
## match ended while "Press a key..." was up), it swallowed and bound the next press.
func test_a_wait_ends_when_its_page_is_hidden() -> void:
	var page: Control = add_child_autofree(Control.new())
	var capture := BindingCapture.new()
	page.add_child(capture)
	watch_signals(capture)
	capture.start(false, false)
	assert_true(capture.is_listening())
	page.hide()
	capture._input(_key(KEY_K))
	assert_false(capture.is_listening(), "the wait is over")
	assert_signal_emit_count(capture, "captured", 0, "and the press was not taken as a binding")
	assert_signal_emit_count(capture, "cancelled", 1)
	capture.start(false, false)
	assert_false(capture.is_listening(), "a hidden page cannot start a wait at all")


func test_a_wait_ends_when_a_screen_above_its_page_is_hidden() -> void:
	var screen: Control = add_child_autofree(Control.new())
	var page := Control.new()
	screen.add_child(page)
	var capture := BindingCapture.new()
	page.add_child(capture)
	watch_signals(capture)
	capture.start(true, false)
	screen.hide()
	capture._process(0.016)
	assert_false(capture.is_listening(), "it does not wait out its 8 seconds unseen")
	assert_signal_emit_count(capture, "cancelled", 1)
	assert_signal_emit_count(capture, "captured", 0)


func test_a_wait_ends_when_its_page_leaves_the_tree() -> void:
	var page := Control.new()
	add_child(page)
	var capture := BindingCapture.new()
	page.add_child(capture)
	capture.start(false, false)
	remove_child(page)
	assert_false(capture.is_listening())
	page.free()


## The whole Controls tab, hidden the way the pause menu hides Settings when a match ends.
func test_the_controls_tab_drops_its_wait_when_settings_is_hidden() -> void:
	var settings: Control = add_child_autofree(Control.new())
	var page := SettingsControlsPage.new()
	page.prefs_path = _path
	settings.add_child(page)
	page.refresh()
	var slot: Button = page.find_child("ReloadKey", true, false) as Button
	slot.pressed.emit()
	assert_eq(slot.text, "Press a key...")
	settings.hide()
	assert_eq(slot.text, "R", "the slot shows the key again")
	var press: InputEventKey = _key(KEY_K)
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	await wait_process_frames(2)
	press = _key(KEY_K)
	press.pressed = false
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	var now: InputEventKey = InputRemap.binding(&"reload", false) as InputEventKey
	assert_eq(now.physical_keycode, KEY_R, "a press after the screen closed was not bound")


## The first press says what goes. Whoever pressed it twice in a row has not read that yet.
func test_reset_pressed_twice_in_a_row_resets_nothing() -> void:
	const DoublePress := preload("res://tests/menus/double_press.gd")
	var twice := DoublePress.new()
	var page := SettingsControlsPage.new()
	page.prefs_path = _path
	add_child_autofree(page)
	page.refresh()
	var reset: Button = add_child_autofree(Button.new())
	var index: int = page.footer_actions().find(SettingsControlsPage.RESET_LABEL)
	reset.pressed.connect(page.run_footer_action.bind(index))
	reset.grab_focus()
	watch_signals(page)
	twice.press("Enter")
	await twice.come_late("Enter")
	assert_signal_emit_count(page, "footer_actions_changed", 1)
	assert_eq(page.footer_actions()[index], SettingsControlsPage.RESET_CONFIRM_LABEL)
	await wait_seconds(0.2)
	twice.press("Enter")
	assert_eq(page.footer_actions()[index], SettingsControlsPage.RESET_LABEL, "now it did")


func test_a_refused_change_says_why_and_what_to_do() -> void:
	assert_eq(
		ControlsWords.refused(
			InputRemap.Refusal.LEAVES_UNBOUND, &"weapon_1", &"pause", "Start", "", true
		),
		"Start is the Pause button. Pick another."
	)
	assert_eq(
		ControlsWords.refused(
			InputRemap.Refusal.SWAP_CANCEL_KEY, &"pause", &"shoot", "Left click", "Esc", false
		),
		"That would move Shoot to Esc, which backs out of menus. Pick another."
	)
	assert_eq(
		ControlsWords.refused(InputRemap.Refusal.CANCEL_KEY, &"jump", &"pause", "Esc", "", false),
		"Esc backs out of menus, so Jump can't go on it. Pick another."
	)
	assert_eq(
		ControlsWords.refused(InputRemap.Refusal.MENU_KEY, &"shoot", &"", "Enter", "", false),
		"The menus use Enter, so Shoot can't go on it. Pick another."
	)
	assert_eq(
		ControlsWords.refused(
			InputRemap.Refusal.SWAP_MENU_KEY, &"jump", &"shoot", "Left click", "Space", false
		),
		"That would move Shoot to Space, which the menus use. Pick another."
	)
	assert_eq(
		ControlsWords.refused(InputRemap.Refusal.UNUSABLE, &"jump", &"", "", "", false),
		"That one can't be used. Nothing changed."
	)


## Through the page: Marker 1's empty controller slot must not take Start.
func test_the_controls_tab_refuses_to_strand_pause() -> void:
	var page := SettingsControlsPage.new()
	page.prefs_path = _path
	add_child_autofree(page)
	page.refresh()
	watch_signals(page)
	(page.find_child("Weapon1Pad", true, false) as Button).pressed.emit()
	page._on_captured(_button(JOY_BUTTON_START))
	assert_signal_emitted_with_parameters(
		page, "status_changed", ["Start is the Pause button. Pick another."]
	)
	assert_eq(_pad_of(&"pause"), JOY_BUTTON_START)
	assert_null(InputRemap.binding(&"weapon_1", true))
	assert_eq(page.footer_actions()[SettingsControlsPage.UNDO], "", "nothing to undo")


func test_esc_and_b_both_cancel_a_key_change() -> void:
	_capture.start(false, false)
	_capture._input(_button(JOY_BUTTON_B))
	assert_signal_emit_count(_capture, "cancelled", 1)
	assert_false(_capture.is_listening())
	_capture.start(false, false)
	_capture._input(_key(KEY_ESCAPE))
	assert_signal_emit_count(_capture, "cancelled", 2)
	assert_signal_emit_count(_capture, "captured", 0)


func test_esc_and_b_both_cancel_a_controller_button_change() -> void:
	_capture.start(true, false)
	_capture._input(_button(JOY_BUTTON_B))
	assert_signal_emit_count(_capture, "cancelled", 1)
	_capture.start(true, false)
	_capture._input(_key(KEY_ESCAPE))
	assert_signal_emit_count(_capture, "cancelled", 2)
	assert_signal_emit_count(_capture, "captured", 0)


func test_the_action_that_ships_on_b_can_be_put_back_on_b() -> void:
	assert_true(BindingCapture.is_cancel(InputRemap.default_binding(&"crouch", true)))
	assert_true(BindingCapture.is_cancel(InputRemap.default_binding(&"pause", false)))
	assert_false(BindingCapture.is_cancel(InputRemap.default_binding(&"jump", true)))
	assert_false(BindingCapture.is_cancel(null))
	_capture.start(true, true)
	_capture._input(_button(JOY_BUTTON_B))
	assert_signal_emit_count(_capture, "captured", 1, "B is the answer for Crouch")
	_capture.start(true, true)
	_capture._input(_key(KEY_ESCAPE))
	assert_signal_emit_count(_capture, "cancelled", 1, "and Esc still backs out")


func test_a_stick_push_is_ignored_while_waiting_for_a_button() -> void:
	_capture.start(true, false)
	_capture._input(_axis(JOY_AXIS_LEFT_Y, -1.0))
	_capture._input(_axis(JOY_AXIS_RIGHT_X, 1.0))
	assert_true(_capture.is_listening(), "still waiting")
	assert_signal_emit_count(_capture, "captured", 0)
	_capture._input(_axis(JOY_AXIS_TRIGGER_LEFT, 1.0))
	assert_signal_emit_count(_capture, "captured", 1, "a trigger is a button")


func test_the_prompt_names_the_way_out_for_the_device_in_hand() -> void:
	assert_eq(
		ControlsWords.prompt(&"jump", false, false, _glyphs, 8),
		"Press a key or mouse button for Jump. Esc cancels. 8 s left."
	)
	_glyphs.note_event(_button(JOY_BUTTON_A))
	assert_eq(
		ControlsWords.prompt(&"jump", false, false, _glyphs, 7),
		"Press a key or mouse button for Jump. B cancels. 7 s left."
	)
	assert_eq(
		ControlsWords.prompt(&"crouch", true, true, _glyphs, 8),
		"Press a controller button for Crouch. B is a choice here, so wait to cancel. 8 s left."
	)
	assert_eq(
		ControlsWords.prompt(&"pause", false, true, _glyphs, 8),
		"Press a key or mouse button for Pause. B cancels. 8 s left.",
		"Esc binds for Pause, but the controller's B still backs out"
	)


func test_a_swap_is_said_in_plain_words() -> void:
	assert_eq(
		ControlsWords.moved(&"reload", "A"),
		"Reload had that one, so Reload moved to A. Undo puts both back."
	)
	assert_eq(
		ControlsWords.moved(&"reload", ""),
		"Reload had that one and has nothing now. Undo puts both back."
	)
	assert_eq(ControlsWords.undone([&"jump"]), "Undone. Jump is back where it was.")
	assert_eq(
		ControlsWords.undone([&"jump", &"reload"]),
		"Undone. Jump and Reload are back where they were."
	)


func test_jargon_is_replaced_on_the_controls_tab() -> void:
	assert_eq(
		ControlsWords.action_name(&"toggle_camera"),
		"Switch view (first person / over the shoulder)"
	)
	assert_eq(ControlsWords.action_name(&"next_weapon"), "Next marker")
	for action: StringName in InputRemap.actions():
		var shown: String = ControlsWords.action_name(action).to_lower()
		assert_false(shown.contains("weapon"), "%s says weapon" % action)
		assert_false(shown.contains("3rd"), "%s still has the old camera name" % action)


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = index
	event.pressed = true
	return event


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	event.axis_value = value
	return event


func _pad_of(action: StringName) -> int:
	var event: InputEventJoypadButton = InputRemap.binding(action, true) as InputEventJoypadButton
	return event.button_index if event != null else -1
