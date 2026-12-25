class_name CrouchKeys
extends RefCounted
## Crouch has two actions, so it can have two keys: `crouch` (Ctrl, and B on a controller)
## and `crouch_alt`, the second key (C). This answers "is crouch held" for both at once.
##
## Why two: Ctrl is where hands expect crouch, but in a browser Ctrl with W closes the tab.
## C is the key that can never do that, so it stays as a spare for anyone who wants it.

const MAIN: StringName = &"crouch"
const SPARE: StringName = &"crouch_alt"
const ACTIONS: Array[StringName] = [MAIN, SPARE]


## True while either crouch key or button is down.
static func held() -> bool:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			return true
	return false


## True if this event is one of crouch's keys or buttons, going down or coming up.
static func is_event(event: InputEvent) -> bool:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action) and event.is_action(action):
			return true
	return false


## True if this event is one of crouch's keys or buttons going down.
static func is_press(event: InputEvent) -> bool:
	for action: StringName in ACTIONS:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false
