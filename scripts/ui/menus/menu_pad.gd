class_name MenuPad
extends RefCounted
## Lets a controller press Accept and Back in menus. Godot's built-in menu actions cover
## the d-pad and the left stick, but not the A and B buttons.


## Adds A to ui_accept and B to ui_cancel if they aren't there. Safe to call again, and
## needed again after anything reloads the Input Map from the project settings.
static func ensure_actions() -> void:
	_ensure(&"ui_accept", JOY_BUTTON_A)
	_ensure(&"ui_cancel", JOY_BUTTON_B)


static func _ensure(action: StringName, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	var wanted := InputEventJoypadButton.new()
	wanted.device = -1
	wanted.button_index = button
	if not InputMap.action_has_event(action, wanted):
		InputMap.action_add_event(action, wanted)
