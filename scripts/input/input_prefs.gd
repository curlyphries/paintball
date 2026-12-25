class_name InputPrefs
extends RefCounted
## Saves and loads the player's bindings and look settings in user://input.cfg.
##
## Who calls what:
## - At startup, one script calls InputPrefs.load_and_apply() once, before any menu shows a
##   key name. That puts saved bindings into the Input Map. It is not an autoload and it
##   does not call itself.
## - HumanBrain and the settings menu both read look_settings(). It is one shared object,
##   so a slider that changes it is felt in the running match straight away.
## - After the player changes a binding (InputRemap.try_rebind) or a look value, call save().
## - "Reset controls" calls reset_to_defaults().
##
## Only bindings that differ from project.godot are written, so a later change to the
## default layout still reaches players who never touched that action.

const PATH := "user://input.cfg"
const LOOK_SETTINGS_PATH := "res://data/input/look_settings.tres"
const KEY_SECTION := "keys"
const PAD_SECTION := "pad"
const LOOK_SECTION := "look"
## Marks a LookSettings object that already has the saved values on it.
const LOADED_META := &"input_prefs_loaded"
const LOOK_FIELDS: Array[StringName] = [
	&"mouse_sensitivity",
	&"stick_sensitivity_x",
	&"stick_sensitivity_y",
	&"stick_dead_zone",
	&"stick_curve",
	&"invert_y",
	&"zoom_multiplier",
	&"aim_slowdown_enabled",
	&"aim_slowdown_factor",
	&"rumble_enabled",
]


## The look settings in use, with the player's saved values on them. Everyone who asks
## while a match or a menu holds it gets the same object.
static func look_settings(path: String = PATH) -> LookSettings:
	var settings: LookSettings = load(LOOK_SETTINGS_PATH) as LookSettings
	if settings == null:
		push_error("InputPrefs: %s is missing or is not a LookSettings" % LOOK_SETTINGS_PATH)
		settings = LookSettings.new()
	if not settings.has_meta(LOADED_META):
		_read_look(_open(path), settings)
		settings.set_meta(LOADED_META, true)
	return settings


## Reads the file and applies it: bindings into the Input Map, look values onto
## look_settings(). A missing file is normal (first run) and leaves the defaults.
static func load_and_apply(path: String = PATH) -> void:
	var file: ConfigFile = _open(path)
	InputRemap.reset_to_defaults()
	for action: StringName in InputRemap.actions():
		for pad: bool in [false, true]:
			var section: String = PAD_SECTION if pad else KEY_SECTION
			if file.has_section_key(section, action):
				InputRemap.set_binding(action, pad, _decode(file.get_value(section, action)))
	_settle_clashes(file)
	var settings: LookSettings = look_settings(path)
	_read_look(file, settings)


## Writes the current bindings and look values. Returns OK or the error from the file system.
static func save(path: String = PATH) -> Error:
	var file := ConfigFile.new()
	for action: StringName in InputRemap.actions():
		for pad: bool in [false, true]:
			var now: Dictionary = _encode(InputRemap.binding(action, pad))
			if now != _encode(InputRemap.default_binding(action, pad)):
				file.set_value(PAD_SECTION if pad else KEY_SECTION, action, now)
	var settings: LookSettings = look_settings(path)
	for field: StringName in LOOK_FIELDS:
		file.set_value(LOOK_SECTION, field, settings.get(field))
	var result: Error = file.save(path)
	if result != OK:
		push_warning("InputPrefs: could not save %s (error %d)" % [path, result])
	return result


## Puts bindings and look values back to what the game ships with, and saves that.
static func reset_to_defaults(path: String = PATH) -> void:
	InputRemap.reset_to_defaults()
	var fresh: LookSettings = (
		ResourceLoader.load(LOOK_SETTINGS_PATH, "", ResourceLoader.CACHE_MODE_IGNORE)
		as LookSettings
	)
	var settings: LookSettings = look_settings(path)
	if fresh != null:
		for field: StringName in LOOK_FIELDS:
			settings.set(field, fresh.get(field))
	save(path)


## A saved binding can sit on a key the game began shipping on another action after the
## save was made. That other action is handed what a swap would have handed it, so one
## press never does two things. A second key is not handed anything: the action it belongs
## to still has its first.
static func _settle_clashes(file: ConfigFile) -> void:
	for action: StringName in InputRemap.actions():
		for pad: bool in [false, true]:
			var section: String = PAD_SECTION if pad else KEY_SECTION
			var mine: InputEvent = InputRemap.binding(action, pad)
			var shipped: InputEvent = InputRemap.default_binding(action, pad)
			if mine == null or shipped == null or not file.has_section_key(section, action):
				continue
			for other: StringName in InputRemap.holders(mine, action):
				if file.has_section_key(section, other):
					continue
				var spare: bool = InputRemap.SPARE_OF.has(other)
				InputRemap.set_binding(
					other, pad, null if spare else InputRemap.normalised(shipped)
				)


static func _open(path: String) -> ConfigFile:
	var file := ConfigFile.new()
	if FileAccess.file_exists(path):
		var result: Error = file.load(path)
		if result != OK:
			push_warning(
				"InputPrefs: could not read %s (error %d), using defaults" % [path, result]
			)
	return file


static func _read_look(file: ConfigFile, settings: LookSettings) -> void:
	for field: StringName in LOOK_FIELDS:
		if not file.has_section_key(LOOK_SECTION, field):
			continue
		var value: Variant = file.get_value(LOOK_SECTION, field)
		# A hand-edited file must not be able to put text where a number belongs.
		if typeof(settings.get(field)) == TYPE_BOOL and value is bool:
			settings.set(field, value)
		elif typeof(settings.get(field)) == TYPE_FLOAT and (value is float or value is int):
			settings.set(field, float(value))


## An event as plain numbers. Events are never written as objects, so loading the file
## cannot create anything but the four event kinds below.
static func _encode(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		return {"type": "key", "physical": int(key.physical_keycode), "code": int(key.keycode)}
	if event is InputEventMouseButton:
		return {"type": "mouse", "button": int((event as InputEventMouseButton).button_index)}
	if event is InputEventJoypadButton:
		return {"type": "button", "button": int((event as InputEventJoypadButton).button_index)}
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		return {"type": "axis", "axis": int(motion.axis), "sign": int(signf(motion.axis_value))}
	return {"type": "none"}


## The event for a saved value, or null for "nothing bound" and for anything unreadable.
static func _decode(value: Variant) -> InputEvent:
	if not value is Dictionary:
		return null
	var data: Dictionary = value
	var event: InputEvent = null
	match str(data.get("type", "none")):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = int(data.get("physical", 0)) as Key
			key.keycode = int(data.get("code", 0)) as Key
			event = key
		"mouse":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = int(data.get("button", 0)) as MouseButton
			event = mouse
		"button":
			var button := InputEventJoypadButton.new()
			button.button_index = int(data.get("button", 0)) as JoyButton
			event = button
		"axis":
			var axis := InputEventJoypadMotion.new()
			axis.axis = int(data.get("axis", 0)) as JoyAxis
			axis.axis_value = float(int(data.get("sign", 1)))
			event = axis
	return InputRemap.normalised(event) if event != null else null
