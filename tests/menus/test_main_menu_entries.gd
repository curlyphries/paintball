extends GutTest
## The main menu's one list: what is on it, in which order, and where each entry goes.

const DoublePress := preload("res://tests/menus/double_press.gd")

var _column: VBoxContainer
var _address: Variant


func before_all() -> void:
	_address = ProjectSettings.get_setting(MainMenuEntries.FULL_VERSION_SETTING)


func before_each() -> void:
	GameSettings.next_match = null
	GameSettings.last_input_device = InputGlyphs.Device.KEYBOARD_MOUSE
	ProjectSettings.set_setting(MainMenuEntries.FULL_VERSION_SETTING, "https://example.com/game/")
	var root: Control = add_child_autofree(Control.new())
	_column = VBoxContainer.new()
	root.add_child(_column)


func after_all() -> void:
	ProjectSettings.set_setting(MainMenuEntries.FULL_VERSION_SETTING, _address)
	GameSettings.next_match = null


func test_the_list_is_in_one_order_with_play_on_top() -> void:
	MainMenuEntries.install(_column)
	var wanted: Array[String] = [
		"PlayButton",
		"PlayOnlineButton",
		"SettingsButton",
		"CreditsButton",
		"PlayTheFullVersionButton",
		"QuitButton",
	]
	assert_eq(_button_names(), wanted)
	var play: Button = _button("PlayButton")
	assert_eq(play.text, "PLAY")
	assert_eq(play.theme_type_variation, &"PrimaryButton", "Play is the one yellow button")
	for other: String in wanted.slice(1):
		assert_ne(_button(other).theme_type_variation, &"PrimaryButton", "%s isn't yellow" % other)


func test_play_has_the_focus() -> void:
	MainMenuEntries.install(_column)
	assert_eq(get_viewport().gui_get_focus_owner(), _button("PlayButton"))


func test_every_entry_opens_the_scene_it_names() -> void:
	MainMenuEntries.install(_column)
	var wanted: Dictionary[String, String] = {
		"PlayButton": "res://scenes/ui/menus/play_menu.tscn",
		"PlayOnlineButton": "res://scenes/lobby.tscn",
		"SettingsButton": "res://scenes/ui/menus/settings_menu.tscn",
		"CreditsButton": "res://scenes/ui/menus/credits.tscn",
	}
	for entry: String in wanted:
		var opens: Array[String] = []
		for link: Dictionary in _button(entry).pressed.get_connections():
			opens.append_array((link["callable"] as Callable).get_bound_arguments())
		assert_eq(opens, [wanted[entry]], entry)
		assert_true(ResourceLoader.exists(wanted[entry]), "%s exists" % wanted[entry])


func test_the_full_version_is_only_offered_with_an_address_for_it() -> void:
	MainMenuEntries.install(_column)
	assert_eq(MainMenuEntries.full_version_address(), "https://example.com/game/")
	assert_eq(_button("PlayTheFullVersionButton").text, "PLAY THE FULL VERSION")
	for written: Variant in ["", "   ", "example.com", "file:///etc/hosts", null]:
		ProjectSettings.set_setting(MainMenuEntries.FULL_VERSION_SETTING, written)
		assert_eq(MainMenuEntries.full_version_address(), "", str(written))
		var column := VBoxContainer.new()
		_column.get_parent().add_child(column)
		MainMenuEntries.install(column)
		assert_null(column.get_node_or_null("PlayTheFullVersionButton"), str(written))
		assert_eq(
			_after(column.get_node("CreditsButton") as Button),
			column.get_node("QuitButton"),
			"and the way down goes on without it"
		)


func test_up_from_play_wraps_to_the_last_entry() -> void:
	MainMenuEntries.install(_column)
	var play: Button = _button("PlayButton")
	var quit: Button = _button("QuitButton")
	assert_eq(play.get_node(play.focus_neighbor_top), quit)
	assert_eq(_after(quit), play)


func test_the_hint_names_the_device_in_hand() -> void:
	MainMenuEntries.install(_column)
	var hint: Label = _column.get_node("HintLabel") as Label
	assert_eq(hint.text, "Arrow keys move. Enter chooses.")
	assert_gte(hint.get_theme_font_size(&"font_size"), 14)
	# Presses left over from the test before this one land first.
	await wait_process_frames(1)
	DoublePress.new().tap_pad(JOY_BUTTON_DPAD_DOWN)
	assert_eq(hint.text, "D-pad or left stick moves. A chooses.")


## The menu scene is as tall as its list, with the whole panel on the smallest screen.
func test_the_menu_fits_a_720_line_screen() -> void:
	var scene: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	var menu: Control = add_child_autofree(scene.instantiate()) as Control
	await wait_process_frames(2)
	var panel: Control = menu.get_node("Center/Panel") as Control
	assert_between(panel.size.y, 300.0, 680.0)
	assert_eq(menu.get("entries").get_parent(), menu.get_node("Center/Panel/Column/List"))


## The entry that has the focus after a press down.
func _after(button: Button) -> Node:
	return button.get_node(button.focus_neighbor_bottom)


func _button(entry: String) -> Button:
	return _column.get_node(entry) as Button


func _button_names() -> Array[String]:
	var names: Array[String] = []
	for child: Node in _column.get_children():
		if child is Button:
			names.append(String(child.name))
	return names
