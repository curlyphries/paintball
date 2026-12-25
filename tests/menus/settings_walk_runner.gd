extends "res://tests/menus/settings_controls_walk.gd"
## Walks the Settings screen with pad and keyboard presses: the three volume sliders, an
## aiming value, a key and a controller button rebound, cancelled and undone, a reset, back
## out, and then the screen opened on top of another scene the way a pause menu would.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/menus/settings_walk_runner.tscn
## Exits 0 when every check passes, 1 otherwise.

const PanelWait := preload("res://tests/menus/panel_wait.gd")
const MAIN_MENU := "res://scenes/main_menu.tscn"
## A little longer than a settings page waits before it writes a change down.
const SAVE_FRAMES := int(LateSave.WAIT_SECONDS * 60.0) + 6

var _closed_count: int = 0
var _test_sounds: int = 0


func _init() -> void:
	_guarded = [
		InputPrefs.PATH,
		AudioPrefs.PATH,
		GameSettings.PREFS_PATH,
		GraphicsPrefs.PATH,
		NerdPrefs.PATH
	]


func _walk() -> void:
	# The saved file is set aside, so this puts the shipped bindings in the Input Map.
	InputPrefs.load_and_apply()
	await _open(SETTINGS_MENU)
	_check(
		_text_of("BackButton") == "Back  (Esc)",
		"opened from the keyboard, Back names Esc",
		_text_of("BackButton")
	)
	await _walk_audio()
	await _walk_aiming()
	await _walk_nerd_stats()
	await _walk_controls()
	await _walk_swap_and_undo()
	await _walk_refusals()
	await _walk_controller_slot()
	await _walk_reset_and_back()
	await _walk_on_top_of_a_scene()


func _walk_audio() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Sound effects'", 2)
	await _tap(_pad(JOY_BUTTON_DPAD_LEFT))
	var bus: int = AudioServer.get_bus_index(&"SFX")
	_check(
		is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.95)),
		"left on Sound effects turns the SFX bus down at once",
		str(AudioServer.get_bus_volume_db(bus))
	)
	_check(
		not FileAccess.file_exists(AudioPrefs.PATH),
		"one step of a slider does not write the file there and then",
		""
	)
	for i: int in SAVE_FRAMES:
		await get_tree().process_frame
	_check(
		is_equal_approx(AudioPrefs.volume(&"SFX"), 0.95),
		"it is saved as 95% once the slider has been still for a moment",
		str(AudioPrefs.volume(&"SFX"))
	)
	_check(
		is_equal_approx(AudioPrefs.volume(&"Master"), 1.0), "the master volume is left alone", ""
	)
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	await _walk_quick_steps()
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Menu sounds'", 3)
	_check_layout("Settings, Audio")
	_check_fits_panel("Settings, Audio")
	_check(
		is_equal_approx(AudioPrefs.volume(&"SFX"), 1.0),
		"moving to another row saves the last one straight away",
		str(AudioPrefs.volume(&"SFX"))
	)
	await _walk_to_silence_and_back()


## Down and up again on the row in focus, as fast as the buttons go.
func _walk_quick_steps() -> void:
	for node: Node in get_tree().current_scene.find_children("*", "VBoxContainer", true, false):
		if node is SettingsAudioPage:
			(node as SettingsAudioPage).test_sound_started.connect(_on_test_sound)
	_test_sounds = 0
	for button: JoyButton in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		for i: int in 10:
			await _tap(_pad(button))
	_check(
		_test_sounds >= 1 and _test_sounds <= 2,
		"20 quick steps play the test sound once or twice, not 20 times",
		str(_test_sounds)
	)


func _walk_to_silence_and_back() -> void:
	var bus: int = AudioServer.get_bus_index(&"UI")
	var shipped: float = AudioPrefs.shipped_db(&"UI")
	for i: int in 20:
		await _tap(_pad(JOY_BUTTON_DPAD_LEFT))
	var row: MenuSliderRow = _focused() as MenuSliderRow
	_check(row.value_text() == "Off", "Menu sounds all the way down reads Off", row.value_text())
	_check(AudioServer.get_bus_volume_db(bus) <= -79.0, "and their bus is silent", "")
	for i: int in 20:
		await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	_check(
		is_equal_approx(AudioServer.get_bus_volume_db(bus), shipped),
		"at 100% they are as loud as the game ships with",
		str(AudioServer.get_bus_volume_db(bus))
	)


func _walk_aiming() -> void:
	var look: LookSettings = InputPrefs.look_settings()
	var shipped: LookSettings = (
		ResourceLoader.load(InputPrefs.LOOK_SETTINGS_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
		as LookSettings
	)
	look.mouse_sensitivity = shipped.mouse_sensitivity
	look.invert_y = false
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'Audio'", 6)
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "button 'Aiming'", 2)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Mouse speed'", 2)
	_check_layout("Settings, Aiming")
	var mouse: MenuSliderRow = _focused() as MenuSliderRow
	_check(
		mouse.value_text() == "100% (default)",
		"Mouse speed reads as a percentage with the default marked",
		mouse.value_text()
	)
	var before: float = look.mouse_sensitivity
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	_check(
		look.mouse_sensitivity > before and mouse.value_text() == "110%",
		"right on Mouse speed makes the mouse faster and drops the default mark",
		"%.4f -> %.4f, %s" % [before, look.mouse_sensitivity, mouse.value_text()]
	)
	await _walk_flip_and_reset(look, before)


