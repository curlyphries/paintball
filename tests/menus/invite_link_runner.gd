extends "res://tests/menus/menu_walker.gd"
## Opens the game the way a friend's invite link does (`?code=AB12CD` on the page address)
## and checks it goes straight to the lobby, and that Back from the lobby shows the menu
## instead of bouncing to the lobby again.
## Outside a browser there is no page address, so the walk hands the menu its code.
##   tools/godot.sh --headless --fixed-fps 60 res://tests/menus/invite_link_runner.tscn
## Exits 0 when every check passes, 1 otherwise.

const MAIN_MENU := "res://scenes/main_menu.tscn"
const LOBBY := "res://scenes/lobby.tscn"


func _init() -> void:
	_guarded = [GameSettings.PREFS_PATH, InputPrefs.PATH, AudioPrefs.PATH]


func _walk() -> void:
	var menu: Control = (load(MAIN_MENU) as PackedScene).instantiate() as Control
	menu.set(&"invite_code", "AB12CD")
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await _wait_for_scene(LOBBY)
	_check(_text_of("CreateButton") != "", "the lobby offers to make a room or join one", "")
	_check_layout("lobby after an invite link")
	await _tap(_pad(JOY_BUTTON_B), false)
	await _wait_for_scene(MAIN_MENU)
	for i: int in 10:
		await get_tree().process_frame
	_check(
		get_tree().current_scene.scene_file_path == MAIN_MENU,
		"Back from the lobby stays on the menu: the link is only followed once",
		get_tree().current_scene.scene_file_path
	)
	_check(_focus_name() == "button 'PLAY'", "with Play focused", _focus_name())
	_check_layout("main menu after an invite link")
