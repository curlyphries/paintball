class_name AudioPrefs
extends RefCounted
## Saves and applies how loud everything together, the sound effects and the menu sounds
## are, in user://audio.cfg.
##
## Who calls what:
## - At startup GameSettings._ready() calls AudioPrefs.load_and_apply(). The main menu and
##   the Settings screen call it again, which changes nothing.
## - The Audio tab calls apply() on every step of a slider, so the change is heard at once,
##   and save_levels() once the player has stopped moving it.
##
## A level is 0 to 1. 1 is as loud as that bus goes, 0 is silent. A player who never
## touched a slider gets everything at full.

const PATH := "user://audio.cfg"
const SECTION := "volume"
const BUSES: Array[StringName] = [&"Master", &"SFX", &"UI"]
const LAYOUT_PATH := "res://default_bus_layout.tres"
const SILENT_DB := -80.0
## Below this a bus is treated as off.
const SILENT_LEVEL := 0.005
const FULL := 1.0


## Reads the file and sets every bus. A missing file is normal and gives the default levels.
static func load_and_apply(path: String = PATH) -> void:
	var file: ConfigFile = _open(path)
	for bus: StringName in BUSES:
		apply(bus, _read(file, bus))


## The saved level for a bus, or full if the player never changed it.
static func volume(bus: StringName, path: String = PATH) -> float:
	return _read(_open(path), bus)


## Sets a bus, and writes it down. For a value that changes many times a second, call
## apply() as it changes and save_levels() once at the end.
static func set_volume(bus: StringName, level: float, path: String = PATH) -> void:
	apply(bus, level)
	save_levels({bus: level}, path)


## Writes several levels down in one go. Buses that are not named keep what they had.
static func save_levels(levels: Dictionary[StringName, float], path: String = PATH) -> Error:
	var file: ConfigFile = _open(path)
	for bus: StringName in levels:
		file.set_value(SECTION, bus, clampf(levels[bus], 0.0, 1.0))
	var result: Error = file.save(path)
	if result != OK:
		push_warning("AudioPrefs: could not save %s (error %d)" % [path, result])
	return result


## Sets a bus without saving. Does nothing if the game has no bus by that name.
static func apply(bus: StringName, level: float) -> void:
	var index: int = AudioServer.get_bus_index(bus)
	if index < 0:
		return
	AudioServer.set_bus_volume_db(index, level_to_db(bus, level))


## The decibels a level means for a bus: its shipped loudness, turned down by the level.
static func level_to_db(bus: StringName, level: float) -> float:
	if level <= SILENT_LEVEL:
		return SILENT_DB
	return shipped_db(bus) + linear_to_db(clampf(level, 0.0, 1.0))


## How loud the bus layout file sets a bus, in decibels. 0 if the file doesn't name it.
static func shipped_db(bus: StringName) -> float:
	var layout: AudioBusLayout = load(LAYOUT_PATH) as AudioBusLayout
	if layout == null:
		return 0.0
	for index: int in range(1, 32):
		var bus_name: Variant = layout.get("bus/%d/name" % index)
		if bus_name == null:
			break
		if StringName(str(bus_name)) == bus:
			return float(layout.get("bus/%d/volume_db" % index))
	return 0.0


static func _open(path: String) -> ConfigFile:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path):
		var result: Error = file.load(path)
		if result != OK:
			push_warning(
				"AudioPrefs: could not read %s (error %d), using defaults" % [path, result]
			)
	return file


static func _read(file: ConfigFile, bus: StringName) -> float:
	var saved: Variant = file.get_value(SECTION, bus, FULL)
	# A hand-edited file must not be able to put text where a number belongs.
	if saved is float or saved is int:
		return clampf(float(saved), 0.0, 1.0)
	return FULL
