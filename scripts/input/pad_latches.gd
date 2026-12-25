class_name PadLatches
extends RefCounted
## Remembers the two pad buttons that are not plain holds. Crouch is a toggle on a pad
## (hold on a key), and one click of the left stick starts a sprint that lasts until the
## caller ends it. Keys never touch these: feed every event in and the rest are ignored.

## True while the pad's crouch toggle is on.
var crouch: bool = false
## True from a sprint click until the caller sets it false.
var sprint: bool = false
## True while the pad's crouch button is physically down, so the caller can tell a held
## pad button from a held key.
var crouch_held: bool = false

var _sprint_held: bool = false


func note_event(event: InputEvent) -> void:
	if not InputNames.is_pad_event(event):
		return
	if CrouchKeys.is_event(event):
		var down: bool = CrouchKeys.is_press(event)
		if down and not crouch_held:
			crouch = not crouch
		crouch_held = down
	if event.is_action(&"sprint"):
		var down: bool = event.is_action_pressed(&"sprint")
		if down and not _sprint_held:
			sprint = true
			# You cannot sprint crouched, so a sprint click also stands you up.
			crouch = false
		_sprint_held = down


## Stands up and stops sprinting, for when the body is placed somewhere new.
func clear() -> void:
	crouch = false
	sprint = false
	# Presses and releases that happened behind a menu were never seen, so forget what was held.
	crouch_held = false
	_sprint_held = false
