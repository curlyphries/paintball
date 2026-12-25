extends Node
## What has to outlive a scene (autoload: GameSettings): the options for the next match, the
## marker the player likes to bring, and which device they last had their hands on. It also
## puts the saved sound and control settings back when the game starts.

const PREFS_PATH := "user://prefs.cfg"
const SECTION := "play"
const MARKER := "marker"

## Options for the next match. The menu or the room screen sets this, Match takes it.
var next_match: MatchOptions = null

## The main marker the player brought last, or an empty name before the first pick. Whoever
## builds a MatchOptions puts it in marker_key. Change it with remember_marker().
var marker_key: StringName = &""
## Where that is kept. Tests point this at a file of their own.
var prefs_path: String = PREFS_PATH

## What the player last had their hands on: 0 keyboard and mouse, 1 controller. Each screen's
## button prompts start from this, so a new screen doesn't forget you are on a controller.
var last_input_device: int = 0
var last_pad_device: int = -1


func _ready() -> void:
	load_prefs()
	AudioPrefs.load_and_apply()
	# Saved key and controller bindings, before any menu shows a key name.
	InputPrefs.load_and_apply()


## Hands the queued options to the match and clears them. Defaults if nothing was queued.
func take_next_match() -> MatchOptions:
	var options: MatchOptions = next_match if next_match != null else MatchOptions.new()
	next_match = null
	return options


func load_prefs() -> void:
	var saved := ConfigFile.new()
	if saved.load(prefs_path) == OK:
		marker_key = StringName(str(saved.get_value(SECTION, MARKER, "")))


## The player picked this main marker. The next match starts with it, also after a restart.
func remember_marker(key: StringName) -> void:
	if key == marker_key:
		return
	marker_key = key
	var saved := ConfigFile.new()
	saved.load(prefs_path)
	saved.set_value(SECTION, MARKER, String(key))
	saved.save(prefs_path)
