extends "res://tests/menus/menu_walker.gd"
## The Controls tab part of the Settings walk: a key and a controller button rebound,
## cancelled, swapped and undone, the changes that are refused, and a wait that must end
## when Settings is hidden. settings_walk_runner.gd extends this and runs it.

const SETTINGS_MENU := "res://scenes/ui/menus/settings_menu.tscn"
const UNDO := "button 'Undo last change'"


func _walk_controls() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'Aiming'", 2)
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "button 'Controls'", 2)
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	_check(
		_focused() == _find("ShootPad"),
		"on a controller, Controls opens in the Controller column",
		_focus_name()
	)
	_check_layout("Settings, Controls")
	_check(
		_find("MoveForwardPad") == null and _find("MoveBackPad") == null,
		"moving has no controller button to change: the left stick is fixed",
		""
	)
	await _tap(_pad(JOY_BUTTON_DPAD_UP))
	await _press_until(JOY_BUTTON_DPAD_LEFT, "MoveForwardKey", 4)
	var slot: Button = _focused() as Button
	await _tap(_pad(JOY_BUTTON_A))
	_check(slot.text == "Press a key...", "A on a key asks for the new key", slot.text)
	_check(
		_text_of("FooterNote").contains("B cancels."),
		"on a controller the prompt says B cancels",
		_text_of("FooterNote")
	)
	await _tap(_pad(JOY_BUTTON_B))
	_check(
		slot.text == "W" and _key_of(&"move_forward") == KEY_W,
		"B cancels the wait and nothing changed",
		slot.text
	)
	_check(
		get_tree().current_scene.scene_file_path == SETTINGS_MENU and _focused() == slot,
		"B did not also leave Settings",
		_focus_name()
	)
	await _walk_key_change(slot)


func _walk_key_change(slot: Button) -> void:
	await _tap(_pad(JOY_BUTTON_A))
	await _tap(_key(KEY_K))
	_check(
		_key_of(&"move_forward") == KEY_K and slot.text == "K",
		"pressing K puts Move forward on K",
		slot.text
	)
	await _tap(_key(KEY_ENTER))
	_check(
		_text_of("FooterNote").contains("Esc cancels."),
		"on the keyboard the prompt says Esc cancels",
		_text_of("FooterNote")
	)
	await _tap(_pad(JOY_BUTTON_X))
	_check(
		slot.text == "Press a key...", "a controller button is refused for a key slot", slot.text
	)
	await _tap(_key(KEY_ESCAPE))
	_check(
		_key_of(&"move_forward") == KEY_K and slot.text == "K", "Esc cancels and keeps K", slot.text
	)
	_check(
		get_tree().current_scene.scene_file_path == SETTINGS_MENU,
		"Esc did not also leave Settings",
		""
	)


func _walk_swap_and_undo() -> void:
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "MoveBackKey", 3)
	var slot: Button = _focused() as Button
	await _tap(_pad(JOY_BUTTON_A))
	await _tap(_key(KEY_K))
	_check(
		_key_of(&"move_back") == KEY_K and _key_of(&"move_forward") == KEY_S,
		"taking a key that is in use swaps the two",
		"back=%d forward=%d" % [_key_of(&"move_back"), _key_of(&"move_forward")]
	)
	_check(
		_text_of("FooterNote").contains("Move forward had that one"),
		"the swap is said out loud",
		_text_of("FooterNote")
	)
	_check(_focus_name() == UNDO, "and Undo is offered under the thumb", _focus_name())
	await _tap(_pad(JOY_BUTTON_DPAD_UP))
	_check(_focused() == slot, "up from Undo goes back to the slot that changed", _focus_name())
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	await _press_until(JOY_BUTTON_DPAD_DOWN, "BackButton", 24)
	await _press_until(JOY_BUTTON_DPAD_LEFT, UNDO, 3)
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		_key_of(&"move_back") == KEY_S and _key_of(&"move_forward") == KEY_K,
		"Undo puts both keys back",
		"back=%d forward=%d" % [_key_of(&"move_back"), _key_of(&"move_forward")]
	)
	_check(_focused() == slot, "and hands focus back to the slot", _focus_name())
	_check(_find("PageButton0").visible == false, "Undo goes away once used", "")


