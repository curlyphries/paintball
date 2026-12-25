extends RefCounted
## The second half of a double press, for the tests of a screen that has just opened: somebody
## pressed a button twice, and the screen came up between the two. Every press is a real one,
## from the keyboard, a controller or the mouse.

const WAYS: PackedStringArray = ["Enter", "Enter by the numbers", "space", "A", "the mouse"]
## In a slow double click it comes 0.45 seconds after the first press, at the 60 frames a
## second that tests run at. The screen opens between the two, so here it is never later.
const LATEST_FRAME := 27


## Presses what has the focus, now and again for as long as the second half can take.
func come_late(way: String) -> void:
	for frame: int in LATEST_FRAME:
		if frame % 9 == 0:
			press(way)
		await NetworkManager.get_tree().process_frame
	press(way)


## Presses what has the focus once.
func press(way: String) -> void:
	match way:
		"Enter":
			tap_key(KEY_ENTER)
		"Enter by the numbers":
			tap_key(KEY_KP_ENTER)
		"space":
			tap_key(KEY_SPACE)
		"A":
			tap_pad(JOY_BUTTON_A)
		"the mouse":
			var focused: Control = NetworkManager.get_viewport().gui_get_focus_owner()
			# Nothing has it once the screen under test is gone, which its test says then.
			if focused != null:
				click(focused.get_global_rect().get_center(), true)


## A key, pressed and let go.
func tap_key(code: Key) -> void:
	_tap(key_event(code))


func tap_pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	_tap(event)


## The left mouse button, pressed and let go here. A double click's second press says so.
func click(where: Vector2, is_second: bool = false) -> void:
	point_at(where)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.double_click = is_second
	event.position = where
	event.global_position = where
	_tap(event)


func point_at(where: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = where
	event.global_position = where
	NetworkManager.get_viewport().push_input(event, true)


## This key or button goes down, or comes up again.
func push(event: InputEvent, is_down: bool) -> void:
	event.set(&"pressed", is_down)
	NetworkManager.get_viewport().push_input(event.duplicate() as InputEvent, true)


func key_event(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	return event


func _tap(event: InputEvent) -> void:
	push(event, true)
	push(event, false)
