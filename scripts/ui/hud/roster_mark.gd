class_name HudRosterMark
extends Control
## The small mark at the start of a roster line: a filled dot for a person in play, an
## empty square for a bot in play, a cross for anybody who is out. The shape says it, so nobody has
## to tell colours apart.

const LINE_WIDTH := 2.0

var is_out: bool = false
var is_bot: bool = false
var _color: Color = HudStyle.TEXT


func show_state(out: bool, bot: bool, color: Color) -> void:
	is_out = out
	is_bot = bot
	_color = color
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	var middle: Vector2 = size * 0.5
	var reach: float = minf(size.x, size.y) * 0.5
	if is_out:
		var arm := Vector2(reach, reach)
		var flipped := Vector2(reach, -reach)
		draw_line(middle - arm, middle + arm, HudStyle.TEXT, LINE_WIDTH, true)
		draw_line(middle - flipped, middle + flipped, HudStyle.TEXT, LINE_WIDTH, true)
	elif is_bot:
		# An empty square: easy to tell from the filled dot at this size.
		var box := Rect2(middle - Vector2(reach, reach), Vector2(reach, reach) * 2.0)
		draw_rect(box.grow(1.0), HudStyle.OUTLINE, false, LINE_WIDTH + 2.0)
		draw_rect(box, _color, false, LINE_WIDTH)
	else:
		draw_circle(middle, reach, HudStyle.OUTLINE)
		draw_circle(middle, reach - 1.0, _color)