## Changes that would leave the player without a way out are refused, with the reason.
func _walk_refusals() -> void:
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	await _press_until(JOY_BUTTON_DPAD_DOWN, "PauseKey", 24)
	await _tap(_pad(JOY_BUTTON_A))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	await _tap(click)
	_check(
		(
			_text_of("FooterNote")
			== "That would move Shoot to Esc, which backs out of menus. Pick another."
		),
		"Pause on the left mouse button is refused: Shoot would land on Esc",
		_text_of("FooterNote")
	)
	_check(
		_key_of(&"pause") == KEY_ESCAPE and _text_of("ShootKey") == "Left click",
		"and nothing changed",
		"%s / %s" % [_text_of("PauseKey"), _text_of("ShootKey")]
	)
	await _walk_refused_pad_slot()


func _walk_refused_pad_slot() -> void:
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "PausePad", 2)
	await _press_until(JOY_BUTTON_DPAD_UP, "Weapon1Pad", 12)
	await _tap(_pad(JOY_BUTTON_A))
	await _tap(_pad(JOY_BUTTON_START))
	_check(
		_text_of("FooterNote") == "Start is the Pause button. Pick another.",
		"Start on Marker 1's empty slot is refused: Pause would have no button",
		_text_of("FooterNote")
	)
	var pause: InputEventJoypadButton = InputRemap.binding(&"pause", true) as InputEventJoypadButton
	_check(
		pause != null and pause.button_index == JOY_BUTTON_START and _text_of("Weapon1Pad") == "—",
		"Pause keeps Start and Marker 1 stays empty",
		_text_of("Weapon1Pad")
	)
	_check(not _find("PageButton0").visible, "a refused change leaves nothing to undo", "")
	await _press_until(JOY_BUTTON_DPAD_UP, "ShootPad", 16)
	await _press_until(JOY_BUTTON_DPAD_LEFT, "ShootKey", 2)
	await _tap(_pad(JOY_BUTTON_DPAD_UP))


func _walk_controller_slot() -> void:
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "ShootPad", 2)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "JumpPad", 3)
	var pad_slot: Button = _focused() as Button
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		pad_slot.text == "Press a button...",
		"A on a controller slot asks for a button",
		pad_slot.text
	)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = -1.0
	Input.parse_input_event(stick)
	Input.flush_buffered_events()
	await get_tree().process_frame
	_check(
		pad_slot.text == "Press a button...",
		"pushing the left stick is not taken as a button",
		pad_slot.text
	)
	await _walk_pad_change(pad_slot)


func _walk_pad_change(pad_slot: Button) -> void:
	# A button nothing else uses, so this is no swap.
	await _tap(_pad(JOY_BUTTON_GUIDE))
	var bound: InputEventJoypadButton = InputRemap.binding(&"jump", true) as InputEventJoypadButton
	_check(
		bound != null and bound.button_index == JOY_BUTTON_GUIDE and pad_slot.text == "Guide",
		"pressing Guide puts Jump on it",
		pad_slot.text
	)
	_check(_focused() == pad_slot, "nothing else moved, so focus stays on the slot", _focus_name())
	_check(_find("PageButton0").visible, "Undo is on offer for that change", "")
	var saved := ConfigFile.new()
	saved.load(InputPrefs.PATH)
	_check(
		(
			saved.has_section_key(InputPrefs.KEY_SECTION, "move_forward")
			and saved.has_section_key(InputPrefs.PAD_SECTION, "jump")
		),
		"the new bindings were saved to %s" % InputPrefs.PATH,
		""
	)
	await _tap(_pad(JOY_BUTTON_A))
	await _tap(_pad(JOY_BUTTON_X))
	var reload: InputEventJoypadButton = (
		InputRemap.binding(&"reload", true) as InputEventJoypadButton
	)
	_check(
		reload != null and reload.button_index == JOY_BUTTON_GUIDE and _focus_name() == UNDO,
		"taking Reload's button swaps the two and offers Undo",
		_focus_name()
	)


## A match can end while "Press a key..." is up: the pause menu then hides Settings without
## asking it. The wait has to end there, or the next press anywhere is swallowed and bound.
func _walk_hidden_mid_wait(menu: SettingsMenu) -> void:
	menu.show()
	menu.show_tab("Controls")
	await get_tree().process_frame
	var slot: Button = menu.find_child("ReloadKey", true, false) as Button
	slot.grab_focus()
	await _tap(_pad(JOY_BUTTON_A))
	_check(slot.text == "Press a key...", "a wait for Reload's key is up", slot.text)
	menu.hide()
	await _tap(_key(KEY_K))
	_check(
		_key_of(&"reload") == KEY_R and slot.text == "R",
		"hiding Settings ends the wait: the next key press is not bound",
		"%d %s" % [_key_of(&"reload"), slot.text]
	)


func _key_of(action: StringName) -> Key:
	var event: InputEventKey = InputRemap.binding(action, false) as InputEventKey
	return event.physical_keycode if event != null else KEY_NONE
