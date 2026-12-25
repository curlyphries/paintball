class_name NerdPrefs
extends RefCounted
## Saves and reads whether the nerd stats panel is shown, in user://nerd_stats.cfg.
##
## Who calls what:
## - The panel calls shown() when a match starts.
## - The Graphics tab calls save_shown() when the player flips the switch, then announce()
##   so a panel that is already on screen follows at once.

const PATH := "user://nerd_stats.cfg"
const SECTION := "nerd_stats"
const KEY := "shown"
## Nodes in this group get `set_nerd_stats(shown: bool)` called when the switch is flipped.
const LISTENER_GROUP: StringName = &"nerd_stats_listeners"
const LISTENER_METHOD: StringName = &"set_nerd_stats"


## True if the player asked for the panel. Off until they do.
static func shown(path: String = PATH) -> bool:
	var file := ConfigFile.new()
	if not FileAccess.file_exists(path) or file.load(path) != OK:
		return false
	var saved: Variant = file.get_value(SECTION, KEY, false)
	# A hand-edited file must not be able to put text where a switch belongs.
	return saved is bool and bool(saved)


static func save_shown(on: bool, path: String = PATH) -> Error:
	var file := ConfigFile.new()
	file.set_value(SECTION, KEY, on)
	var result: Error = file.save(path)
	if result != OK:
		push_warning("NerdPrefs: could not save %s (error %d)" % [path, result])
	return result


## Tells every panel on screen to show or hide now. Saves nothing.
static func announce(tree: SceneTree, on: bool) -> void:
	if tree != null:
		tree.call_group(LISTENER_GROUP, LISTENER_METHOD, on)
