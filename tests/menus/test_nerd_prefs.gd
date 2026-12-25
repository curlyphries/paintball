extends GutTest
## The "Show nerd stats" switch: saved in a file of its own, flipped from the Graphics
## tab, and heard at once by a panel that is on screen.

const PATH := "user://test_nerd_prefs.cfg"
const GRAPHICS_PATH := "user://test_nerd_prefs_graphics.cfg"

var _heard: Array[bool] = []


func before_each() -> void:
	_forget()
	_heard.clear()


func after_each() -> void:
	_forget()


func test_it_is_off_until_the_player_turns_it_on() -> void:
	assert_false(NerdPrefs.shown(PATH))
	assert_false(FileAccess.file_exists(PATH), "reading never writes")
	assert_eq(NerdPrefs.save_shown(true, PATH), OK)
	assert_true(NerdPrefs.shown(PATH))
	NerdPrefs.save_shown(false, PATH)
	assert_false(NerdPrefs.shown(PATH))


func test_a_file_edited_by_hand_cannot_turn_it_into_something_else() -> void:
	var file := ConfigFile.new()
	file.set_value(NerdPrefs.SECTION, NerdPrefs.KEY, "yes please")
	file.save(PATH)
	assert_false(NerdPrefs.shown(PATH))


func test_the_graphics_tab_flips_it_saves_it_and_tells_the_panel() -> void:
	var listener := NerdListener.new()
	listener.heard = _heard
	add_child_autofree(listener)
	listener.add_to_group(NerdPrefs.LISTENER_GROUP)
	var page := SettingsGraphicsPage.new()
	page.prefs_path = GRAPHICS_PATH
	page.nerd_prefs_path = PATH
	add_child_autofree(page)
	page.refresh()
	var row: MenuOptionRow = page.find_child("NerdStatsRow", true, false) as MenuOptionRow
	assert_eq(row.title(), "Show nerd stats")
	assert_eq(row.value_text(), "Off")
	row.step(1)
	assert_true(page.nerd_stats())
	assert_eq(_heard, [true] as Array[bool], "a panel on screen hears at once")
	assert_false(NerdPrefs.shown(PATH), "the file is written a moment later")
	page.save_now()
	assert_true(NerdPrefs.shown(PATH))
	row.step(-1)
	page.save_now()
	assert_false(NerdPrefs.shown(PATH))
	assert_eq(_heard, [true, false] as Array[bool])


func test_the_row_opens_on_what_was_saved() -> void:
	NerdPrefs.save_shown(true, PATH)
	var page := SettingsGraphicsPage.new()
	page.prefs_path = GRAPHICS_PATH
	page.nerd_prefs_path = PATH
	add_child_autofree(page)
	page.refresh()
	var row: MenuOptionRow = page.find_child("NerdStatsRow", true, false) as MenuOptionRow
	assert_eq(row.value_text(), "On")


func _forget() -> void:
	for path: String in [PATH, GRAPHICS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Stands in for the panel: writes down every time the switch reaches it.
class NerdListener:
	extends Node
	var heard: Array[bool] = []

	func set_nerd_stats(shown: bool) -> void:
		heard.append(shown)
