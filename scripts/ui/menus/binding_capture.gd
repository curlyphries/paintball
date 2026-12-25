class_name BindingCapture
extends Node
## Waits for the next key, mouse button or controller button while a control is being changed.
## It only listens while the page it belongs to is on screen: a wait that outlived its page
## would swallow the next press, wherever the player had got to by then.

signal captured(event: InputEvent)
## The player backed out with Esc or B, or nothing was pressed in time.
signal cancelled
## Something was pressed on the other kind of device. Still waiting.
signal wrong_device_pressed
signal second_ticked(seconds_left: int)

const TIMEOUT_SECONDS := 8.0

var _listening: bool = false
var _want_pad: bool = false
var _cancel_binds: bool = false
var _left: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Starts waiting. `want_pad` picks controller buttons over keys. Esc and B both back out,
## except that `cancel_binds` lets the wanted device's own one (Esc for a key, B for a
## controller button) be the answer instead, for the one action that lives on it.
func start(want_pad: bool, cancel_binds: bool) -> void:
	if not _on_screen():
		return
	_want_pad = want_pad
	_cancel_binds = cancel_binds
	_left = TIMEOUT_SECONDS
	_listening = true
	set_process(true)


func is_listening() -> bool:
	return _listening


## True while the wanted device's own way out is taken as the answer.
func cancel_binds() -> bool:
	return _cancel_binds


## Stops waiting without telling anyone.
func stop() -> void:
	_listening = false
	set_process(false)


## Stops waiting and says so, as if the player had backed out. Does nothing if not waiting.
func cancel() -> void:
	if not _listening:
		return
	stop()
	cancelled.emit()


## True for the buttons that back out of a menu: Esc, and B on a controller.
static func is_cancel(event: InputEvent) -> bool:
	return InputRemap.is_cancel(event)


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if not _on_screen():
		cancel()
		return
	var before: int = ceili(_left)
	_left -= delta
	if _left <= 0.0:
		stop()
		cancelled.emit()
	elif ceili(_left) != before:
		second_ticked.emit(ceili(_left))


func _input(event: InputEvent) -> void:
	if not _listening or event is InputEventMouseMotion:
		return
	if not _on_screen():
		# The page went away mid-wait. This press belongs to whatever is on screen now.
		cancel()
		return
	# Nothing else may react to a press that is meant as the new binding.
	get_viewport().set_input_as_handled()
	var own_device: bool = InputNames.is_pad_event(event) == _want_pad
	if is_cancel(event) and not (_cancel_binds and own_device):
		if event.is_pressed():
			stop()
			cancelled.emit()
		return
	# The sticks move and look. They are never a button for something else.
	if MoveStick.is_stick_push(event) or not InputRemap.can_bind(event):
		return
	if not own_device:
		wrong_device_pressed.emit()
		return
	stop()
	captured.emit(event)


## True while the page this belongs to is in the tree and showing.
func _on_screen() -> bool:
	if not is_inside_tree():
		return false
	var page: CanvasItem = get_parent() as CanvasItem
	return page == null or page.is_visible_in_tree()
