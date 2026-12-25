class_name MainMenuEntries
extends Node
## Builds the main menu's one list: Play, Play Online, Settings, Credits, the way to the
## full version and Quit. The first four open the screens that are scenes of their own.

const PLAY_SCENE := "res://scenes/ui/menus/play_menu.tscn"
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const SETTINGS_SCENE := "res://scenes/ui/menus/settings_menu.tscn"
const CREDITS_SCENE := "res://scenes/ui/menus/credits.tscn"
## The project setting with the address of the full version. Empty means no button for it.
const FULL_VERSION_SETTING := "links/full_version"
## Said under the list once its button was pressed. A browser may refuse to open a new tab,
## so the address is there to type in by hand.
const FULL_VERSION_OPENED := "Opened in your browser: %s"
const PLAY_HEIGHT := 64.0
const ENTRY_HEIGHT := 44.0

var _column: Control
var _buttons: Array[Control] = []
var _hint: Label
var _glyphs: InputGlyphs


## Builds the list into `column`, top to bottom, with Play focused.
static func install(column: Control) -> MainMenuEntries:
	var entries := MainMenuEntries.new()
	entries.name = "MainMenuEntries"
	column.add_child(entries)
	entries._build(column)
	return entries


## Where the full version is, or "" if this copy of the game names no web address for it.
static func full_version_address() -> String:
	var written: String = str(ProjectSettings.get_setting(FULL_VERSION_SETTING, "")).strip_edges()
	var is_web: bool = written.begins_with("https://") or written.begins_with("http://")
	return written if is_web else ""


func _build(column: Control) -> void:
	MenuPad.ensure_actions()
	_column = column
	_glyphs = InputGlyphs.new()
	add_child(_glyphs)
	var play: Button = _button("PLAY", _open.bind(PLAY_SCENE))
	play.theme_type_variation = &"PrimaryButton"
	play.custom_minimum_size.y = PLAY_HEIGHT
	_button("PLAY ONLINE", _open.bind(LOBBY_SCENE))
	_button("SETTINGS", _open.bind(SETTINGS_SCENE))
	_button("CREDITS", _open.bind(CREDITS_SCENE))
	if full_version_address() != "":
		_button("PLAY THE FULL VERSION", _open_full_version)
	# A browser tab is closed by the browser, so the game offers no Quit there.
	if not OS.has_feature("web"):
		_button("QUIT", _quit)
	MenuFocus.chain_vertical(_buttons)
	_add_hint()
	play.grab_focus()


func _button(text: String, on_pressed: Callable) -> Button:
	var button := Button.new()
	button.name = "%sButton" % text.to_pascal_case()
	button.text = text
	button.custom_minimum_size.y = ENTRY_HEIGHT
	button.pressed.connect(on_pressed)
	_column.add_child(button)
	_buttons.append(button)
	return button


## One line under the list saying how to move and choose with the device in hand.
func _add_hint() -> void:
	_hint = Label.new()
	_hint.name = "HintLabel"
	_hint.theme_type_variation = &"RowHint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_column.add_child(_hint)
	_glyphs.device_changed.connect(_word_hint)
	_word_hint(_glyphs.kind)


func _word_hint(kind: InputGlyphs.Device) -> void:
	var choose: String = _glyphs.text_for(&"ui_accept")
	if kind == InputGlyphs.Device.GAMEPAD:
		_hint.text = "D-pad or left stick moves. %s chooses." % choose
	else:
		_hint.text = "Arrow keys move. %s chooses." % choose


func _open(scene_path: String) -> void:
	get_tree().change_scene_to_file(scene_path)


func _open_full_version() -> void:
	OS.shell_open(full_version_address())
	_hint.text = FULL_VERSION_OPENED % full_version_address()


func _quit() -> void:
	get_tree().quit()
