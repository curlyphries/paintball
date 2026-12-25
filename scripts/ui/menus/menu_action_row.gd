class_name MenuActionRow
extends MenuRow
## A menu line that does one thing when you choose it: a name with a plain explanation.

signal pressed


func step(_direction: int) -> void:
	pass


func activate() -> void:
	pressed.emit()


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		activate()
		accept_event()
		return
	super(event)