func _walk_flip_and_reset(look: LookSettings, before: float) -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Ignore small stick movement'", 8)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Flip stick up and down'", 8)
	var flip: MenuOptionRow = _focused() as MenuOptionRow
	_check(flip.value_text() == "Off (default)", "the shipped choice is marked", flip.value_text())
	await _tap(_pad(JOY_BUTTON_A))
	_check(look.invert_y, "A on Flip stick turns it on", str(look.invert_y))
	for i: int in SAVE_FRAMES:
		await get_tree().process_frame
	var saved := ConfigFile.new()
	saved.load(InputPrefs.PATH)
	_check(
		bool(saved.get_value(InputPrefs.LOOK_SECTION, "invert_y", false)),
		"the aiming change was saved to %s" % InputPrefs.PATH,
		""
	)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "BackButton", 6)
	await _press_until(JOY_BUTTON_DPAD_LEFT, "button 'Reset aiming'", 2)
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		is_equal_approx(look.mouse_sensitivity, before) and not look.invert_y,
		"Reset aiming puts the values back",
		"%.4f %s" % [look.mouse_sensitivity, look.invert_y]
	)


## The Graphics tab: the nerd stats switch flips with the d-pad and is saved.
func _walk_nerd_stats() -> void:
	await _press_until(JOY_BUTTON_DPAD_DOWN, "button 'Aiming'", 2)
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "button 'Graphics'", 3)
	await _press_until(JOY_BUTTON_DPAD_DOWN, "row 'Show nerd stats'", 3)
	_check_layout("Settings, Graphics")
	var row: MenuOptionRow = _focused() as MenuOptionRow
	_check(row != null and row.value_text() == "Off", "nerd stats start off", _focus_name())
	if row == null:
		return
	await _tap(_pad(JOY_BUTTON_DPAD_RIGHT))
	_check(row.value_text() == "On", "right turns nerd stats on", row.value_text())
	_check(row.hint().contains("F4"), "and the line under it names the key", row.hint())
	for i: int in SAVE_FRAMES:
		await get_tree().process_frame
	_check(NerdPrefs.shown(), "the switch was saved to %s" % NerdPrefs.PATH, "")
	await _tap(_pad(JOY_BUTTON_DPAD_LEFT))
	await _press_until(JOY_BUTTON_DPAD_UP, "button 'Graphics'", 3)
	_check(not NerdPrefs.shown(), "left turns it off again, saved on leaving the row", "")
	await _press_until(JOY_BUTTON_DPAD_LEFT, "button 'Aiming'", 3)


func _walk_reset_and_back() -> void:
	await _press_until(JOY_BUTTON_DPAD_RIGHT, "button 'Reset controls'", 2)
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		_focus_name() == "button 'Press again to reset'" and _key_of(&"move_forward") == KEY_K,
		"Reset controls asks first and changes nothing yet",
		_focus_name()
	)
	await _tap(_pad(JOY_BUTTON_A))
	_check(_key_of(&"move_forward") == KEY_K, "a double press is no answer to that", "")
	await PanelWait.until_ready(get_tree())
	await _tap(_pad(JOY_BUTTON_A))
	_check(
		_key_of(&"move_forward") == KEY_W and _key_of(&"move_back") == KEY_S,
		"the second press puts every binding back",
		"forward=%d" % _key_of(&"move_forward")
	)
	await _press_until(JOY_BUTTON_DPAD_LEFT, UNDO, 2)
	await _tap(_pad(JOY_BUTTON_A))
	_check(_key_of(&"move_forward") == KEY_K, "even the reset can be undone", "")
	await _tap(_pad(JOY_BUTTON_B))
	await _wait_for_scene(MAIN_MENU)


## A pause menu will add Settings as a child. Back must hide it and say so, not change scene.
func _walk_on_top_of_a_scene() -> void:
	var menu: SettingsMenu = (load(SETTINGS_MENU) as PackedScene).instantiate() as SettingsMenu
	menu.closed.connect(_on_closed)
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	_check(
		_focus_name() == "row 'Master volume'",
		"opened on top of a scene, Settings takes the focus",
		_focus_name()
	)
	await _tap(_pad(JOY_BUTTON_B))
	_check(_closed_count == 1, "B emits closed once", str(_closed_count))
	_check(not menu.visible, "B hides the screen", str(menu.visible))
	_check(
		get_tree().current_scene.scene_file_path == MAIN_MENU,
		"the scene underneath is still there",
		""
	)
	await _walk_hidden_mid_wait(menu)
	menu.queue_free()
	await get_tree().process_frame


func _on_closed() -> void:
	_closed_count += 1


func _on_test_sound(_bus: StringName) -> void:
	_test_sounds += 1
