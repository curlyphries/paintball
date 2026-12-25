class_name HudLeaveConfirm
extends CenterContainer
## Asks "Leave the match?" before the pause menu lets go of it. Stay is the default answer.

signal stay_chosen
signal leave_chosen

var _note: Label
var _stay: Button
var _leave: Button


func _init() -> void:
	var frame: PanelContainer = HudStyle.panel(0.94, 22)
	frame.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(frame)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 14)
	frame.add_child(lines)
	var title: Label = HudStyle.label("Leave the match?", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(title)
	_note = HudStyle.label("", 17, HudStyle.DIM)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(row)
	_stay = HudStyle.button("Stay")
	_leave = HudStyle.button("Leave")
	row.add_child(_stay)
	row.add_child(_leave)
	_stay.pressed.connect(stay_chosen.emit)
	_leave.pressed.connect(leave_chosen.emit)
	_link(_stay, _stay, _leave)
	_link(_leave, _stay, _leave)
	visible = false


## Shows the question with Stay in focus, so a stray press never leaves.
func ask(online: bool) -> void:
	_note.text = "The match carries on without you." if online else "The match ends here."
	visible = true
	_stay.grab_focus()


## Left and right move between the two answers and stop at the ends. Up and down stay put.
func _link(button: Button, left: Button, right: Button) -> void:
	var here: NodePath = button.get_path_to(button)
	button.focus_neighbor_left = button.get_path_to(left)
	button.focus_neighbor_right = button.get_path_to(right)
	button.focus_previous = button.get_path_to(left)
	button.focus_next = button.get_path_to(right)
	button.focus_neighbor_top = here
	button.focus_neighbor_bottom = here
