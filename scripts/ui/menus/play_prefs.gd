class_name PlayPrefs
extends RefCounted
## Remembers the last Play screen choices between sessions, in user://play_prefs.cfg.

const PATH := "user://play_prefs.cfg"
const SECTION := "play"
## Where you come back after a tag, saved by name and in the order of
## MatchOptions.WhenTagged. Names, not numbers, so a saved choice keeps its meaning when
## the list changes.
const COMES_BACK_KEY := "comes_back"
const COMES_BACK_NAMES: PackedStringArray = ["new", "base"]


## Fills `selection` from the saved file. Leaves it alone if there is no file yet.
static func load_into(selection: PlaySelection, path: String = PATH) -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	selection.mode_key = StringName(str(file.get_value(SECTION, "mode", selection.mode_key)))
	selection.map_key = StringName(str(file.get_value(SECTION, "map", selection.map_key)))
	selection.profile_key = StringName(
		str(file.get_value(SECTION, "difficulty", selection.profile_key))
	)
	selection.team_size = int(file.get_value(SECTION, "team_size", selection.team_size))
	# A name this build does not know leaves the usual way.
	var named: int = COMES_BACK_NAMES.find(str(file.get_value(SECTION, COMES_BACK_KEY, "")))
	if named >= 0:
		selection.when_tagged = named as MatchOptions.WhenTagged
	selection.team_paint = bool(file.get_value(SECTION, "team_paint", selection.team_paint))
	selection.make_valid()


static func save(selection: PlaySelection, path: String = PATH) -> void:
	var file := ConfigFile.new()
	file.set_value(SECTION, "mode", String(selection.mode_key))
	file.set_value(SECTION, "map", String(selection.map_key))
	file.set_value(SECTION, "difficulty", String(selection.profile_key))
	file.set_value(SECTION, "team_size", selection.team_size)
	file.set_value(SECTION, COMES_BACK_KEY, COMES_BACK_NAMES[int(selection.when_tagged)])
	file.set_value(SECTION, "team_paint", selection.team_paint)
	var result: Error = file.save(path)
	if result != OK:
		push_warning("PlayPrefs: could not save %s (error %d)" % [path, result])
