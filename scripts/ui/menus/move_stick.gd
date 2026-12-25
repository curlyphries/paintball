class_name MoveStick
extends RefCounted
## Keeps the four movement directions on the left stick. One direction on a button would
## leave the other three on the stick, so the stick is not offered for change, and a save
## file that says otherwise is put right here.

const ACTIONS: Array[StringName] = [&"move_forward", &"move_left", &"move_back", &"move_right"]


static func is_move(action: StringName) -> bool:
	return ACTIONS.has(action)


## Puts any direction that left the stick back on it, and saves. True if one had.
static func restore(prefs_path: String = InputPrefs.PATH) -> bool:
	var changed: bool = false
	for action: StringName in ACTIONS:
		var shipped: InputEvent = InputRemap.default_binding(action, true)
		var now: InputEvent = InputRemap.binding(action, true)
		if shipped == null or (now != null and now.is_match(shipped, true)):
			continue
		InputRemap.set_binding(action, true, InputRemap.normalised(shipped))
		changed = true
	if changed:
		InputPrefs.save(prefs_path)
	return changed


## True for a stick being pushed. Sticks move and look, so they are never offered as a
## button for something else. Triggers are fine.
static func is_stick_push(event: InputEvent) -> bool:
	var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
	if motion == null:
		return false
	return motion.axis != JOY_AXIS_TRIGGER_LEFT and motion.axis != JOY_AXIS_TRIGGER_RIGHT
