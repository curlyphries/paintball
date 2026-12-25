class_name InputRemap
extends RefCounted
## Lists the actions a player may rebind and swaps one binding for another in the live
## Input Map. Each action has two slots: one for keyboard and mouse, one for the pad.
##
## How a Controls page uses it: show binding() for each of actions(). When the player picks
## a slot, wait for the next key, mouse button, pad button or firm trigger push and pass
## that event to rebind(). The kind of event decides which slot changes. Then call
## InputPrefs.save(). Nothing here saves anything by itself.
##
## Some changes would leave a menu or a match without a way out. refusal() names the rule
## a change breaks, and try_rebind() is the way in for anything a player does: it changes
## nothing when a rule is broken. rebind() is the bare swap underneath.

enum Refusal {
	## The change can go ahead.
	NONE,
	## Not an action a player may rebind, or not a key or button a slot can hold.
	UNUSABLE,
	## Another action has that key or button and would be left with nothing in its place.
	LEAVES_UNBOUND,
	## Esc, or B on a controller, was picked for an action that does not ship there.
	CANCEL_KEY,
	## The swap would hand Esc or B to an action that does not ship there.
	SWAP_CANCEL_KEY,
	## A key or button that works the menus was picked for Shoot.
	MENU_KEY,
	## The swap would hand Shoot a key or button that works the menus.
	SWAP_MENU_KEY,
}

## Every rebindable action and the name a Controls page shows for it, in display order.
const ACTIONS: Dictionary[StringName, String] = {
	&"move_forward": "Move forward",
	&"move_back": "Move back",
	&"move_left": "Move left",
	&"move_right": "Move right",
	&"shoot": "Shoot",
	&"aim": "Aim / zoom",
	&"jump": "Jump",
	&"crouch": "Crouch",
	&"crouch_alt": "Crouch (second key)",
	&"sprint": "Sprint",
	&"reload": "Reload",
	&"next_weapon": "Next marker",
	&"prev_weapon": "Previous marker",
	&"weapon_1": "Marker 1",
	&"weapon_2": "Marker 2",
	&"weapon_3": "Marker 3",
	&"weapon_4": "Marker 4",
	&"toggle_camera": "Switch view (first person / over the shoulder)",
	&"scoreboard": "Scoreboard",
	&"pause": "Pause",
}
## Actions that are never left with nothing bound on a device they had a binding on.
## Without Pause a controller player could not pause or leave a match.
const KEEP_BOUND: Array[StringName] = [&"pause"]
## Second keys: an action that does the same job as another one, so that job can sit on
## two keys. Crouch ships on Ctrl with C as its second key. Each has a line of its own on
## the Controls page.
const SPARE_OF: Dictionary[StringName, StringName] = {
	&"crouch_alt": &"crouch",
}
const SHOOT: StringName = &"shoot"
const CANCEL_ACTION: StringName = &"ui_cancel"
## What works the menus. A press that closes a menu must not also fire a marker.
const MENU_ACTIONS: Array[StringName] = [
	&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"
]
## A stick or trigger has to be pushed this far before it can be bound.
const BIND_AXIS_THRESHOLD := 0.5
## The device number that means "any keyboard, mouse or pad".
const ALL_DEVICES := -1


static func actions() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(ACTIONS.keys())
	return result


## The event in one of an action's two slots, or null if that slot is empty.
static func binding(action: StringName, pad: bool) -> InputEvent:
	var events: Array[InputEvent] = slot_events(action, pad)
	return null if events.is_empty() else events[0]


## Everything in one of an action's two slots: one event, or none.
static func slot_events(action: StringName, pad: bool) -> Array[InputEvent]:
	var result: Array[InputEvent] = []
	if not InputMap.has_action(action):
		return result
	for event: InputEvent in InputMap.action_get_events(action):
		if InputNames.is_pad_event(event) == pad:
			result.append(event)
	return result


## True if an event is something a slot can hold. A Controls page that is listening for a
## new binding should ignore everything else (mouse movement, a stick barely off centre).
static func can_bind(event: InputEvent) -> bool:
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		return event.is_pressed() and not event.is_echo()
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) >= BIND_AXIS_THRESHOLD
	return false


## What a Controls page calls: rebind(), unless refusal() names a rule. Returns that rule,
## or NONE once the change is made.
static func try_rebind(action: StringName, event: InputEvent) -> Refusal:
	var problem: Refusal = refusal(action, event)
	if problem == Refusal.NONE:
		rebind(action, event)
	return problem


## Puts event in the action's key slot or pad slot, whichever kind the event is.
## If another rebindable action already used that key or button, the two swap, so nothing
## is left bound twice. Returns false if the action or the event cannot be used. It does
## not ask refusal(): that is try_rebind().
static func rebind(action: StringName, event: InputEvent) -> bool:
	var wanted: InputEvent = normalised(event)
	if wanted == null or not ACTIONS.has(action) or not InputMap.has_action(action):
		return false
	var pad: bool = InputNames.is_pad_event(wanted)
	var previous: InputEvent = binding(action, pad)
	for other: StringName in holders(wanted, action):
		set_binding(other, pad, previous)
	set_binding(action, pad, wanted)
	return true


## The rule a change would break, or NONE if a player may make it.
static func refusal(action: StringName, event: InputEvent) -> Refusal:
	var wanted: InputEvent = normalised(event)
	if wanted == null or not ACTIONS.has(action) or not InputMap.has_action(action):
		return Refusal.UNUSABLE
	var pad: bool = InputNames.is_pad_event(wanted)
	if is_cancel(wanted) and not ships_on_cancel(action, pad):
		return Refusal.CANCEL_KEY
	if action == SHOOT and is_menu_input(wanted):
		return Refusal.MENU_KEY
	var handed_over: InputEvent = binding(action, pad)
	for other: StringName in holders(wanted, action):
		var problem: Refusal = _swap_refusal(other, handed_over, pad)
		if problem != Refusal.NONE:
			return problem
	return Refusal.NONE


