class_name HudPipRow
extends Control
## A row of round markers: filled for rounds won, hollow for rounds still needed.

const RADIUS := 6.0
const SPACING := 19.0

var _total: int = 0
var _filled: int = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_pips(filled: int, total: int) -> void:
	if filled == _filled and total == _total:
		return
	_filled = filled
	_total = total
	custom_minimum_size = Vector2(SPACING * total, RADIUS * 2.0 + 6.0)
	queue_redraw()


func _draw() -> void:
	for index: int in _total:
		var centre := Vector2(SPACING * (index + 0.5), size.y * 0.5)
		draw_circle(centre, RADIUS + 2.0, HudStyle.OUTLINE, true, -1.0, true)
		if index < _filled:
			draw_circle(centre, RADIUS, HudStyle.TEXT, true, -1.0, true)
		else:
			draw_circle(centre, RADIUS, Color(HudStyle.INK, 0.9), true, -1.0, true)
			draw_circle(centre, RADIUS - 1.0, Color(HudStyle.TEXT, 0.7), false, 1.5, true)
