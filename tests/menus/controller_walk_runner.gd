extends "res://tests/menus/menu_walker.gd"
## A player with only a controller, never a key or a mouse: main menu -> Play -> change the
## mode -> Play; and main menu -> Settings -> Controls -> start a key change -> cancel with
## B -> change a controller button -> Undo -> Back.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/menus/controller_walk_runner.tscn
## Exits 0 when every check passes, 1 otherwise.

const MAIN_MENU := "res://scenes/main_menu.tscn"
const PLAY_MENU := "res://scenes/ui/menus/play_menu.tscn"
const SETTINGS_MENU := "res://scenes/ui/menus/settings_menu.tscn"
const MATCH_SCENE := "res://scenes/match.tscn"
const UNDO := "button 'Undo last change'"


func _init() -> void:
	_guarded = [PlayPrefs.PATH, InputPrefs.PATH, GameSettings.PREFS_PATH, AudioPrefs.PATH]


func _walk() -> void:
	InputPrefs.load_and_apply()
	await _open(MAIN_MENU)
	await _walk_play()
	await _open(MAIN_MENU)
	await _walk_controls()


func _walk_play() -> void:
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'PLAY'")
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(PLAY_MENU)
	_check(
		_text_of("BackButton") == "Back  (B)",
		"the Play screen opens in controller words",
		_text_of("BackButton")
	)
	var menu: PlayMenu = get_tree().current_scene as PlayMenu
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Game mode'", 3)
	for press: int in 3:
		if menu.selection.mode_key == &"ffa":
			break
		await _tap(_pad(JOY_BUTTON_DPAD_LEFT))
	_check(
		menu.selection.mode_key == &"ffa",
		"left on Game mode gets round to Free-for-All",
		menu.selection.mode_key
	)
	_check(
		_text_of("FooterNote") == "8-player Free-for-All on Warehouse",
		"the summary follows the mode",
		_text_of("FooterNote")
	)
	_check(
		_text_of("FooterDetail") == "Normal bots. Most tags after 5 minutes.",
		"and says nothing of your base, which this mode doesn't have",
		_text_of("FooterDetail")
	)
	await _press_and_load()


func _press_and_load() -> void:
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'PLAY'", 3)
	await _tap(_pad(JOY_BUTTON_A), false)
	_check(
		_text_of("FooterNote") == "Loading Warehouse…",
		"A on Play says which map is loading",
		_text_of("FooterNote")
	)
	_check(
		get_tree().current_scene.scene_file_path == PLAY_MENU,
		"and that is still the screen showing when it says so",
		""
	)
	await _wait_for_scene(MATCH_SCENE)
	var game: Match = get_tree().current_scene as Match
	_check(
		game != null and game.ctx != null and game.ctx.options.mode_key == &"ffa",
		"the match that loaded is the Free-for-All that was picked",
		""
	)


func _walk_controls() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'SETTINGS'")
	await _tap(_pad(JOY_BUTTON_A), false)
	await _wait_for_scene(SETTINGS_MENU)
	_check(
		_text_of("BackButton") == "Back  (B)",
		"Settings opens in controller words",
		_text_of("BackButton")
	)
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'Audio'", 2)
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "button 'Controls'", 3)
	await _tap(_pad(JOY_BUTTON_DPAD_DOWN))
	_check(
		_focused() == _find("ShootPad"), "Controls opens in the Controller column", _focus_name()
	)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "JumpPad", 3)
	await _cancel_a_key_change()
	await _change_a_button_and_undo()
	await _tap(_pad(JOY_BUTTON_B), false)
	await _wait_for_scene(MAIN_MENU)


func _cancel_a_key_change() -> void:
	await _press_until(JOY_BUTTON_DPAD_LEFT, "JumpKey", 2)
	var key_slot: Button = _focused() as Button
	await _tap(_pad(JOY_BUTTON_A))
	_check(key_slot.text == "Press a key...", "A on Jump's key starts a key change", key_slot.text)
	_check(
		_text_of("FooterNote").begins_with("Press a key or mouse button for Jump. B cancels."),
		"the prompt names B as the way out",
		_text_of("FooterNote")
	)
	await _tap(_pad(JOY_BUTTON_START))
	_check(key_slot.text == "Press a key...", "Start is not taken as a key", key_slot.text)
	_check(
		_text_of("FooterNote").contains("or B to cancel"),
		"and the way out is said again",
		_text_of("FooterNote")
	)
	await _tap(_pad(JOY_BUTTON_B))
	_check(
		key_slot.text == "Space" and _text_of("FooterNote") == "Nothing changed.",
		"B cancels without waiting out the timer",
		"%s / %s" % [key_slot.text, _text_of("FooterNote")]
	)
	_check(
		get_tree().current_scene.scene_file_path == SETTINGS_MENU and _focused() == key_slot,
		"and Settings is still open on the same slot",
		_focus_name()
	)


func _change_a_button_and_undo() -> void:
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	var pad_slot: Button = _focused() as Button
	await _tap(_pad(JOY_BUTTON_A))
	# A button nothing else uses, so this is no swap.
	await _tap(_pad(JOY_BUTTON_GUIDE))
	_check(
		pad_slot.text == "Guide" and _pad_of(&"jump") == JOY_BUTTON_GUIDE,
		"Guide is now Jump on the controller",
		pad_slot.text
	)
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'Controls'", 6)
	await _tap(_pad(JOY_BUTTON_DPAD_UP))
	await _press_until(JOY_BUTTON_DPAD_LEFT, UNDO, 3)
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		pad_slot.text == "A" and _pad_of(&"jump") == JOY_BUTTON_A,
		"Undo puts Jump back on A",
		pad_slot.text
	)
	_check(
		_text_of("FooterNote") == "Undone. Jump is back where it was.",
		"and says so",
		_text_of("FooterNote")
	)
	_check(_focused() == pad_slot, "focus is back on the slot", _focus_name())


func _pad_of(action: StringName) -> int:
	var event: InputEventJoypadButton = InputRemap.binding(action, true) as InputEventJoypadButton
	return event.button_index if event != null else -1
