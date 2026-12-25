class_name ClickGuard
extends Node
## Keeps a press that was meant for something else from landing on a screen that has just
## opened. The focus stands on one of its buttons already, so the second half of a double
## press would push that. For a moment the screen takes no press at all, from a mouse, a key
## or a controller. Such a press does nothing, and is not kept for later.

## A little longer than the two presses of a slow double click are apart.
const SCREEN_SECONDS := 0.6

var _left: float = 0.0


func _init() -> void:
	name = "ClickGuard"


func _ready() -> void:
	_listen(_left > 0.0)


func _process(delta: float) -> void:
	# A new screen's first frame can take longer than the whole hold. It counts as a short one.
	_left -= minf(delta, TypingGuard.LONGEST_FRAME)
	if _left <= 0.0:
		_listen(false)


## Stops a press before the screen sees it, so nothing on it looks or stands any different.
## What a button never saw go down does not push it when it comes up either.
func _input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	var is_press: bool = event.is_action_pressed(&"ui_accept") and not _is_typed(event)
	if click != null:
		is_press = click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	if is_press:
		get_viewport().set_input_as_handled()


## Starts the moment in which this screen takes no press, again if it is running. Call it
## when the screen opens, and when one screen turns into another in the same place. Enter in a
## text box goes through: somebody was typing there.
static func hold_screen(screen: Control) -> void:
	var guard: ClickGuard = screen.get_node_or_null(^"ClickGuard") as ClickGuard
	if guard == null:
		guard = ClickGuard.new()
		screen.add_child(guard)
	guard._left = SCREEN_SECONDS
	guard._listen(true)


func _listen(on: bool) -> void:
	set_process(on)
	set_process_input(on)


## True for a key that belongs to what is typed in a text box, such as a space. A controller
## types nothing there: its A brings up the keys to type with.
func _is_typed(event: InputEvent) -> bool:
	return get_viewport().gui_get_focus_owner() is LineEdit and not InputNames.is_pad_event(event)