## The rule broken by handing `event` to an action that is losing its key or button in a
## swap. `event` is null when the action taking over had nothing to hand back.
static func _swap_refusal(action: StringName, event: InputEvent, pad: bool) -> Refusal:
	if event == null:
		return Refusal.LEAVES_UNBOUND if KEEP_BOUND.has(action) else Refusal.NONE
	if is_cancel(event) and not ships_on_cancel(action, pad):
		return Refusal.SWAP_CANCEL_KEY
	if action == SHOOT and is_menu_input(event):
		return Refusal.SWAP_MENU_KEY
	return Refusal.NONE


## The other rebindable actions that have this key or button now, in display order.
static func holders(event: InputEvent, except: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	for other: StringName in ACTIONS:
		if other == except:
			continue
		for theirs: InputEvent in slot_events(other, InputNames.is_pad_event(event)):
			if same_input(theirs, event) and not result.has(other):
				result.append(other)
	return result


## True for what backs out of a menu: Esc, and B on a controller.
static func is_cancel(event: InputEvent) -> bool:
	var key: InputEventKey = event as InputEventKey
	if key != null:
		return key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE
	return event is InputEventJoypadButton and _is_in_action(CANCEL_ACTION, event)


## True if the game ships this action on Esc or B. Only such an action may sit there.
static func ships_on_cancel(action: StringName, pad: bool) -> bool:
	return is_cancel(default_binding(action, pad))


## True for a key or button that moves, chooses or backs out in the menus.
static func is_menu_input(event: InputEvent) -> bool:
	for action: StringName in MENU_ACTIONS:
		if _is_in_action(action, event):
			return true
	return false


## True if two events are the same key or button, whichever device sent them.
static func same_input(a: InputEvent, b: InputEvent) -> bool:
	var mark: Vector3i = _mark(a)
	return mark != Vector3i.ZERO and mark == _mark(b)


## Replaces what is in one slot. Pass null to leave the slot empty.
static func set_binding(action: StringName, pad: bool, event: InputEvent) -> void:
	var events: Array[InputEvent] = []
	if event != null:
		events.append(event)
	set_slot(action, pad, events)


## Replaces everything in one slot with these events.
static func set_slot(action: StringName, pad: bool, events: Array[InputEvent]) -> void:
	for old: InputEvent in slot_events(action, pad):
		InputMap.action_erase_event(action, old)
	for event: InputEvent in events:
		InputMap.action_add_event(action, event)


## Puts every action back to what project.godot says.
static func reset_to_defaults() -> void:
	InputMap.load_from_project_settings()


## The binding project.godot ships for a slot, or null if it ships none.
static func default_binding(action: StringName, pad: bool) -> InputEvent:
	var setting: Variant = ProjectSettings.get_setting("input/%s" % action)
	if not setting is Dictionary:
		return null
	var events: Array = (setting as Dictionary).get("events", [])
	for item: Variant in events:
		var event: InputEvent = item as InputEvent
		if event != null and InputNames.is_pad_event(event) == pad:
			return event
	return null


## A clean copy of an event that matches any device and carries only what identifies the
## key or button. Returns null for events that cannot be bound.
static func normalised(event: InputEvent) -> InputEvent:
	var clean: InputEvent = _bare_copy(event)
	if clean != null:
		clean.device = ALL_DEVICES
	return clean


static func _is_in_action(action: StringName, event: InputEvent) -> bool:
	if not InputMap.has_action(action):
		return false
	for theirs: InputEvent in InputMap.action_get_events(action):
		if same_input(theirs, event):
			return true
	return false


## Kind, number and direction: equal for two events that are the same key or button. The
## menu actions name a key by its letter and the game's by its place, so either will do.
static func _mark(event: InputEvent) -> Vector3i:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
		return Vector3i(1, code, 0)
	if event is InputEventMouseButton:
		return Vector3i(2, (event as InputEventMouseButton).button_index, 0)
	if event is InputEventJoypadButton:
		return Vector3i(3, (event as InputEventJoypadButton).button_index, 1)
	if event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		return Vector3i(4, motion.axis, int(signf(motion.axis_value)))
	return Vector3i.ZERO


static func _bare_copy(event: InputEvent) -> InputEvent:
	var copy: InputEvent = null
	if event is InputEventKey:
		var source: InputEventKey = event as InputEventKey
		var key := InputEventKey.new()
		key.physical_keycode = source.physical_keycode
		if key.physical_keycode == KEY_NONE:
			key.keycode = source.keycode
		if key.physical_keycode != KEY_NONE or key.keycode != KEY_NONE:
			copy = key
	elif event is InputEventMouseButton:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = (event as InputEventMouseButton).button_index
		copy = mouse
	elif event is InputEventJoypadButton:
		var button := InputEventJoypadButton.new()
		button.button_index = (event as InputEventJoypadButton).button_index
		copy = button
	elif event is InputEventJoypadMotion:
		var motion: InputEventJoypadMotion = event as InputEventJoypadMotion
		if not is_zero_approx(motion.axis_value):
			var axis := InputEventJoypadMotion.new()
			axis.axis = motion.axis
			axis.axis_value = signf(motion.axis_value)
			copy = axis
	return copy
