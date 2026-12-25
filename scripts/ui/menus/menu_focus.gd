class_name MenuFocus
extends RefCounted
## Wires which control the d-pad, stick or arrow keys move to next.


## Links controls top to bottom, skipping hidden ones. Up from the first wraps to the last.
## The controls must already be in the tree.
static func chain_vertical(controls: Array[Control]) -> void:
	var shown: Array[Control] = _shown(controls)
	for index: int in shown.size():
		var here: Control = shown[index]
		var above: Control = shown[posmod(index - 1, shown.size())]
		var below: Control = shown[posmod(index + 1, shown.size())]
		here.focus_neighbor_top = here.get_path_to(above)
		here.focus_neighbor_bottom = here.get_path_to(below)
		here.focus_previous = here.get_path_to(above)
		here.focus_next = here.get_path_to(below)


## Links controls left to right. The ends stop instead of wrapping.
static func chain_horizontal(controls: Array[Control]) -> void:
	var shown: Array[Control] = _shown(controls)
	for index: int in shown.size():
		var here: Control = shown[index]
		var left: Control = shown[maxi(index - 1, 0)]
		var right: Control = shown[mini(index + 1, shown.size() - 1)]
		here.focus_neighbor_left = here.get_path_to(left)
		here.focus_neighbor_right = here.get_path_to(right)


## Makes up and down from every control in `row` go to `above` and `below`.
static func set_vertical(row: Array[Control], above: Control, below: Control) -> void:
	for control: Control in row:
		if above != null:
			control.focus_neighbor_top = control.get_path_to(above)
			control.focus_previous = control.get_path_to(above)
		if below != null:
			control.focus_neighbor_bottom = control.get_path_to(below)
			control.focus_next = control.get_path_to(below)


static func _shown(controls: Array[Control]) -> Array[Control]:
	var shown: Array[Control] = []
	for control: Control in controls:
		if control != null and control.visible:
			shown.append(control)
	return shown
