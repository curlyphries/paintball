extends GutTest
## Settings are felt at once and written down a moment later: a dragged slider must not
## rewrite a file on every step, and its test sound must not restart on every step.

const FRAME := 1.0 / 60.0

var _input_path: String = ""
var _audio_path: String = ""
var _look: LookSettings
var _saves: int = 0
var _sfx_db: float = 0.0


func before_each() -> void:
	var stamp: String = "%d_%d" % [Time.get_ticks_usec(), randi() % 100000]
	_input_path = "user://test_settings_input_%s.cfg" % stamp
	_audio_path = "user://test_settings_audio_%s.cfg" % stamp
	# Holding the shared settings keeps the same object alive for the whole test.
	_look = InputPrefs.look_settings(_input_path)
	_saves = 0
	_sfx_db = AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX"))


func after_each() -> void:
	for path: String in [_input_path, _audio_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var fresh := LookSettings.new()
	for field: StringName in InputPrefs.LOOK_FIELDS:
		_look.set(field, fresh.get(field))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"SFX"), _sfx_db)


func _count_a_save() -> void:
	_saves += 1


func _late_save() -> LateSave:
	var saver := LateSave.new(_count_a_save)
	add_child_autofree(saver)
	return saver


func _look_page() -> SettingsLookPage:
	var page := SettingsLookPage.new()
	page.prefs_path = _input_path
	add_child_autofree(page)
	page.refresh()
	return page


func _audio_page() -> SettingsAudioPage:
	var page := SettingsAudioPage.new()
	page.prefs_path = _audio_path
	add_child_autofree(page)
	page.refresh()
	return page


func _row(page: SettingsPage, title: String) -> MenuSliderRow:
	for stop: Control in page.stops:
		if stop is MenuSliderRow and (stop as MenuSliderRow).title() == title:
			return stop as MenuSliderRow
	return null


func test_many_changes_in_a_row_are_one_save() -> void:
	var saver: LateSave = _late_save()
	for i: int in 45:
		saver.touch()
		saver._process(FRAME)
	assert_eq(_saves, 0, "nothing is written while the value is still moving")
	assert_true(saver.is_owed())
	for i: int in ceili(LateSave.WAIT_SECONDS / FRAME) + 1:
		saver._process(FRAME)
	assert_eq(_saves, 1, "one write once it has been still for a moment")
	assert_false(saver.is_owed())
	for i: int in 60:
		saver._process(FRAME)
	assert_eq(_saves, 1, "and no more after that")


func test_flush_saves_at_once_and_only_if_something_is_owed() -> void:
	var saver: LateSave = _late_save()
	saver.flush()
	assert_eq(_saves, 0, "nothing changed, nothing written")
	saver.touch()
	saver.flush()
	assert_eq(_saves, 1)
	saver.flush()
	assert_eq(_saves, 1)


func test_leaving_the_tree_or_losing_the_window_saves_what_is_owed() -> void:
	var saver := LateSave.new(_count_a_save)
	add_child(saver)
	saver.touch()
	saver.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_eq(_saves, 1, "the tab was switched away from")
	saver.touch()
	remove_child(saver)
	assert_eq(_saves, 2, "the screen was closed")
	saver.free()


func test_a_held_slider_changes_aiming_at_once_but_saves_once() -> void:
	var page: SettingsLookPage = _look_page()
	var row: MenuSliderRow = _row(page, "Mouse speed")
	var before: float = _look.mouse_sensitivity
	for i: int in 12:
		row.step(1)
		await wait_process_frames(1)
	assert_gt(_look.mouse_sensitivity, before, "the match feels every step straight away")
	assert_false(FileAccess.file_exists(_input_path), "but no step wrote the file")
	await wait_seconds(LateSave.WAIT_SECONDS + 0.2)
	var saved := ConfigFile.new()
	assert_eq(saved.load(_input_path), OK, "it was written once the slider stopped")
	assert_almost_eq(
		float(saved.get_value(InputPrefs.LOOK_SECTION, "mouse_sensitivity")),
		_look.mouse_sensitivity,
		0.00001
	)


func test_letting_go_of_a_slider_saves_without_the_wait() -> void:
	var page: SettingsLookPage = _look_page()
	var row: MenuSliderRow = _row(page, "Mouse speed")
	row.step(1)
	assert_false(FileAccess.file_exists(_input_path))
	row.drag_finished.emit()
	assert_true(FileAccess.file_exists(_input_path), "drag end")


func test_moving_to_another_row_saves_without_the_wait() -> void:
	var page: SettingsLookPage = _look_page()
	var row: MenuSliderRow = _row(page, "Mouse speed")
	row.grab_focus()
	row.step(1)
	assert_false(FileAccess.file_exists(_input_path))
	(page.stops[1] as Control).grab_focus()
	assert_true(FileAccess.file_exists(_input_path), "focus left the row")


func test_hiding_the_page_saves_without_the_wait() -> void:
	var page: SettingsLookPage = _look_page()
	_row(page, "Mouse speed").step(1)
	assert_false(FileAccess.file_exists(_input_path))
	page.hide()
	assert_true(FileAccess.file_exists(_input_path), "tab switched, or Settings closed")


func test_a_held_volume_slider_is_heard_at_once_but_saved_once() -> void:
	var page: SettingsAudioPage = _audio_page()
	var row: MenuSliderRow = _row(page, "Sound effects")
	for i: int in 4:
		row.step(-1)
		await wait_process_frames(1)
	var bus: int = AudioServer.get_bus_index(&"SFX")
	assert_almost_eq(AudioServer.get_bus_volume_db(bus), linear_to_db(0.8), 0.01, "heard at once")
	assert_false(FileAccess.file_exists(_audio_path), "but not written on every step")
	await wait_seconds(LateSave.WAIT_SECONDS + 0.2)
	assert_almost_eq(AudioPrefs.volume(&"SFX", _audio_path), 0.8, 0.001, "written once it stopped")


func test_the_test_sound_does_not_restart_on_every_step() -> void:
	var page: SettingsAudioPage = _audio_page()
	var row: MenuSliderRow = _row(page, "Sound effects")
	watch_signals(page)
	for i: int in 12:
		row.step(-1)
		page._process(FRAME)
	# Twelve steps in a fifth of a second: one sound at the start, none restarted since.
	assert_signal_emit_count(page, "test_sound_started", 1)
	for i: int in 5:
		page._process(FRAME)
	assert_signal_emit_count(page, "test_sound_started", 2, "the last step is heard as well")
	for i: int in 90:
		page._process(FRAME)
	assert_signal_emit_count(page, "test_sound_started", 2, "and then it is quiet")
	page.save_now()
