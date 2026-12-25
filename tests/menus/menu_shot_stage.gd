extends Control
## Puts one of the menus on stage, as a new player sees it, for tools/shot.sh. That runs in a
## save folder of its own, so nothing here reads or changes what the player picked.
##   tools/shot.sh scene=res://tests/menus/menu_shot_stage.tscn at=1 out=.shots/play
##       [screen=main|play|settings|credits] [tab=Controls] [browser=1] [keys=down,down,accept]
## `tab` is the Settings tab to open, and browser=1 gives it the rows only a browser has.
## `keys` are menu presses made first (up, down, left, right, accept), to show a row further
## along focused or a choice changed.

const SCREENS: Dictionary[String, String] = {
	"main": "res://scenes/main_menu.tscn",
	"play": "res://scenes/ui/menus/play_menu.tscn",
	"settings": "res://scenes/ui/menus/settings_menu.tscn",
	"credits": "res://scenes/ui/menus/credits.tscn",
}

var _screen: String = "main"
var _tab: String = "Audio"
var _in_browser: bool = false
var _keys: PackedStringArray = []


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		var parts: PackedStringArray = argument.split("=", true, 1)
		if parts.size() != 2:
			continue
		match parts[0]:
			"screen":
				_screen = parts[1]
			"tab":
				_tab = parts[1]
			"browser":
				_in_browser = parts[1] == "1"
			"keys":
				_keys = parts[1].split(",", false)
	var screen: Control = (load(SCREENS[_screen]) as PackedScene).instantiate() as Control
	if _screen == "settings" and _in_browser:
		screen.set_script(BrowserSettings)
	add_child(screen)
	if screen is SettingsMenu:
		(screen as SettingsMenu).show_tab(_tab)
	_press_keys.call_deferred()


func _press_keys() -> void:
	for key: String in _keys:
		for pressed: bool in [true, false]:
			var event := InputEventAction.new()
			event.action = StringName("ui_%s" % key)
			event.pressed = pressed
			Input.parse_input_event(event)
			await get_tree().process_frame


## Settings with the Graphics tab it has in a browser.
class BrowserSettings:
	extends SettingsMenu

	func _make_pages() -> Array[SettingsPage]:
		return [
			SettingsAudioPage.new(),
			SettingsLookPage.new(),
			SettingsControlsPage.new(),
			SettingsGraphicsPage.new(true),
		]
