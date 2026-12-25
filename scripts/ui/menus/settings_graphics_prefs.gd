class_name GraphicsPrefs
extends RefCounted
## Saves and reads the Graphics level (Low, Medium or High) in user://graphics.cfg.
##
## Who calls what:
## - A map's MapEnvironment calls level() when it loads, so a match starts at the saved level.
## - The Graphics tab calls save_level() when the player picks one, then announce() so a
##   map that is already on screen changes at once.
## What each level turns on is in scripts/map_graphics.gd.

enum Level { LOW, MEDIUM, HIGH }

const PATH := "user://graphics.cfg"
const SECTION := "graphics"
const KEY := "level"
## The words saved in the file, in the order of Level.
const LEVEL_KEYS: PackedStringArray = ["low", "medium", "high"]
## Nodes in this group get `apply_graphics_level(level: int)` called when the level changes.
const LISTENER_GROUP: StringName = &"graphics_level_listeners"
const LISTENER_METHOD: StringName = &"apply_graphics_level"


## The level a player who never chose gets: Medium in a browser, High on a computer.
static func default_level() -> Level:
	return Level.MEDIUM if OS.has_feature("web") else Level.HIGH


## The saved level, or the default if nothing readable was saved.
static func level(path: String = PATH) -> Level:
	var file := ConfigFile.new()
	if not FileAccess.file_exists(path):
		return default_level()
	var result: Error = file.load(path)
	if result != OK:
		push_warning(
			"GraphicsPrefs: could not read %s (error %d), using the default" % [path, result]
		)
		return default_level()
	# A hand-edited file must not be able to pick a level that does not exist.
	var index: int = LEVEL_KEYS.find(str(file.get_value(SECTION, KEY, "")))
	return (index as Level) if index >= 0 else default_level()


## Writes the level down for next time.
static func save_level(picked: Level, path: String = PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value(SECTION, KEY, LEVEL_KEYS[clampi(picked, 0, LEVEL_KEYS.size() - 1)])
	var result: Error = file.save(path)
	if result != OK:
		push_warning("GraphicsPrefs: could not save %s (error %d)" % [path, result])
	return result


## Tells every map on screen to switch to a level now. Saves nothing.
static func announce(tree: SceneTree, picked: Level) -> void:
	if tree != null:
		tree.call_group(LISTENER_GROUP, LISTENER_METHOD, int(picked))
