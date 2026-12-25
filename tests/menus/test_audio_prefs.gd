extends GutTest
## AudioPrefs: how loud everything, the sound effects and the menu sounds are, saved and applied.

var _path: String = ""
var _before: Dictionary[StringName, float] = {}


func before_each() -> void:
	_path = "user://test_audio_%d_%d.cfg" % [Time.get_ticks_usec(), randi() % 100000]
	for bus: StringName in AudioPrefs.BUSES:
		_before[bus] = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))


func after_each() -> void:
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_path))
	for bus: StringName in AudioPrefs.BUSES:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), _before[bus])


func test_the_game_has_the_three_buses_this_saves() -> void:
	for bus: StringName in AudioPrefs.BUSES:
		assert_gte(AudioServer.get_bus_index(bus), 0, "the game has a bus called %s" % bus)
	assert_eq(AudioServer.get_bus_index(&"Master"), 0, "the one the others go through")


func test_a_player_who_changed_nothing_gets_the_shipped_loudness() -> void:
	AudioPrefs.load_and_apply(_path)
	for bus: StringName in AudioPrefs.BUSES:
		assert_eq(AudioPrefs.volume(bus, _path), 1.0, bus)
		assert_almost_eq(_db(bus), AudioPrefs.shipped_db(bus), 0.01, bus)
	assert_false(FileAccess.file_exists(_path), "reading writes nothing")


func test_setting_a_volume_applies_it_and_writes_it_down() -> void:
	AudioPrefs.set_volume(&"SFX", 0.5, _path)
	assert_almost_eq(_db(&"SFX"), linear_to_db(0.5), 0.01)
	assert_almost_eq(AudioPrefs.volume(&"SFX", _path), 0.5, 0.001)
	assert_eq(AudioPrefs.volume(&"UI", _path), 1.0, "the other buses are left alone")
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"SFX"), 0.0)
	AudioPrefs.load_and_apply(_path)
	assert_almost_eq(_db(&"SFX"), linear_to_db(0.5), 0.01, "the next launch gets it back")


func test_several_levels_are_written_in_one_go_and_the_rest_kept() -> void:
	AudioPrefs.set_volume(&"UI", 0.25, _path)
	var levels: Dictionary[StringName, float] = {&"SFX": 0.5, &"Master": 1.5}
	assert_eq(AudioPrefs.save_levels(levels, _path), OK)
	assert_almost_eq(AudioPrefs.volume(&"SFX", _path), 0.5, 0.001)
	assert_almost_eq(AudioPrefs.volume(&"Master", _path), 1.0, 0.001, "clamped to full")
	assert_almost_eq(AudioPrefs.volume(&"UI", _path), 0.25, 0.001, "a bus not named is kept")


func test_zero_is_silent() -> void:
	AudioPrefs.set_volume(&"UI", 0.0, _path)
	assert_eq(_db(&"UI"), AudioPrefs.SILENT_DB)


func test_a_hand_edited_file_cannot_break_it() -> void:
	var file := ConfigFile.new()
	file.set_value(AudioPrefs.SECTION, "SFX", "loud")
	file.set_value(AudioPrefs.SECTION, "UI", 7.5)
	file.save(_path)
	AudioPrefs.load_and_apply(_path)
	assert_eq(AudioPrefs.volume(&"SFX", _path), 1.0, "text is ignored")
	assert_eq(AudioPrefs.volume(&"UI", _path), 1.0, "a number over 1 is capped")


func test_a_bus_the_game_does_not_have_is_ignored() -> void:
	AudioPrefs.apply(&"Nope", 0.3)
	assert_eq(AudioPrefs.shipped_db(&"Nope"), 0.0)
	pass_test("no error")


func _db(bus: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
